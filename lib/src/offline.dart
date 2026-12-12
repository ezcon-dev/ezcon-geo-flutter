import 'package:maplibre_gl/maplibre_gl.dart'
    show
        Error,
        InProgress,
        LatLngBounds,
        OfflineRegion,
        OfflineRegionDefinition,
        deleteOfflineRegion,
        downloadOfflineRegion,
        getListOfRegions,
        Success;
import 'package:flutter/services.dart' show PlatformException;

import 'client.dart';
import 'facade.dart';
import 'style.dart';

/// Offline regions of EZCON Geo maps, on Android and iOS: download the tiles
/// of an area ahead of time so the map opens fast and works without network.
///
/// This wraps maplibre_gl's offline API with the keyed style URL of
/// [EzconGeo]. Every tile downloaded counts as one `maps` request, like a tile
/// seen on screen.
///
/// The key is part of every tile URL, and MapLibre keys its cache by URL.
/// After the app switches to a new key (`EzconGeo.setApiKey`), maps ask for
/// new URLs: regions downloaded with the old key no longer serve them.
/// Download them again after a key change.
///
/// The style URL with the key is stored in each region's definition; do not
/// log an [OfflineRegion] or its definition.
abstract final class EzconOffline {
  /// Zoom levels with their own tiles. The base map has tiles up to z14,
  /// places and buildings only at z15; MapLibre draws higher zooms from those,
  /// so downloading beyond z15 only repeats the style, sprites and fonts.
  static const double maxTileZoom = 15;

  /// Starts downloading [bounds] at zooms [minZoom]–[maxZoom] and completes
  /// once the region is created, before its tiles are in. Then [onProgress]
  /// reports the percentage done (0–100), and [onDone] or [onError] (with the
  /// code that stopped it, e.g. `TILE_COUNT_LIMIT_EXCEEDED`) ends it.
  ///
  /// [maxZoom] above [maxTileZoom] is lowered to it. [metadata] is stored with
  /// the region (JSON), e.g. a name and the download time, to find it later
  /// with [list].
  ///
  /// [client] defaults to `EzconGeo.client`.
  static Future<OfflineRegion> download({
    required LatLngBounds bounds,
    double minZoom = 12,
    double maxZoom = maxTileZoom,
    EzconStyle style = EzconStyle.streets,
    Map<String, dynamic> metadata = const {},
    void Function(double percent)? onProgress,
    void Function()? onDone,
    void Function(PlatformException error)? onError,
    EzconGeoClient? client,
  }) {
    final c = client ?? EzconGeo.client;
    final top = maxZoom > maxTileZoom ? maxTileZoom : maxZoom;
    if (!(minZoom >= 0 && minZoom <= top)) {
      throw ArgumentError.value(
        minZoom,
        'minZoom',
        'must be between 0 and maxZoom ($top)',
      );
    }
    return downloadOfflineRegion(
      OfflineRegionDefinition(
        bounds: bounds,
        mapStyleUrl: c.styleUrl(style),
        minZoom: minZoom,
        maxZoom: top,
      ),
      metadata: metadata,
      onEvent: onProgress == null && onDone == null && onError == null
          ? null
          : (event) {
              switch (event) {
                case InProgress(:final progress):
                  onProgress?.call(progress);
                case Success():
                  onDone?.call();
                case Error(:final cause):
                  onError?.call(cause);
              }
            },
    );
  }

  /// The regions stored on the device, EZCON Geo or not.
  static Future<List<OfflineRegion>> list() => getListOfRegions();

  /// Deletes the region with [id] and its tiles (those no other region uses).
  static Future<void> delete(int id) => deleteOfflineRegion(id);
}
