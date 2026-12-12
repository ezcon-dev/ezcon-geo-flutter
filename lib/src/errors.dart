import 'dart:convert';

/// Error codes used by [EzconGeoException.code].
///
/// All codes except [network] come from the API (`api/openapi/v1.yaml`,
/// `ErrorResponse.error.code`). [network] is produced by the SDK itself.
/// New codes may be added by the server in the future, so treat
/// [EzconGeoException.code] as an open set of strings.
abstract final class EzconErrorCode {
  /// A parameter is invalid (HTTP 400). Also raised by the SDK's own
  /// validation before a request is sent.
  static const invalidArgument = 'invalid_argument';

  /// The request carried no key (HTTP 401), or the SDK was given an empty key.
  static const missingKey = 'missing_key';

  /// The key is malformed or does not exist (HTTP 401). Also raised when a
  /// secret key (`ezg_sk_…`) is given to this mobile SDK.
  static const invalidKey = 'invalid_key';

  /// The key or its organization is suspended or revoked (HTTP 403).
  static const keyInactive = 'key_inactive';

  /// The key does not have the scope of this endpoint (HTTP 403).
  static const scopeDenied = 'scope_denied';

  /// Wrong platform, origin or IP for this key (HTTP 403).
  static const keyRestricted = 'key_restricted';

  /// Unknown `place_id` (HTTP 404).
  static const notFound = 'not_found';

  /// A route point is too far from any routable road (HTTP 422).
  static const routeUnsnappablePoint = 'route_unsnappable_point';

  /// A route point is outside the covered territory (HTTP 422).
  static const routeOutOfBounds = 'route_out_of_bounds';

  /// Too many requests per second (HTTP 429, with `Retry-After`).
  static const rateLimited = 'rate_limited';

  /// The monthly quota of this API group is used up (HTTP 429).
  static const quotaExceeded = 'quota_exceeded';

  /// The service is temporarily unavailable (HTTP 502/503/504).
  static const unavailable = 'unavailable';

  /// Unexpected server error, or a response the SDK could not understand.
  static const internal = 'internal';

  /// SDK only: no response was received (no connectivity, DNS, TLS, timeout).
  static const network = 'network';
}

/// The single error type thrown by the EZCON Geo SDK.
class EzconGeoException implements Exception {
  /// Creates an exception. Normally only the SDK creates these.
  const EzconGeoException({
    required this.code,
    required this.message,
    this.statusCode,
    this.requestId,
    this.retryAfter,
    this.retryable = false,
  });

  /// Maps an HTTP error response to an exception, following
  /// `test/conformance/errors.json`.
  ///
  /// [headers] are matched case-insensitively.
  factory EzconGeoException.fromResponse({
    required int statusCode,
    required String body,
    Map<String, String> headers = const {},
  }) {
    String? code;
    String? message;
    String? requestId;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] is Map) {
        final error = decoded['error'] as Map;
        if (error['code'] is String && (error['code'] as String).isNotEmpty) {
          code = error['code'] as String;
        }
        if (error['message'] is String) message = error['message'] as String;
        if (error['request_id'] is String) {
          requestId = error['request_id'] as String;
        }
      }
    } on FormatException {
      // Not JSON (for example an HTML page from a proxy): fall back below.
    }

    code ??= _codeForStatus(statusCode);
    requestId ??= _header(headers, 'x-request-id');
    final retryAfter = _parseRetryAfter(_header(headers, 'retry-after'));
    final retryable =
        code == EzconErrorCode.unavailable ||
        (code == EzconErrorCode.rateLimited && retryAfter != null);

    return EzconGeoException(
      code: code,
      message: (message == null || message.isEmpty)
          ? 'HTTP $statusCode'
          : message,
      statusCode: statusCode,
      requestId: requestId,
      retryAfter: retryAfter,
      retryable: retryable,
    );
  }

  /// Machine-readable error code, see [EzconErrorCode].
  final String code;

  /// Human-readable description. Not meant to be shown to end users as is.
  final String message;

  /// HTTP status, or `null` when no response was received.
  final int? statusCode;

  /// `request_id` of the failed request, to quote when contacting support.
  final String? requestId;

  /// How long the server asked to wait before retrying (`Retry-After`).
  final Duration? retryAfter;

  /// Whether retrying the same request later may succeed. The SDK already
  /// retries GET requests automatically (see `maxRetries`).
  final bool retryable;

  /// Whether the key was rejected (`invalid_key` or `key_inactive`): the app
  /// should fetch a fresh key from its own server. This is when
  /// `onKeyRejected` is called.
  bool get isKeyRejected =>
      code == EzconErrorCode.invalidKey || code == EzconErrorCode.keyInactive;

  @override
  String toString() {
    final buffer = StringBuffer('EzconGeoException($code');
    if (statusCode != null) buffer.write(', HTTP $statusCode');
    buffer.write('): $message');
    if (requestId != null) buffer.write(' [request_id: $requestId]');
    return buffer.toString();
  }
}

String _codeForStatus(int status) {
  switch (status) {
    case 400:
    case 422:
      return EzconErrorCode.invalidArgument;
    case 401:
      return EzconErrorCode.invalidKey;
    case 403:
      return EzconErrorCode.keyRestricted;
    case 404:
      return EzconErrorCode.notFound;
    case 429:
      return EzconErrorCode.rateLimited;
    case 502:
    case 503:
    case 504:
      return EzconErrorCode.unavailable;
    default:
      return EzconErrorCode.internal;
  }
}

String? _header(Map<String, String> headers, String name) {
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() == name) return entry.value;
  }
  return null;
}

Duration? _parseRetryAfter(String? value) {
  if (value == null) return null;
  final seconds = num.tryParse(value.trim());
  if (seconds == null || !seconds.isFinite || seconds < 0) return null;
  return Duration(milliseconds: (seconds * 1000).round());
}
