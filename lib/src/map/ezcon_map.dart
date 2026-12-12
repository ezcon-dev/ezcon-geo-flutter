import 'dart:async';
import 'dart:math' show Point;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../client.dart';
import '../facade.dart';
import '../geo.dart';
import '../models.dart';
import '../style.dart';

/// Attribution shown on every [EzconMap]; there is deliberately no option to
/// hide it. The credit of the other data sources (Microsoft, Google, Overture
/// Maps Foundation) is in MapLibre's (i) button, which [EzconMap] always keeps.
const String ezconAttributionText = 'EZCON Geo';

/// Called when an [EzconMap] is ready to be controlled.
typedef EzconMapCreatedCallback = void Function(EzconMapController controller);

/// A MapLibre map showing an EZCON Geo style.
///
/// The style URL (with the key) is fixed when the map is first built: calling
/// `EzconGeo.setApiKey` later affects maps opened afterwards, not this one.
///
/// The attribution "EZCON Geo" is always
/// shown; [attributionAlignment] only moves it.
///
/// ```dart
/// EzconMap(
///   style: EzconStyle.streets,
///   initialCamera: CameraPosition(target: here, zoom: 14),
///   onMapCreated: (controller) => controller.showRoute(route),
/// )
/// ```
class EzconMap extends StatefulWidget {
  /// Creates a map.
  const EzconMap({
    super.key,
    this.style = EzconStyle.streets,
    this.initialCamera,
    this.onMapCreated,
    this.onStyleLoaded,
    this.client,
    this.onMapClick,
    this.onMapLongClick,
    this.onCameraIdle,
    this.onCameraMoveStarted,
    this.onCameraMove,
    this.onMapIdle,
    this.myLocationEnabled = false,
    this.compassEnabled = true,
    this.rotateGesturesEnabled = true,
    this.scrollGesturesEnabled = true,
    this.zoomGesturesEnabled = true,
    this.tiltGesturesEnabled = true,
    this.trackCameraPosition = false,
    this.minMaxZoomPreference = MinMaxZoomPreference.unbounded,
    this.attributionAlignment = AlignmentDirectional.bottomStart,
    this.attributionButtonMargins,
    this.compassViewPosition,
    this.compassViewMargins,
    this.foregroundLoadColor = const Color(0x00000000),
    this.gestureRecognizers,
  });

  /// Map style.
  final EzconStyle style;

  /// Initial camera. When `null`, the style's default camera is used.
  final CameraPosition? initialCamera;

  /// Called once the native map exists. The controller can be used right
  /// away: drawing calls wait for the style to load.
  final EzconMapCreatedCallback? onMapCreated;

  /// Called each time the style has finished loading.
  final VoidCallback? onStyleLoaded;

  /// Client whose key and app identity build the style URL. Defaults to
  /// `EzconGeo.client` (requires `EzconGeo.initialize`).
  final EzconGeoClient? client;

  /// Tap on the map.
  final OnMapClickCallback? onMapClick;

  /// Long press on the map.
  final OnMapLongClickCallback? onMapLongClick;

  /// The camera stopped moving.
  final OnCameraIdleCallback? onCameraIdle;

  /// The camera started moving, with the reason: [CameraMoveReason.gesture]
  /// for the user's finger (pan, pinch, fling…), otherwise
  /// [CameraMoveReason.programmatic].
  final OnCameraMoveStartedCallback? onCameraMoveStarted;

  /// The camera moved. Called only when [trackCameraPosition] is true.
  final OnCameraMoveCallback? onCameraMove;

  /// The map finished rendering every tile in view (no more loading). Use it
  /// as the "first full frame" signal, e.g. to fade out a placeholder.
  final OnMapIdleCallback? onMapIdle;

  /// Show the user's location (requires location permission in the app).
  final bool myLocationEnabled;

  /// Show a compass when the map is rotated.
  final bool compassEnabled;

  /// Allow rotating with two fingers.
  final bool rotateGesturesEnabled;

  /// Allow panning.
  final bool scrollGesturesEnabled;

  /// Allow zooming.
  final bool zoomGesturesEnabled;

  /// Allow tilting.
  final bool tiltGesturesEnabled;

  /// Keep `controller.mapLibreController.cameraPosition` up to date while
  /// the camera moves.
  final bool trackCameraPosition;

  /// Zoom range.
  final MinMaxZoomPreference minMaxZoomPreference;

  /// Corner of the attribution. It cannot be hidden.
  final AlignmentGeometry attributionAlignment;

  /// Offset of MapLibre's (i) button from the bottom-right corner, in
  /// logical pixels (e.g. to clear a bottom sheet). The button cannot be
  /// hidden: it holds the full credit of every data source.
  final Point<num>? attributionButtonMargins;

  /// Corner of the compass. Default: MapLibre's (top right).
  final CompassViewPosition? compassViewPosition;

