import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import 'errors.dart';
import 'json.dart';
import 'keys.dart';
import 'models.dart';
import 'platform_info.dart';
import 'session.dart';
import 'style.dart';
import 'transport.dart';

/// A client of the EZCON Geo API v1.
///
/// Most apps use the `EzconGeo` facade, which holds one default client. Create
/// clients directly to use several keys at once or to inject an
/// [http.Client] in tests.
///
/// ```dart
/// final geo = EzconGeoClient(apiKey: config.mapsKey);
/// final hits = await geo.search.autocomplete('chợ sa đéc');
/// ```
class EzconGeoClient {
  /// Creates a client.
  ///
  /// - [apiKey]: a publishable key (`ezg_pk_…`) fetched from your server.
  ///   Secret keys (`ezg_sk_…`) are rejected with an [EzconGeoException]
  ///   whose code is `invalid_key`; an empty key with `missing_key`.
  /// - [baseUrl]: API root including `/v1`.
  /// - [httpClient]: HTTP client to use (for tests or custom networking).
  ///   When omitted the client creates one and closes it in [close].
  /// - [timeout]: per attempt, covering connection and the whole response.
  /// - [maxRetries]: extra attempts for GET requests failing with a
  ///   retryable error (network, 502/503/504, 429 with `Retry-After`).
  ///   POST requests (route, matrix) are never retried.
  /// - [onKeyRejected]: called when the server answers `invalid_key` or
  ///   `key_inactive`; fetch a fresh key from your server and call
  ///   [setApiKey].
  /// - [platform]: app identity sent as `X-Ezg-Platform` / `X-Ezg-App-Id`
  ///   and in [styleUrl]. See [EzconPlatformInfo.detect].
  /// - [autoSession]: let the SDK manage autocomplete sessions (see
  ///   [SearchApi.autocomplete]).
  EzconGeoClient({
    required String apiKey,
    String baseUrl = defaultBaseUrl,
    http.Client? httpClient,
    Duration timeout = const Duration(seconds: 10),
    int maxRetries = 2,
    KeyRejectedCallback? onKeyRejected,
    this.platform,
    this.autoSession = true,
  }) : baseUrl = _normalizeBaseUrl(baseUrl),
       _ownsHttpClient = httpClient == null {
    checkMobileApiKey(apiKey);
    if (timeout <= Duration.zero) {
      throw ArgumentError.value(timeout, 'timeout', 'must be positive');
    }
    if (maxRetries < 0) {
      throw ArgumentError.value(maxRetries, 'maxRetries', 'must be >= 0');
    }
    _transport = Transport(
      baseUrl: this.baseUrl,
      apiKey: apiKey,
      httpClient: httpClient ?? http.Client(),
      timeout: timeout,
      maxRetries: maxRetries,
      platform: platform,
      onKeyRejected: onKeyRejected,
    );
    search = SearchApi._(_transport, AutocompleteSessions(), autoSession);
    geocoding = GeocodingApi._(_transport);
    routing = RoutingApi._(_transport);
  }

  /// Production API root.
  static const defaultBaseUrl = 'https://gateway-geo.ezcon.vn/v1';

  /// API root, without a trailing slash.
  final String baseUrl;

  /// App identity sent with requests, or `null` (web, desktop, tests).
  final EzconPlatformInfo? platform;

  /// Whether autocomplete sessions are managed automatically.
  final bool autoSession;

  final bool _ownsHttpClient;
  late final Transport _transport;

  /// Autocomplete and place details.
  late final SearchApi search;

  /// Coordinates to address.
  late final GeocodingApi geocoding;

  /// Routes and distance matrices.
  late final RoutingApi routing;

  /// The key used for new requests and new maps.
  String get apiKey => _transport.apiKey;

  /// Request timeout (per attempt).
  Duration get timeout => _transport.timeout;

  /// Retries for GET requests.
  int get maxRetries => _transport.maxRetries;

