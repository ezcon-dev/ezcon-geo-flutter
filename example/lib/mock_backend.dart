// ---------------------------------------------------------------------------
// MOCK OF YOUR BACKEND — delete this file in a real app.
//
// This example has no server, so this file plays the role of
// `GET https://api.your-company.example/app-config`. In a real app that
// endpoint lives on your server, which stores the EZCON Geo publishable key
// (for example in an environment variable) and returns it to signed-in
// clients. The app's own code (main.dart, app_config.dart) never contains the
// key: it only knows the URL of its backend.
//
// For the demo, the "server" reads the key from a build-time define:
//   flutter run --dart-define=EZG_DEMO_KEY=ezg_pk_test_...
// ---------------------------------------------------------------------------

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _serverSideKey = String.fromEnvironment('EZG_DEMO_KEY');

/// An HTTP client that answers like your backend would.
http.Client mockBackendClient() => MockClient((request) async {
  await Future<void>.delayed(const Duration(milliseconds: 300)); // network
  if (request.url.path != '/app-config') {
    return http.Response('Not found', 404);
  }
  return http.Response.bytes(
    utf8.encode(jsonEncode({'maps_key': _serverSideKey})),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
});
