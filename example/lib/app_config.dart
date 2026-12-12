import 'dart:convert';

import 'package:http/http.dart' as http;

/// Configuration the app receives from ITS OWN server at startup.
///
/// The EZCON Geo key is a value of this configuration, like a feature flag:
/// it is never written in the app's source code. Rotating the key then only
/// needs a change on the server, and old app versions pick up the new key
/// at their next start (docs/KEYS.md section 3).
class AppConfig {
  const AppConfig({required this.mapsKey});

  factory AppConfig.fromJson(Map<String, dynamic> json) =>
      AppConfig(mapsKey: json['maps_key'] as String? ?? '');

  /// Publishable EZCON Geo key (`ezg_pk_…`), restricted to this app's
  /// package name / bundle ID in the EZCON Geo console.
  final String mapsKey;
}

/// Client side of "get the configuration from our server".
///
/// In a real app [configUrl] is your backend (authenticated like your other
/// API calls), and you would also cache the last [AppConfig] on the device
/// so the map can open immediately on the next start.
class AppConfigApi {
  AppConfigApi({required this.configUrl, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final Uri configUrl;
  final http.Client _http;

  Future<AppConfig> fetch() async {
    final response = await _http.get(
      configUrl,
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw Exception('App config: HTTP ${response.statusCode}');
    }
    return AppConfig.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }
}