  /// Replaces the key. Requests sent from now on and maps opened from now on
  /// use [apiKey]; maps already open keep the key they were opened with.
  ///
  /// Throws an [EzconGeoException] (`invalid_key` / `missing_key`) for a
  /// secret or empty key, leaving the current key in place.
  void setApiKey(String apiKey) {
    checkMobileApiKey(apiKey);
    _transport.apiKey = apiKey;
  }

  /// Shortcut for [GeocodingApi.reverse].
  Future<ReverseResult> reverse(LatLng point, {int? limit}) =>
      geocoding.reverse(point, limit: limit);

  /// URL of a MapLibre style, carrying the key as `?key=` and the app
  /// identity as `&app=` (MapLibre cannot send our headers with the style,
  /// tile and glyph requests, so the gateway reads these instead).
  ///
  /// [app] overrides the identity from [platform], e.g. `android:vn.x.driver`.
  String styleUrl(EzconStyle style, {String? app}) => buildStyleUrl(
    baseUrl: baseUrl,
    apiKey: apiKey,
    style: style,
    app: app ?? platform?.appParam,
  );

  /// Closes the HTTP client if this client created it.
  void close() {
    if (_ownsHttpClient) _transport.httpClient.close();
  }

  static String _normalizeBaseUrl(String url) {
    var result = url.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    final uri = Uri.tryParse(result);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(url, 'baseUrl', 'must be an absolute URL');
    }
    return result;
  }
}

/// Builds a style URL (internal; see [EzconGeoClient.styleUrl]).
String buildStyleUrl({
  required String baseUrl,
  required String apiKey,
  required EzconStyle style,
  String? app,
}) {
  final buffer = StringBuffer(baseUrl)
    ..write('/styles/')
    ..write(Uri.encodeComponent(style.id))
    ..write('.json?key=')
    ..write(Uri.encodeQueryComponent(apiKey));
  if (app != null && app.isNotEmpty) {
    buffer
      ..write('&app=')
      ..write(Uri.encodeQueryComponent(app));
  }
  return buffer.toString();
}

EzconGeoException _invalid(String message) =>
    EzconGeoException(code: EzconErrorCode.invalidArgument, message: message);

T _parse<T>(JsonMap json, T Function(JsonMap json) parse) {
  try {
    return parse(json);
  } on FormatException catch (error) {
    throw EzconGeoException(
      code: EzconErrorCode.internal,
      message: 'Unexpected response: ${error.message}',
    );
  }
}

void _checkLimit(int? limit) {
  if (limit != null && (limit < 1 || limit > 10)) {
    throw _invalid('limit must be between 1 and 10, got $limit');
  }
}

void _checkPoint(LatLng point, String name) {
  if (!point.latitude.isFinite || !point.longitude.isFinite) {
    throw _invalid('$name must have finite coordinates');
  }
}

void _checkSession(String? session) {
  if (session != null && (session.isEmpty || session.length > 64)) {
    throw _invalid('session must be 1–64 characters');
  }
}

/// Autocomplete and place details (`search` scope).
class SearchApi {
  SearchApi._(this._transport, this._sessions, this._autoSession);

  final Transport _transport;
  final AutocompleteSessions _sessions;
  final bool _autoSession;

  /// Suggestions while the user types. Results have no coordinates: call
  /// [place] with the chosen [AutocompleteItem.placeId].
  ///
  /// - [text]: 2–200 characters.
  /// - [focus]: favour results near this point (e.g. the user's position).
  /// - [limit]: 1–10, server default 5.
  /// - [session]: leave `null` to let the SDK manage the session: one id is
  ///   reused for all keystrokes until [place] is called or 3 minutes have
  ///   passed. Pass an id only to manage sessions yourself.
  ///
  /// Invalid arguments throw an [EzconGeoException] with code
  /// `invalid_argument` before anything is sent.
  Future<List<AutocompleteItem>> autocomplete(
    String text, {
    LatLng? focus,
    int? limit,
    String? session,
  }) async {
    final length = text.runes.length;
    if (length < 2 || length > 200) {
      throw _invalid('text must be 2–200 characters, got $length');
    }
    _checkLimit(limit);
    _checkSession(session);
    if (focus != null) _checkPoint(focus, 'focus');

    final sessionId = session ?? (_autoSession ? _sessions.current() : null);
    final json = await _transport.get('/autocomplete', {
      'text': text,
      if (focus != null)
        'focus':
            '${formatCoordinate(focus.latitude)},'
            '${formatCoordinate(focus.longitude)}',
      if (limit != null) 'limit': '$limit',
      'session': ?sessionId,
    });
    return _parse(
      json,
      (json) => List<AutocompleteItem>.unmodifiable(
        reqList(json, 'results', AutocompleteItem.fromJson),
      ),
    );
  }

