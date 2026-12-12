import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'errors.dart';
import 'json.dart';
import 'platform_info.dart';
import 'version.dart';

/// Signature of `onKeyRejected`.
typedef KeyRejectedCallback = void Function(EzconGeoException error);

/// HTTP layer of the client (internal): headers, timeout, error mapping,
/// retries.
class Transport {
  Transport({
    required this.baseUrl,
    required this.apiKey,
    required this.httpClient,
    required this.timeout,
    required this.maxRetries,
    this.platform,
    this.onKeyRejected,
    Random? random,
  }) : _random = random ?? Random();

  /// Longest wait between two attempts. A `Retry-After` above it is not
  /// honoured by waiting: the error is returned to the caller instead.
  static const maxRetryDelay = Duration(seconds: 10);

  /// First backoff step (before jitter); doubles at each attempt.
  static const baseRetryDelay = Duration(milliseconds: 300);

  final String baseUrl;
  String apiKey;
  final http.Client httpClient;
  final Duration timeout;
  final int maxRetries;
  final EzconPlatformInfo? platform;
  final KeyRejectedCallback? onKeyRejected;
  final Random _random;

  /// GET, retried on retryable errors.
  Future<JsonMap> get(String path, [Map<String, String> query = const {}]) =>
      _send('GET', path, query: query, retry: true);

  /// POST with a JSON body. Never retried.
  Future<JsonMap> post(String path, Map<String, Object?> body) =>
      _send('POST', path, body: body, retry: false);

  Map<String, String> get _headers => {
    'Authorization': 'Bearer $apiKey',
    'Accept': 'application/json',
    'X-Ezg-Sdk': ezconGeoSdkHeader,
    ...?platform?.headers,
  };

  Uri _uri(String path, Map<String, String> query) {
    final uri = Uri.parse('$baseUrl$path');
    return query.isEmpty ? uri : uri.replace(queryParameters: query);
  }

  Future<JsonMap> _send(
    String method,
    String path, {
    Map<String, String> query = const {},
    Map<String, Object?>? body,
    required bool retry,
  }) async {
    var attempt = 0;
    while (true) {
      try {
        return await _sendOnce(method, _uri(path, query), body);
      } on EzconGeoException catch (error) {
        if (error.isKeyRejected) _notifyKeyRejected(error);
        if (!retry || !error.retryable || attempt >= maxRetries) rethrow;
        final delay = retryDelay(error, attempt);
        if (delay == null) rethrow;
        attempt++;
        await Future<void>.delayed(delay);
      }
    }
  }

  /// Wait before retry number `attempt + 1`, or `null` to give up.
  ///
  /// Exponential backoff with jitter: `300 ms × 2^attempt`, scaled by a random
  /// factor in [0.5, 1]. When the server sent `Retry-After`, the wait is
  /// `Retry-After` plus that backoff (never earlier than asked). Capped at
  /// [maxRetryDelay]; a `Retry-After` above the cap means no retry.
  @visibleForTesting
  Duration? retryDelay(EzconGeoException error, int attempt) {
    final exponential = baseRetryDelay * pow(2, attempt).toInt();
    final jittered = exponential * (0.5 + _random.nextDouble() * 0.5);
    final retryAfter = error.retryAfter;
    if (retryAfter != null && retryAfter > maxRetryDelay) return null;
    final delay = (retryAfter ?? Duration.zero) + jittered;
    return delay > maxRetryDelay ? maxRetryDelay : delay;
  }

  void _notifyKeyRejected(EzconGeoException error) {
    final callback = onKeyRejected;
    if (callback == null) return;
    try {
      callback(error);
    } on Object catch (e, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: stack,
          library: 'ezcon_geo',
          context: ErrorDescription('while calling onKeyRejected'),
        ),
      );
    }
  }

  Future<JsonMap> _sendOnce(
    String method,
    Uri uri,
    Map<String, Object?>? body,
  ) async {
    final abort = Completer<void>();
    final request = http.AbortableRequest(
      method,
      uri,
      abortTrigger: abort.future,
    )..headers.addAll(_headers);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await () async {
        final streamed = await httpClient.send(request);
        return http.Response.fromStream(streamed);
      }().timeout(timeout);
    } on TimeoutException {
      if (!abort.isCompleted) abort.complete();
      throw EzconGeoException(
        code: EzconErrorCode.network,
        message: 'No response within ${timeout.inMilliseconds} ms',
        retryable: true,
      );
    } on http.ClientException catch (error) {
      throw EzconGeoException(
        code: EzconErrorCode.network,
        message: error.message,
        retryable: true,
      );
    }

    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw EzconGeoException.fromResponse(
        statusCode: response.statusCode,
        body: text,
        headers: response.headers,
      );
    }
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      throw const FormatException('Expected a JSON object');
    } on FormatException catch (error) {
      throw EzconGeoException(
        code: EzconErrorCode.internal,
        message: 'Invalid JSON response: ${error.message}',
        statusCode: response.statusCode,
        requestId: response.headers['x-request-id'],
      );
    }
  }
}
