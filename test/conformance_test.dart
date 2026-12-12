// Runs the cases shared by every EZCON Geo SDK (test/conformance/*.json, copied
// from the conformance/ folder of https://github.com/ezcon-dev/ezcon-geo-js).
// The JSON files are read at test time: a change there is picked up without
// touching this file.

import 'dart:convert';

import 'package:ezcon_geo/ezcon_geo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/helpers.dart';

/// Maps a conformance `call` to the Dart API.
Future<Object?> invoke(
  EzconGeoClient client,
  String call,
  Map<String, dynamic> args,
) {
  TravelMode? mode(Object? value) =>
      value == null ? null : TravelMode.values.byName(value as String);
  List<LatLng> points(Object? value) => [
    for (final p in value! as List) latLngOf(p),
  ];

  switch (call) {
    case 'autocomplete':
      return client.search.autocomplete(
        args['text'] as String,
        focus: args['focus'] == null ? null : latLngOf(args['focus']),
        limit: args['limit'] as int?,
        session: args['session'] as String?,
      );
    case 'place':
      return client.search.place(
        args['place_id'] as String,
        session: args['session'] as String?,
      );
    case 'reverse':
      return client.geocoding.reverse(
        LatLng(
          (args['lat'] as num).toDouble(),
          (args['lng'] as num).toDouble(),
        ),
        limit: args['limit'] as int?,
      );
    case 'route':
      return client.routing.route(
        points(args['points']),
        mode: mode(args['mode']),
      );
    case 'matrix':
      return client.routing.matrix(
        points(args['sources']),
        points(args['destinations']),
        mode: mode(args['mode']),
      );
    default:
      throw UnimplementedError('Conformance call "$call" is not mapped');
  }
}

