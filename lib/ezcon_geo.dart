/// Flutter SDK for EZCON Geo: search, reverse geocoding, routing, matrix and
/// MapLibre maps for Vietnam.
///
/// ```dart
/// // The key comes from your own server at startup, never hard-coded.
/// await EzconGeo.initialize(apiKey: appConfig.mapsKey);
///
/// final hits = await EzconGeo.search.autocomplete('chợ sa đéc', focus: here);
/// final place = await EzconGeo.search.place(hits.first.placeId);
/// final route = await EzconGeo.routing.route(
///   [origin, place.location],
///   mode: TravelMode.motorcycle,
/// );
///
/// EzconMap(
///   style: EzconStyle.streets,
///   initialCamera: CameraPosition(target: here, zoom: 14),
///   onMapCreated: (controller) => controller.showRoute(route),
/// )
/// ```
///
/// Coordinates use maplibre_gl's [LatLng], re-exported here together with
/// [LatLngBounds], [CameraPosition], [CameraUpdate], [MinMaxZoomPreference],
/// [MapLibreMapController], [CameraMoveReason], [CompassViewPosition] and the
/// callback types of [EzconMap].
library;

export 'package:maplibre_gl/maplibre_gl.dart'
    show
        CameraMoveReason,
        CameraPosition,
        CameraUpdate,
        CompassViewPosition,
        LatLng,
        LatLngBounds,
        MapLibreMapController,
        MinMaxZoomPreference,
        OfflineRegion,
        OnCameraIdleCallback,
        OnCameraMoveCallback,
        OnCameraMoveStartedCallback,
        OnMapClickCallback,
        OnMapIdleCallback,
        OnMapLongClickCallback;

export 'src/client.dart'
    show EzconGeoClient, GeocodingApi, RoutingApi, SearchApi;
export 'src/errors.dart' show EzconErrorCode, EzconGeoException;
export 'src/facade.dart' show EzconGeo;
export 'src/format.dart' show formatDistance, formatDuration;
export 'src/geo.dart' show computeBounds, decodePolyline;
export 'src/keys.dart' show EzconKeyKind;
export 'src/map/ezcon_map.dart'
    show
        EzconAttribution,
        EzconMap,
        EzconMapController,
        EzconMapCreatedCallback,
        EzconMarker,
        ezconAttributionText;
export 'src/models.dart';
export 'src/offline.dart' show EzconOffline;
export 'src/platform_info.dart' show EzconPlatform, EzconPlatformInfo;
export 'src/style.dart' show EzconStyle;
export 'src/transport.dart' show KeyRejectedCallback;