  /// Details and coordinates of a place.
  ///
  /// Sends the current autocomplete session (unless [session] is given) and
  /// ends it: the next [autocomplete] call starts a new session.
  Future<Place> place(String placeId, {String? session}) async {
    if (placeId.isEmpty || placeId.length > 64) {
      throw _invalid('placeId must be 1–64 characters');
    }
    _checkSession(session);
    final sessionId = session ?? (_autoSession ? _sessions.take() : null);
    final json = await _transport.get(
      '/places/${Uri.encodeComponent(placeId)}',
      {'session': ?sessionId},
    );
    return _parse(json, Place.fromJson);
  }

  /// The autocomplete session the SDK is currently using, if any.
  String? get currentSession => _sessions.active;

  /// Ends the current autocomplete session without fetching a place, e.g.
  /// when the user closes the search screen.
  void endSession() => _sessions.reset();
}

/// Coordinates to address (`reverse` scope).
class GeocodingApi {
  GeocodingApi._(this._transport);

  final Transport _transport;

  /// Address candidates around [point], nearest first, plus the commune and
  /// province containing it. [limit]: 1–10, server default 3.
  Future<ReverseResult> reverse(LatLng point, {int? limit}) async {
    _checkPoint(point, 'point');
    _checkLimit(limit);
    final json = await _transport.get('/reverse', {
      'lat': formatCoordinate(point.latitude),
      'lng': formatCoordinate(point.longitude),
      if (limit != null) 'limit': '$limit',
    });
    return _parse(json, ReverseResult.fromJson);
  }
}

/// Routes and matrices (`route` and `matrix` scopes).
class RoutingApi {
  RoutingApi._(this._transport);

  final Transport _transport;

  /// A route through 2–8 [points], in order.
  ///
  /// [mode] defaults to the server's default when omitted. Set [steps] to
  /// `false` to skip turn-by-turn instructions.
  ///
  /// Not retried automatically (POST).
  Future<RouteResult> route(
    List<LatLng> points, {
    TravelMode? mode,
    bool steps = true,
  }) async {
    if (points.length < 2 || points.length > 8) {
      throw _invalid('route needs 2–8 points, got ${points.length}');
    }
    for (final p in points) {
      _checkPoint(p, 'points');
    }
    final json = await _transport.post('/route', {
      'points': [for (final p in points) latLngToJson(p)],
      if (mode != null) 'mode': mode.value,
      'steps': steps,
    });
    return _parse(json, RouteResult.fromJson);
  }

  /// Travel times and distances from each of [sources] to each of
  /// [destinations], each 1–25 points.
  ///
  /// Not retried automatically (POST).
  Future<MatrixResult> matrix(
    List<LatLng> sources,
    List<LatLng> destinations, {
    TravelMode? mode,
  }) async {
    if (sources.isEmpty || sources.length > 25) {
      throw _invalid('matrix needs 1–25 sources, got ${sources.length}');
    }
    if (destinations.isEmpty || destinations.length > 25) {
      throw _invalid(
        'matrix needs 1–25 destinations, got ${destinations.length}',
      );
    }
    for (final p in [...sources, ...destinations]) {
      _checkPoint(p, 'points');
    }
    final json = await _transport.post('/matrix', {
      'sources': [for (final p in sources) latLngToJson(p)],
      'destinations': [for (final p in destinations) latLngToJson(p)],
      if (mode != null) 'mode': mode.value,
    });
    return _parse(json, MatrixResult.fromJson);
  }
}