void main() {
  group('requests.json', () {
    final spec = loadConformance('requests.json');
    final config = spec['config'] as Map<String, dynamic>;
    final baseUrl = config['base_url'] as String;
    final apiKey = config['api_key'] as String;
    final base = Uri.parse(baseUrl);
    final requiredHeaders = (spec['required_headers'] as Map)
        .cast<String, String>();
    final cases = (spec['cases'] as List).cast<Map<String, dynamic>>();

    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      final call = c['call'] as String;
      final args = (c['args'] as Map).cast<String, dynamic>();

      test('case $i: $call ${jsonEncode(args)}', () async {
        if (call == 'styleUrl') {
          final client = EzconGeoClient(apiKey: apiKey, baseUrl: baseUrl);
          addTearDown(client.close);
          final url = client.styleUrl(
            EzconStyle.values.byName(args['style'] as String),
            app: args['app'] as String?,
          );
          expect(url, c['url']);
          return;
        }

        final requests = <http.Request>[];
        final mock = MockClient((request) async {
          requests.add(request);
          return jsonResponse(sampleResponseFor(request.url.path));
        });
        // Sessions are passed explicitly by the cases ("args.session"), so
        // the automatic session is turned off here: case 1 expects no
        // `session` parameter when none is given.
        final client = EzconGeoClient(
          apiKey: apiKey,
          baseUrl: baseUrl,
          httpClient: mock,
          autoSession: false,
        );

        await invoke(client, call, args);

        expect(requests, hasLength(1));
        final request = requests.single;
        expect(request.method, c['method']);
        expect(request.url.scheme, base.scheme);
        expect(request.url.host, base.host);
        expect(request.url.path, '${base.path}${c['path']}');
        expect(
          request.url.queryParameters,
          (c['query'] as Map).cast<String, String>(),
        );
        requiredHeaders.forEach((name, value) {
          expect(request.headers[name], value, reason: 'header $name');
        });
        if (c.containsKey('body')) {
          expect(
            request.headers['content-type'],
            startsWith('application/json'),
          );
          expect(jsonDecode(request.body), c['body']);
        } else {
          expect(request.body, isEmpty);
        }
      });
    }

    final validation = (spec['client_side_validation'] as List)
        .cast<Map<String, dynamic>>();
    for (var i = 0; i < validation.length; i++) {
      final c = validation[i];
      test('client-side validation $i: ${c['call']}', () async {
        var sent = 0;
        final client = EzconGeoClient(
          apiKey: apiKey,
          baseUrl: baseUrl,
          httpClient: MockClient((_) async {
            sent++;
            return jsonResponse({});
          }),
        );
        await expectLater(
          invoke(client, c['call'] as String, (c['args'] as Map).cast()),
          throwsA(
            isA<EzconGeoException>().having(
              (e) => e.code,
              'code',
              c['expect_code'],
            ),
          ),
        );
        expect(sent, 0, reason: 'invalid calls must not reach the network');
      });
    }

    group('mobile_rejects_secret_key', () {
      final c = spec['mobile_rejects_secret_key'] as Map<String, dynamic>;
      final secretKey = c['api_key'] as String;
      final expectCode = c['expect_code'] as String;
      final throwsExpected = throwsA(
        isA<EzconGeoException>().having((e) => e.code, 'code', expectCode),
      );

      tearDown(EzconGeo.reset);

      test('EzconGeoClient constructor', () {
        expect(() => EzconGeoClient(apiKey: secretKey), throwsExpected);
      });

      test('EzconGeo.initialize sends nothing', () async {
        var sent = 0;
        await expectLater(
          EzconGeo.initialize(
            apiKey: secretKey,
            platform: const EzconPlatformInfo.android('vn.x.driver'),
            httpClient: MockClient((_) async {
              sent++;
              return jsonResponse({});
            }),
          ),
          throwsExpected,
        );
        expect(EzconGeo.isInitialized, isFalse);
        expect(sent, 0);
      });

      test('setApiKey keeps the previous key', () async {
        await EzconGeo.initialize(
          apiKey: 'ezg_pk_test_000SYW7RiJxkEgOGusQGwp49gwe7',
          platform: const EzconPlatformInfo.android('vn.x.driver'),
        );
        expect(() => EzconGeo.setApiKey(secretKey), throwsExpected);
        expect(
          EzconGeo.client.apiKey,
          'ezg_pk_test_000SYW7RiJxkEgOGusQGwp49gwe7',
        );
      });
    });
  });

  group('errors.json', () {
    final spec = loadConformance('errors.json');
    final cases = (spec['cases'] as List).cast<Map<String, dynamic>>();

    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      final expected = c['expect'] as Map<String, dynamic>;
      final status = c['status'] as int;
      final rawBody = c['body'];
      final body = rawBody is String ? rawBody : jsonEncode(rawBody);
      final headers = (c['headers'] as Map).cast<String, String>();

      void checkError(EzconGeoException e) {
        expect(e.code, expected['code']);
        expect(e.retryable, expected['retryable']);
        expect(e.isKeyRejected, expected['key_rejected']);
        expect(e.statusCode, status);
        if (expected.containsKey('retry_after_s')) {
          expect(
            e.retryAfter,
            Duration(seconds: expected['retry_after_s'] as int),
          );
        }
        if (rawBody is Map && rawBody['error'] is Map) {
          expect(e.requestId, (rawBody['error'] as Map)['request_id']);
          expect(e.message, (rawBody['error'] as Map)['message']);
        }
      }

      test('case $i: HTTP $status → ${expected['code']} (mapping)', () {
        checkError(
          EzconGeoException.fromResponse(
            statusCode: status,
            body: body,
            headers: headers,
          ),
        );
      });

      test(
        'case $i: HTTP $status → ${expected['code']} (through a request)',
        () async {
          var sent = 0;
          final rejected = <EzconGeoException>[];
          final client = EzconGeoClient(
            apiKey: 'KEY',
            baseUrl: 'https://api.example.test/v1',
            maxRetries: 0,
            onKeyRejected: rejected.add,
            httpClient: MockClient((_) async {
              sent++;
              return http.Response.bytes(
                utf8.encode(body),
                status,
                headers: headers,
              );
            }),
          );
          try {
            await client.search.autocomplete('cafe');
            fail('expected an EzconGeoException');
          } on EzconGeoException catch (e) {
            checkError(e);
          }
          expect(sent, 1);
          expect(
            rejected,
            hasLength(expected['key_rejected'] == true ? 1 : 0),
            reason: 'onKeyRejected calls',
          );
        },
      );
    }
  });

  group('polyline.json', () {
    final spec = loadConformance('polyline.json');
    final cases = (spec['cases'] as List).cast<Map<String, dynamic>>();
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      test('case $i: "${c['encoded']}" (precision ${c['precision']})', () {
        final decoded = decodePolyline(
          c['encoded'] as String,
          c['precision'] as int,
        );
        final expected = (c['points'] as List).map(latLngOf).toList();
        expect(decoded, hasLength(expected.length));
        for (var j = 0; j < expected.length; j++) {
          expect(decoded[j].latitude, closeTo(expected[j].latitude, 1e-9));
          expect(decoded[j].longitude, closeTo(expected[j].longitude, 1e-9));
        }
      });
    }
  });

  group('format.json', () {
    final spec = loadConformance('format.json');
    for (final c in (spec['distance'] as List).cast<Map<String, dynamic>>()) {
      test('distance ${c['m']} m → "${c['text']}"', () {
        expect(formatDistance(c['m'] as num), c['text']);
      });
    }
    for (final c in (spec['duration'] as List).cast<Map<String, dynamic>>()) {
      test('duration ${c['s']} s → "${c['text']}"', () {
        expect(formatDuration(c['s'] as num), c['text']);
      });
    }
  });

  group('key_format.json (prefix logic only)', () {
    final spec = loadConformance('key_format.json');
    for (final c in (spec['generated'] as List).cast<Map<String, dynamic>>()) {
      final key = c['key'] as String;
      final kind = c['kind'] as String;
      test('$key is $kind', () {
        expect(EzconKeyKind.of(key).name, kind);
        if (kind == 'secret') {
          expect(
            () => EzconGeoClient(apiKey: key),
            throwsA(
              isA<EzconGeoException>().having(
                (e) => e.code,
                'code',
                EzconErrorCode.invalidKey,
              ),
            ),
          );
        } else {
          final client = EzconGeoClient(apiKey: key);
          expect(client.apiKey, key);
          client.close();
        }
      });
    }
    for (final c in (spec['invalid'] as List).cast<Map<String, dynamic>>()) {
      final key = c['key'] as String;
      test('invalid "$key" (${c['why']}): only rejected locally if empty', () {
        expect(EzconKeyKind.of(key), isNot(EzconKeyKind.secret));
        if (key.isEmpty) {
          expect(
            () => EzconGeoClient(apiKey: key),
            throwsA(
              isA<EzconGeoException>().having(
                (e) => e.code,
                'code',
                EzconErrorCode.missingKey,
              ),
            ),
          );
        } else {
          // Checksum and format are the server's job (401 invalid_key).
          final client = EzconGeoClient(apiKey: key);
          expect(client.apiKey, key);
          client.close();
        }
      });
    }
  });
}
