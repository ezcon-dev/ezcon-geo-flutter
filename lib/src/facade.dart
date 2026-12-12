import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import 'client.dart';
import 'keys.dart';
import 'models.dart';
import 'platform_info.dart';
import 'style.dart';
import 'transport.dart';
import 'version.dart';

/// Entry point of the SDK, holding one default [EzconGeoClient].
///
/// ```dart
/// // The key comes from your own server at startup, never hard-coded.
/// await EzconGeo.initialize(apiKey: appConfig.mapsKey);
/// final hits = await EzconGeo.search.autocomplete('chợ sa đéc', focus: here);
/// final place = await EzconGeo.search.place(hits.first.placeId);
/// final route = await EzconGeo.routing.route(
///   [origin, place.location],
///   mode: TravelMode.motorcycle,
/// );
/// ```
abstract final class EzconGeo {
  static EzconGeoClient? _client;

  /// SDK version, e.g. `1.0.0`.
  static const String version = ezconGeoSdkVersion;

  /// Creates the default client. Call it once the app has received its key
  /// from its own server, before opening the first map. Calling it again
  /// replaces the default client (maps already open keep their key).
  ///
  /// [platform] defaults to [EzconPlatformInfo.detect] (package name on
  /// Android, bundle ID on iOS, nothing on web and desktop); pass a value to
  /// override it, e.g. in tests. See [EzconGeoClient.new] for the other
  /// parameters.
  ///
  /// Throws an [EzconGeoException] with code `invalid_key` for a secret key
  /// (`ezg_sk_…`) or `missing_key` for an empty one; nothing is sent.
  static Future<void> initialize({
    required String apiKey,
    String baseUrl = EzconGeoClient.defaultBaseUrl,
    Duration timeout = const Duration(seconds: 10),
    int maxRetries = 2,
    KeyRejectedCallback? onKeyRejected,
    EzconPlatformInfo? platform,
    http.Client? httpClient,
  }) async {
    // Validate before any await, so a bad key fails fast and nothing changes.
    checkMobileApiKey(apiKey);
    final identity = platform ?? await EzconPlatformInfo.detect();
    // The previous client is not closed: requests in flight may still use it.
    _client = EzconGeoClient(
      apiKey: apiKey,
      baseUrl: baseUrl,
      timeout: timeout,
      maxRetries: maxRetries,
      onKeyRejected: onKeyRejected,
      platform: identity,
      httpClient: httpClient,
    );
  }

  /// Whether [initialize] has completed.
  static bool get isInitialized => _client != null;

  /// The default client. Throws a [StateError] before [initialize].
  static EzconGeoClient get client {
    final client = _client;
    if (client == null) {
      throw StateError(
        'EzconGeo is not initialized. Fetch the key from your server, then '
        'call `await EzconGeo.initialize(apiKey: …)`.',
      );
    }
    return client;
  }

  /// Replaces the key of the default client. New requests and maps opened
  /// from now on use it; maps already open keep their key.
  ///
  /// Throws an [EzconGeoException] for a secret or empty key.
  static void setApiKey(String apiKey) => client.setApiKey(apiKey);

  /// Autocomplete and place details.
  static SearchApi get search => client.search;

  /// Coordinates to address.
  static GeocodingApi get geocoding => client.geocoding;

  /// Routes and matrices.
  static RoutingApi get routing => client.routing;

  /// Shortcut for `EzconGeo.geocoding.reverse`.
  static Future<ReverseResult> reverse(LatLng point, {int? limit}) =>
      client.reverse(point, limit: limit);

  /// Style URL for [style] with the current key; see
  /// [EzconGeoClient.styleUrl].
  static String styleUrl(EzconStyle style, {String? app}) =>
      client.styleUrl(style, app: app);

  /// Forgets the default client (for tests).
  @visibleForTesting
  static void reset() {
    _client = null;
  }
}