  /// Offset of the compass from its corner, in logical pixels.
  final Point<num>? compassViewMargins;

  /// Color shown while the map loads (before the first tiles). Default:
  /// transparent.
  final Color foregroundLoadColor;

  /// Gestures the map should take from enclosing scrollables.
  final Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers;

  @override
  State<EzconMap> createState() => _EzconMapState();
}

class _EzconMapState extends State<EzconMap> {
  late final EzconGeoClient _client;
  late final String _apiKey; // fixed for the life of this map
  late String _styleUrl;
  EzconMapController? _controller;

  @override
  void initState() {
    super.initState();
    _client = widget.client ?? EzconGeo.client;
    _apiKey = _client.apiKey;
    _styleUrl = _buildStyleUrl();
  }

  String _buildStyleUrl() => buildStyleUrl(
    baseUrl: _client.baseUrl,
    apiKey: _apiKey,
    style: widget.style,
    app: _client.platform?.appParam,
  );

  @override
  void didUpdateWidget(EzconMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style != widget.style) _styleUrl = _buildStyleUrl();
  }

  @override
  void dispose() {
    _controller?._markDisposed();
    super.dispose();
  }

  void _onMapCreated(MapLibreMapController mapController) {
    if (!mounted) return;
    final controller = EzconMapController._(mapController);
    _controller = controller;
    widget.onMapCreated?.call(controller);
  }

  void _onStyleLoaded() {
    _controller?._markStyleLoaded();
    widget.onStyleLoaded?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        Positioned.fill(
          child: MapLibreMap(
            styleString: _styleUrl,
            initialCameraPosition: widget.initialCamera,
            onMapCreated: _onMapCreated,
            onStyleLoadedCallback: _onStyleLoaded,
            onMapClick: widget.onMapClick,
            onMapLongClick: widget.onMapLongClick,
            onCameraIdle: widget.onCameraIdle,
            onCameraMoveStarted: widget.onCameraMoveStarted,
            onCameraMove: widget.onCameraMove,
            onMapIdle: widget.onMapIdle,
            myLocationEnabled: widget.myLocationEnabled,
            compassEnabled: widget.compassEnabled,
            rotateGesturesEnabled: widget.rotateGesturesEnabled,
            scrollGesturesEnabled: widget.scrollGesturesEnabled,
            zoomGesturesEnabled: widget.zoomGesturesEnabled,
            tiltGesturesEnabled: widget.tiltGesturesEnabled,
            trackCameraPosition: widget.trackCameraPosition,
            minMaxZoomPreference: widget.minMaxZoomPreference,
            gestureRecognizers: widget.gestureRecognizers,
            attributionButtonPosition: AttributionButtonPosition.bottomRight,
            attributionButtonMargins: widget.attributionButtonMargins,
            compassViewPosition: widget.compassViewPosition,
            compassViewMargins: widget.compassViewMargins,
            foregroundLoadColor: widget.foregroundLoadColor,
          ),
        ),
        Positioned.fill(
          child: SafeArea(
            child: Align(
              alignment: widget.attributionAlignment.resolve(
                Directionality.maybeOf(context) ?? TextDirection.ltr,
              ),
              child: const EzconAttribution(),
            ),
          ),
        ),
      ],
    );
  }
}

