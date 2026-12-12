import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:ezcon_geo/ezcon_geo.dart';
import 'package:ezcon_geo/src/transport.dart';
import 'package:ezcon_geo/src/version.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'support/helpers.dart';

const _base = 'https://api.example.test/v1';
const _key = 'ezg_pk_test_000SYW7RiJxkEgOGusQGwp49gwe7';
const _sessionPattern = r'^[A-Za-z0-9_-]{16,64}$';

/// Records requests and answers them with [respond] (default: sample JSON).
class Recorder {
  Recorder([this.respond]);

  final FutureOr<http.Response> Function(http.Request request, int index)?
  respond;
  final requests = <http.Request>[];

  MockClient get client => MockClient((request) async {
    requests.add(request);
    final handler = respond;
    if (handler != null) return handler(request, requests.length - 1);
    return jsonResponse(sampleResponseFor(request.url.path));
  });

  List<String?> get sessions => [
    for (final r in requests) r.url.queryParameters['session'],
  ];
}

http.Response errorResponse(
  int status,
  String code, {
  Map<String, String> headers = const {},
}) => jsonResponse(
  {
    'error': {'code': code, 'message': code, 'request_id': 'req_x'},
  },
  status: status,
  headers: headers,
);

void main() {
  group('headers', () {
    test('every request carries key, Accept and SDK version', () async {
      final rec = Recorder();
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: rec.client,
      );
      await client.search.autocomplete('cafe');
      await client.routing.route([
        const LatLng(10.29, 105.75),
        const LatLng(10.3, 105.76),
      ]);
      for (final r in rec.requests) {
        expect(r.headers['Authorization'], 'Bearer $_key');
        expect(r.headers['Accept'], 'application/json');
        expect(r.headers['X-Ezg-Sdk'], 'flutter/1.0.0');
        expect(r.headers.containsKey('X-Ezg-Platform'), isFalse);
        expect(r.headers.containsKey('X-Ezg-App-Id'), isFalse);
      }
    });

    test('platform identity headers when known', () async {
      final rec = Recorder();
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: rec.client,
        platform: const EzconPlatformInfo.ios('vn.x.rider'),
      );
      await client.geocoding.reverse(const LatLng(10.2918, 105.759));
      expect(rec.requests.single.headers['X-Ezg-Platform'], 'ios');
      expect(rec.requests.single.headers['X-Ezg-App-Id'], 'vn.x.rider');
    });

    test('SDK version matches pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final version = RegExp(
        r'^version:\s*(\S+)',
        multiLine: true,
      ).firstMatch(pubspec)!.group(1);
      expect(ezconGeoSdkVersion, version);
      expect(EzconGeo.version, version);
    });

    test('baseUrl trailing slash is ignored', () async {
      final rec = Recorder();
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: '$_base/',
        httpClient: rec.client,
      );
      await client.search.place('osm:n:1');
      expect(rec.requests.single.url.path, '/v1/places/osm%3An%3A1');
      expect(
        EzconGeoClient(apiKey: _key).baseUrl,
        'https://gateway-geo.ezcon.vn/v1',
      );
    });
  });

  group('autocomplete sessions', () {
    test('one URL-safe id reused while typing, closed by place()', () async {
      final rec = Recorder();
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: rec.client,
      );
      await client.search.autocomplete('ch');
      await client.search.autocomplete('chợ');
      await client.search.autocomplete('chợ sa');
      expect(client.search.currentSession, isNotNull);
      await client.search.place('osm:n:123');
      expect(client.search.currentSession, isNull);
      await client.search.autocomplete('cafe');
      await client.search.place('osm:n:1');
      await client.search.place('osm:n:2');

      final s = rec.sessions;
      expect(s[0], matches(_sessionPattern));
      expect(s[1], s[0]);
      expect(s[2], s[0]);
      expect(s[3], s[0], reason: 'place() sends the session');
      expect(s[4], matches(_sessionPattern));
      expect(s[4], isNot(s[0]), reason: 'new session after place()');
      expect(s[5], s[4]);
      expect(s[6], isNull, reason: 'no session left for a second place()');
    });

    test('expires after 3 minutes', () {
      fakeAsync((async) {
        final rec = Recorder();
        final client = EzconGeoClient(
          apiKey: _key,
          baseUrl: _base,
          httpClient: rec.client,
        );
        client.search.autocomplete('cafe');
        async.elapse(const Duration(minutes: 2, seconds: 59));
        client.search.autocomplete('cafe s');
        async.elapse(const Duration(seconds: 2)); // 3:01 since start
        client.search.autocomplete('cafe sa');
        async.elapse(const Duration(minutes: 3, seconds: 1));
        client.search.place('osm:n:1'); // expired: not sent
        async.flushMicrotasks();

        final s = rec.sessions;
        expect(s[1], s[0]);
        expect(s[2], isNot(s[0]));
        expect(s[2], matches(_sessionPattern));
        expect(s[3], isNull);
      });
    });

    test('explicit session is sent as is and leaves the managed one', () async {
      final rec = Recorder();
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: rec.client,
      );
      await client.search.autocomplete('cafe');
      final managed = client.search.currentSession;
      await client.search.autocomplete('cafe', session: 'mine');
      await client.search.place('osm:n:1', session: 'mine');
      expect(rec.sessions.sublist(1), ['mine', 'mine']);
      expect(client.search.currentSession, managed);
      client.search.endSession();
      expect(client.search.currentSession, isNull);
    });

    test('autoSession: false sends no session', () async {
      final rec = Recorder();
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: rec.client,
        autoSession: false,
      );
      await client.search.autocomplete('cafe');
      await client.search.place('osm:n:1');
      expect(rec.sessions, [null, null]);
    });
  });

  group('retries', () {
    EzconGeoClient clientFor(Recorder rec, {int maxRetries = 2}) =>
        EzconGeoClient(
          apiKey: _key,
          baseUrl: _base,
          httpClient: rec.client,
          maxRetries: maxRetries,
        );

    test('GET retried on 503 with backoff, then succeeds', () {
      fakeAsync((async) {
        final rec = Recorder(
          (r, i) => i < 2
              ? errorResponse(503, 'unavailable')
              : jsonResponse(sampleAutocomplete),
        );
        List<AutocompleteItem>? result;
        clientFor(
          rec,
        ).search.autocomplete('cafe').then((value) => result = value);
        async.flushMicrotasks();
        expect(rec.requests, hasLength(1));
        // First backoff is 150–300 ms.
        async.elapse(const Duration(milliseconds: 140));
        expect(rec.requests, hasLength(1));
        async.elapse(const Duration(milliseconds: 170));
        expect(rec.requests, hasLength(2));
        async.elapse(const Duration(seconds: 1));
        expect(rec.requests, hasLength(3));
        expect(result, hasLength(2));
      });
    });

    test('gives up after maxRetries', () {
      fakeAsync((async) {
        final rec = Recorder((r, i) => errorResponse(503, 'unavailable'));
        Object? error;
        clientFor(rec).search.place('osm:n:1').catchError((Object e) {
          error = e;
          return samplePlaceObject;
        });
        async.elapse(const Duration(seconds: 5));
        expect(rec.requests, hasLength(3));
        expect(
          error,
          isA<EzconGeoException>()
              .having((e) => e.code, 'code', 'unavailable')
              .having((e) => e.retryable, 'retryable', isTrue),
        );
      });
    });

    test('honours Retry-After', () {
      fakeAsync((async) {
        final rec = Recorder(
          (r, i) => i == 0
              ? errorResponse(
                  429,
                  'rate_limited',
                  headers: {'Retry-After': '2'},
                )
              : jsonResponse(sampleReverse),
        );
        ReverseResult? result;
        clientFor(rec).geocoding
            .reverse(const LatLng(10.2918, 105.759))
            .then((value) => result = value);
        async.elapse(const Duration(milliseconds: 1990));
        expect(rec.requests, hasLength(1), reason: 'not before Retry-After');
        async.elapse(const Duration(milliseconds: 500));
        expect(rec.requests, hasLength(2));
        expect(result, isNotNull);
      });
    });

    test('Retry-After above 10 s is returned, not waited for', () {
      fakeAsync((async) {
        final rec = Recorder(
          (r, i) => errorResponse(
            429,
            'rate_limited',
            headers: {'Retry-After': '30'},
          ),
        );
        Object? error;
        clientFor(rec).search.autocomplete('cafe').catchError((Object e) {
          error = e;
          return <AutocompleteItem>[];
        });
        async.flushMicrotasks();
        expect(rec.requests, hasLength(1));
        expect(
          error,
          isA<EzconGeoException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 30),
          ),
        );
      });
    });

    test('quota_exceeded and 4xx are not retried', () async {
      for (final response in [
        errorResponse(429, 'quota_exceeded'),
        errorResponse(400, 'invalid_argument'),
        errorResponse(404, 'not_found'),
        errorResponse(500, 'internal'),
      ]) {
        final rec = Recorder((r, i) => response);
        await expectLater(
          clientFor(rec).search.autocomplete('cafe'),
          throwsA(isA<EzconGeoException>()),
        );
        expect(rec.requests, hasLength(1));
      }
    });

    test('POST is never retried', () async {
      final rec = Recorder((r, i) => errorResponse(503, 'unavailable'));
      final client = clientFor(rec);
      await expectLater(
        client.routing.route([
          const LatLng(10.29, 105.75),
          const LatLng(10.3, 105.76),
        ]),
        throwsA(isA<EzconGeoException>()),
      );
      await expectLater(
        client.routing.matrix(
          [const LatLng(10.29, 105.75)],
          [const LatLng(10.3, 105.76)],
        ),
        throwsA(isA<EzconGeoException>()),
      );
      expect(rec.requests, hasLength(2));
    });

    test('network errors are retried and reported as network', () {
      fakeAsync((async) {
        final rec = Recorder(
          (r, i) => throw http.ClientException('Connection refused', r.url),
        );
        Object? error;
        clientFor(rec, maxRetries: 1).search.autocomplete('cafe').catchError((
          Object e,
        ) {
          error = e;
          return <AutocompleteItem>[];
        });
        async.elapse(const Duration(seconds: 2));
        expect(rec.requests, hasLength(2));
        expect(
          error,
          isA<EzconGeoException>()
              .having((e) => e.code, 'code', EzconErrorCode.network)
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.statusCode, 'statusCode', isNull),
        );
      });
    });

    test('backoff delays: exponential, jittered, capped at 10 s', () {
      final transport = Transport(
        baseUrl: _base,
        apiKey: _key,
        httpClient: MockClient((_) async => jsonResponse({})),
        timeout: const Duration(seconds: 10),
        maxRetries: 2,
        random: Random(42),
      );
      const network = EzconGeoException(
        code: 'network',
        message: 'x',
        retryable: true,
      );
      for (var i = 0; i < 50; i++) {
        final d0 = transport.retryDelay(network, 0)!;
        final d1 = transport.retryDelay(network, 1)!;
        expect(d0.inMilliseconds, inInclusiveRange(150, 300));
        expect(d1.inMilliseconds, inInclusiveRange(300, 600));
        expect(transport.retryDelay(network, 10), const Duration(seconds: 10));
        final withRetryAfter = transport.retryDelay(
          const EzconGeoException(
            code: 'rate_limited',
            message: 'x',
            retryAfter: Duration(seconds: 2),
            retryable: true,
          ),
          0,
        )!;
        expect(withRetryAfter.inMilliseconds, inInclusiveRange(2150, 2300));
      }
    });
  });

  group('timeout', () {
    test('no response within the timeout → network error', () {
      fakeAsync((async) {
        final rec = Recorder((r, i) => Completer<http.Response>().future);
        final client = EzconGeoClient(
          apiKey: _key,
          baseUrl: _base,
          httpClient: rec.client,
          timeout: const Duration(seconds: 10),
          maxRetries: 0,
        );
        Object? error;
        client.search.autocomplete('cafe').catchError((Object e) {
          error = e;
          return <AutocompleteItem>[];
        });
        async.elapse(const Duration(milliseconds: 9990));
        expect(error, isNull);
        async.elapse(const Duration(milliseconds: 20));
        expect(
          error,
          isA<EzconGeoException>()
              .having((e) => e.code, 'code', EzconErrorCode.network)
              .having((e) => e.retryable, 'retryable', isTrue),
        );
      });
    });

    test('a timed-out GET is retried', () {
      fakeAsync((async) {
        final rec = Recorder(
          (r, i) => i == 0
              ? Completer<http.Response>().future
              : jsonResponse(sampleAutocomplete),
        );
        List<AutocompleteItem>? result;
        EzconGeoClient(
          apiKey: _key,
          baseUrl: _base,
          httpClient: rec.client,
          timeout: const Duration(seconds: 3),
        ).search.autocomplete('cafe').then((value) => result = value);
        async.elapse(const Duration(seconds: 4));
        expect(rec.requests, hasLength(2));
        expect(result, hasLength(2));
      });
    });

    test('default timeout is 10 s and maxRetries 2', () {
      final client = EzconGeoClient(apiKey: _key);
      expect(client.timeout, const Duration(seconds: 10));
      expect(client.maxRetries, 2);
      client.close();
    });
  });

  group('key rejection', () {
    for (final (status, code, rejected) in [
      (401, 'invalid_key', true),
      (403, 'key_inactive', true),
      (401, 'missing_key', false),
      (403, 'scope_denied', false),
      (403, 'key_restricted', false),
    ]) {
      test(
        '$code ${rejected ? 'calls' : 'does not call'} onKeyRejected',
        () async {
          final calls = <EzconGeoException>[];
          final rec = Recorder((r, i) => errorResponse(status, code));
          final client = EzconGeoClient(
            apiKey: _key,
            baseUrl: _base,
            httpClient: rec.client,
            onKeyRejected: calls.add,
          );
          await expectLater(
            client.search.autocomplete('cafe'),
            throwsA(
              isA<EzconGeoException>().having((e) => e.code, 'code', code),
            ),
          );
          expect(rec.requests, hasLength(1), reason: 'never retried');
          expect(calls, hasLength(rejected ? 1 : 0));
          if (rejected) expect(calls.single.requestId, 'req_x');
        },
      );
    }

    test('a throwing callback does not hide the API error', () async {
      final reported = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = previous);

      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: Recorder(
          (r, i) => errorResponse(401, 'invalid_key'),
        ).client,
        onKeyRejected: (_) => throw StateError('boom'),
      );
      await expectLater(
        client.search.autocomplete('cafe'),
        throwsA(isA<EzconGeoException>()),
      );
      expect(reported, hasLength(1));
      expect(reported.single.exception, isA<StateError>());
    });

    test('setApiKey: new requests use the new key', () async {
      final rec = Recorder();
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: rec.client,
        onKeyRejected: (_) {},
      );
      await client.search.autocomplete('cafe');
      client.setApiKey('ezg_pk_live_7n42DGM5Tflk9n8mt7Fhc72YMp9m');
      await client.search.autocomplete('cafe');
      expect(rec.requests[0].headers['Authorization'], 'Bearer $_key');
      expect(
        rec.requests[1].headers['Authorization'],
        'Bearer ezg_pk_live_7n42DGM5Tflk9n8mt7Fhc72YMp9m',
      );
      expect(
        () => client.setApiKey(''),
        throwsA(
          isA<EzconGeoException>().having((e) => e.code, 'code', 'missing_key'),
        ),
      );
      expect(
        () => client.setApiKey('ezg_pk_ with space'),
        throwsA(
          isA<EzconGeoException>().having((e) => e.code, 'code', 'invalid_key'),
        ),
      );
      expect(client.apiKey, 'ezg_pk_live_7n42DGM5Tflk9n8mt7Fhc72YMp9m');
    });
  });

  group('responses', () {
    test('non-JSON 200 → internal', () async {
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: MockClient((_) async => http.Response('<html>', 200)),
      );
      await expectLater(
        client.search.autocomplete('cafe'),
        throwsA(
          isA<EzconGeoException>().having((e) => e.code, 'code', 'internal'),
        ),
      );
    });

    test('200 not matching the schema → internal', () async {
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: MockClient(
          (_) async => jsonResponse({
            'place_id': 'x',
            'name': 'x',
            'address': 'x',
            'type': 'poi',
            // location missing
          }),
        ),
      );
      await expectLater(
        client.search.place('x'),
        throwsA(
          isA<EzconGeoException>()
              .having((e) => e.code, 'code', 'internal')
              .having((e) => e.message, 'message', contains('location')),
        ),
      );
    });

    test('Vietnamese text survives the round trip', () async {
      final rec = Recorder();
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        httpClient: rec.client,
      );
      final hits = await client.search.autocomplete('chợ sa đéc');
      expect(rec.requests.single.url.queryParameters['text'], 'chợ sa đéc');
      expect(hits.first.name, 'Chợ Sa Đéc');
    });
  });

  group('styleUrl', () {
    test('key and app identity', () {
      final client = EzconGeoClient(
        apiKey: _key,
        baseUrl: _base,
        platform: const EzconPlatformInfo.android('vn.x.driver'),
      );
      expect(
        client.styleUrl(EzconStyle.streets),
        '$_base/styles/streets.json?key=$_key&app=android%3Avn.x.driver',
      );
      expect(
        client.styleUrl(EzconStyle.streets, app: 'ios:vn.x.rider'),
        '$_base/styles/streets.json?key=$_key&app=ios%3Avn.x.rider',
      );
    });

    test('no app parameter without platform identity (web, desktop)', () {
      final client = EzconGeoClient(apiKey: 'KEY', baseUrl: _base);
      expect(
        client.styleUrl(EzconStyle.streets),
        '$_base/styles/streets.json?key=KEY',
      );
    });
  });

  group('EzconGeo facade', () {
    tearDown(() {
      EzconGeo.reset();
      debugDefaultTargetPlatformOverride = null;
    });

    test('throws StateError before initialize', () {
      expect(EzconGeo.isInitialized, isFalse);
      expect(() => EzconGeo.search, throwsStateError);
      expect(() => EzconGeo.setApiKey(_key), throwsStateError);
    });

    test('delegates to the default client', () async {
      final rec = Recorder();
      final rejected = <EzconGeoException>[];
      await EzconGeo.initialize(
        apiKey: _key,
        baseUrl: _base,
        platform: const EzconPlatformInfo.android('vn.x.driver'),
        httpClient: rec.client,
        onKeyRejected: rejected.add,
      );
      const here = LatLng(10.2918, 105.759);
      final hits = await EzconGeo.search.autocomplete(
        'chợ sa đéc',
        focus: here,
      );
      final place = await EzconGeo.search.place(hits.first.placeId);
      final route = await EzconGeo.routing.route([
        here,
        place.location,
      ], mode: TravelMode.motorcycle);
      final reverse = await EzconGeo.reverse(here, limit: 1);
      expect(route.distanceM, 1234.5);
      expect(reverse.results.single.distanceM, 8.2);
      expect(rec.requests.map((r) => r.url.path), [
        '/v1/autocomplete',
        '/v1/places/osm%3An%3A123',
        '/v1/route',
        '/v1/reverse',
      ]);
      expect(
        rec.requests.first.url.queryParameters['focus'],
        '10.2918,105.759',
      );
      expect(rec.requests.first.headers['X-Ezg-Platform'], 'android');

      final oldStyle = EzconGeo.styleUrl(EzconStyle.streets);
      EzconGeo.setApiKey('ezg_pk_live_7n42DGM5Tflk9n8mt7Fhc72YMp9m');
      expect(oldStyle, contains('key=$_key'));
      expect(
        EzconGeo.styleUrl(EzconStyle.streets),
        contains(
          'key=ezg_pk_live_7n42DGM5Tflk9n8mt7Fhc72YMp9m&app=android%3Avn.x.driver',
        ),
      );
    });

    test('initialize reads the app id with package_info_plus', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      PackageInfo.setMockInitialValues(
        appName: 'Driver',
        packageName: 'vn.x.driver',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '',
      );
      await EzconGeo.initialize(apiKey: _key);
      expect(
        EzconGeo.client.platform,
        const EzconPlatformInfo.android('vn.x.driver'),
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await EzconGeo.initialize(apiKey: _key);
      expect(
        EzconGeo.client.platform,
        const EzconPlatformInfo.ios('vn.x.driver'),
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      await EzconGeo.initialize(apiKey: _key);
      expect(EzconGeo.client.platform, isNull);
      expect(
        EzconGeo.styleUrl(EzconStyle.streets),
        endsWith('streets.json?key=$_key'),
      );
    });
  });
}

final samplePlaceObject = Place.fromJson(samplePlace);