/// The attribution label of [EzconMap]: "EZCON Geo". Use it if you build your own map view on an EZCON Geo style.
class EzconAttribution extends StatelessWidget {
  /// Creates the attribution label.
  const EzconAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xCCFFFFFF),
            borderRadius: BorderRadius.circular(3),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: Text(
              ezconAttributionText,
              textDirection: TextDirection.ltr,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                height: 1.3,
                color: Color(0xFF333333),
                decoration: TextDecoration.none,
                fontWeight: FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A marker added with [EzconMapController.addMarker].
class EzconMarker {
  EzconMarker._(this.position, this._circle);

  /// Where the marker is.
  final LatLng position;
  final Circle _circle;
}

/// Controls an [EzconMap]: draw routes and markers, move the camera.
///
/// Drawing calls wait for the style to load, so they can be called from
/// `onMapCreated`. After the map is disposed they do nothing (except
/// [addMarker], which throws a [StateError]).
class EzconMapController {
  EzconMapController._(this.mapLibreController);

  /// Wraps an existing maplibre_gl controller, for tests. Drawing calls wait
  /// for [styleLoaded] (default: already loaded).
  @visibleForTesting
  EzconMapController.forTesting(
    this.mapLibreController, {
    Future<void>? styleLoaded,
  }) {
    unawaited(
      (styleLoaded ?? Future<void>.value()).then((_) => _markStyleLoaded()),
    );
  }

  /// Default route color.
  static const defaultRouteColor = Color(0xFF1A73E8);

  /// Default marker color.
  static const defaultMarkerColor = Color(0xFFE53935);

  /// The underlying maplibre_gl controller, for anything this class does not
  /// cover (layers, sources, symbols, camera queries…).
  final MapLibreMapController mapLibreController;

  final Completer<void> _style = Completer<void>();
  bool _disposed = false;
  Line? _routeLine;
  final List<EzconMarker> _markers = [];
  Future<void> _queue = Future<void>.value();

  /// Completes when the style has loaded (or the map was disposed first).
  Future<void> get styleLoaded => _style.future;

  /// Whether the map widget was disposed.
  bool get isDisposed => _disposed;

  /// Markers currently on the map.
  List<EzconMarker> get markers => List.unmodifiable(_markers);

  void _markStyleLoaded() {
    if (!_style.isCompleted) _style.complete();
  }

  void _markDisposed() {
    _disposed = true;
    if (!_style.isCompleted) _style.complete();
  }

  /// Runs map operations one after another, after the style has loaded.
  Future<T?> _run<T>(Future<T> Function() operation) {
    final result = _queue.then((_) async {
      await _style.future;
      if (_disposed) return null;
      return operation();
    });
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Draws [route] (replacing the previous one) and, if [fitBounds], moves
  /// the camera to show it with [padding] around it.
  Future<void> showRoute(
    RouteResult route, {
    Color color = defaultRouteColor,
    double width = 5,
    bool fitBounds = true,
    EdgeInsets padding = const EdgeInsets.all(48),
  }) async {
    await _run(() async {
      await _removeRouteLine();
      final points = route.points;
      if (points.length >= 2) {
        _routeLine = await mapLibreController.addLine(
          LineOptions(
            geometry: points,
            lineColor: _hex(color),
            lineOpacity: color.a,
            lineWidth: width,
            lineJoin: 'round',
          ),
        );
      }
      if (fitBounds && points.isNotEmpty) {
        await _fit(computeBounds(points), padding);
      }
    });
  }

  /// Removes the route drawn by [showRoute].
  Future<void> clearRoute() async {
    await _run(_removeRouteLine);
  }

  Future<void> _removeRouteLine() async {
    final line = _routeLine;
    _routeLine = null;
    if (line != null) await mapLibreController.removeLine(line);
  }

  /// Adds a round marker (a MapLibre circle, so no icon or sprite is needed).
  Future<EzconMarker> addMarker(
    LatLng position, {
    Color color = defaultMarkerColor,
    double radius = 7,
    Color strokeColor = const Color(0xFFFFFFFF),
    double strokeWidth = 2,
  }) async {
    final marker = await _run(() async {
      final circle = await mapLibreController.addCircle(
        CircleOptions(
          geometry: position,
          circleColor: _hex(color),
          circleOpacity: color.a,
          circleRadius: radius,
          circleStrokeColor: _hex(strokeColor),
          circleStrokeOpacity: strokeColor.a,
          circleStrokeWidth: strokeWidth,
        ),
      );
      final marker = EzconMarker._(position, circle);
      _markers.add(marker);
      return marker;
    });
    if (marker == null) throw StateError('The map has been disposed');
    return marker;
  }

  /// Removes a marker added with [addMarker].
  Future<void> removeMarker(EzconMarker marker) async {
    await _run(() async {
      if (_markers.remove(marker)) {
        await mapLibreController.removeCircle(marker._circle);
      }
    });
  }

  /// Removes all markers added with [addMarker].
  Future<void> clearMarkers() async {
    await _run(() async {
      final circles = [for (final m in _markers) m._circle];
      _markers.clear();
      if (circles.isNotEmpty) await mapLibreController.removeCircles(circles);
    });
  }

  /// Moves the camera to show [bounds] with [padding] around it.
  Future<void> fitBounds(
    LatLngBounds bounds, {
    EdgeInsets padding = const EdgeInsets.all(48),
  }) async {
    await _run(() => _fit(bounds, padding));
  }

  /// Moves the camera to [target], optionally changing the [zoom].
  Future<void> moveTo(LatLng target, {double? zoom}) async {
    await _run(
      () => mapLibreController.animateCamera(
        zoom == null
            ? CameraUpdate.newLatLng(target)
            : CameraUpdate.newLatLngZoom(target, zoom),
      ),
    );
  }

  Future<void> _fit(LatLngBounds bounds, EdgeInsets padding) async {
    if (bounds.southwest == bounds.northeast) {
      await mapLibreController.animateCamera(
        CameraUpdate.newLatLngZoom(bounds.southwest, 16),
      );
      return;
    }
    await mapLibreController.animateCamera(
      CameraUpdate.newLatLngBounds(
        bounds,
        left: padding.left,
        top: padding.top,
        right: padding.right,
        bottom: padding.bottom,
      ),
    );
  }
}

String _hex(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
