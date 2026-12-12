import 'dart:async';
import 'dart:math' show Point;

import 'package:ezcon_geo/ezcon_geo.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart'
    show
        AttributionButtonPosition,
        Circle,
        CircleOptions,
        Line,
        LineOptions,
        MapLibreMap,
        MapLibrePlatform,
        OnPlatformViewCreatedCallback;

import 'support/helpers.dart';

const _base = 'https://api.example.test/v1';
const _key1 = 'ezg_pk_test_000SYW7RiJxkEgOGusQGwp49gwe7';
const _key2 = 'ezg_pk_live_7n42DGM5Tflk9n8mt7Fhc72YMp9m';

/// Replaces the native platform view: records creation params, renders an
/// empty box. Members the tests do not reach fall through to noSuchMethod.
class FakeMapLibrePlatform extends MapLibrePlatform {
  final creationParams = <Map<String, dynamic>>[];
  OnPlatformViewCreatedCallback? onPlatformViewCreated;

  @override
  Widget buildView(
    Map<String, dynamic> creationParams,
    OnPlatformViewCreatedCallback onPlatformViewCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers,
  ) {
    this.creationParams.add(creationParams);
    this.onPlatformViewCreated = onPlatformViewCreated;
    return const SizedBox.expand(key: ValueKey('fake-map-view'));
  }

  @override
  Future<void> initPlatform(int id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records what EzconMapController asks maplibre_gl to do.
class FakeMapController implements MapLibreMapController {
  final addedLines = <LineOptions>[];
  final removedLines = <Line>[];
  final addedCircles = <CircleOptions>[];
  final removedCircles = <Circle>[];
  final camera = <List<dynamic>>[];

  @override
  Future<Line> addLine(
    LineOptions options, [
    Map<String, dynamic>? data,
  ]) async {
    addedLines.add(options);
    return Line('line${addedLines.length}', options);
  }

  @override
  Future<void> removeLine(Line line) async => removedLines.add(line);

  @override
  Future<Circle> addCircle(
    CircleOptions options, [
    Map<String, dynamic>? data,
  ]) async {
    addedCircles.add(options);
    return Circle('circle${addedCircles.length}', options);
  }

  @override
  Future<void> removeCircle(Circle circle) async => removedCircles.add(circle);

  @override
  Future<void> removeCircles(Iterable<Circle> circles) async =>
      removedCircles.addAll(circles);

  @override
  Future<bool?> animateCamera(
    CameraUpdate cameraUpdate, {
    Duration? duration,
  }) async {
    camera.add(cameraUpdate.toJson() as List<dynamic>);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('EzconMap widget', () {
    late FakeMapLibrePlatform platform;

    setUp(() {
      platform = FakeMapLibrePlatform();
      final previous = MapLibrePlatform.createInstance;
      MapLibrePlatform.createInstance = () => platform;
      addTearDown(() => MapLibrePlatform.createInstance = previous);
      addTearDown(EzconGeo.reset);
    });

    String styleOf(WidgetTester tester, Key key) => tester
        .widget<MapLibreMap>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(MapLibreMap),
          ),
        )
        .styleString;

    testWidgets('builds with the attribution and the keyed style URL', (
      tester,
    ) async {
      final client = EzconGeoClient(
        apiKey: _key1,
        baseUrl: _base,
        platform: const EzconPlatformInfo.android('vn.x.driver'),
      );
      // No MaterialApp and no Directionality: the widget must not need them.
      await tester.pumpWidget(
        EzconMap(
          client: client,
          initialCamera: const CameraPosition(
            target: LatLng(10.2918, 105.759),
            zoom: 14,
          ),
        ),
      );

      expect(find.text(ezconAttributionText), findsOneWidget);
      // The credit of the other sources (Microsoft, Google, Overture Maps
      // Foundation) lives in MapLibre's (i) button, which reads it from the
      // style.
      expect(ezconAttributionText, 'EZCON Geo');
      expect(find.byKey(const ValueKey('fake-map-view')), findsOneWidget);

      final params = platform.creationParams.last;
      expect(
        params['styleString'],
        '$_base/styles/streets.json?key=$_key1&app=android%3Avn.x.driver',
      );
      expect(params['initialCameraPosition'], isNotNull);
    });

    testWidgets('the attribution can be moved but not removed', (tester) async {
      await EzconGeo.initialize(
        apiKey: _key1,
        baseUrl: _base,
        platform: const EzconPlatformInfo.ios('vn.x.rider'),
      );
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: EzconMap(attributionAlignment: Alignment.topRight),
        ),
      );
      final label = tester.getTopRight(find.text(ezconAttributionText));
      final map = tester.getTopRight(find.byType(EzconMap));
      expect(label.dy, lessThan(map.dy + 20));
      expect(label.dx, greaterThan(map.dx - 20));
      expect(
        platform.creationParams.last['styleString'],
        endsWith('&app=ios%3Avn.x.rider'),
      );
    });

    testWidgets('passes margins, compass corner and load color to MapLibre', (
      tester,
    ) async {
      await EzconGeo.initialize(
        apiKey: _key1,
        baseUrl: _base,
        platform: const EzconPlatformInfo.android('vn.x.driver'),
      );
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: EzconMap(
            attributionButtonMargins: Point(12, 84),
            compassViewPosition: CompassViewPosition.topLeft,
            compassViewMargins: Point(8, 96),
            foregroundLoadColor: Color(0xFFEAECEC),
          ),
        ),
      );
      final options =
          platform.creationParams.last['options'] as Map<String, dynamic>;
      expect(options['attributionButtonMargins'], [12, 84]);
      expect(options['compassViewPosition'], CompassViewPosition.topLeft.index);
      expect(options['compassViewMargins'], [8, 96]);
      expect(options['foregroundLoadColor'], 0xFFEAECEC);
      // The (i) button stays: MapLibre's attribution is never turned off.
      expect(
        options['attributionButtonPosition'],
        AttributionButtonPosition.bottomRight.index,
      );
    });

    testWidgets('forwards camera and idle callbacks to MapLibre', (
      tester,
    ) async {
      await EzconGeo.initialize(
        apiKey: _key1,
        baseUrl: _base,
        platform: const EzconPlatformInfo.android('vn.x.driver'),
      );
      void started(CameraMoveReason _) {}
      void moved(CameraPosition _) {}
      void idle() {}
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: EzconMap(
            trackCameraPosition: true,
            onCameraMoveStarted: started,
            onCameraMove: moved,
            onMapIdle: idle,
          ),
        ),
      );
      final map = tester.widget<MapLibreMap>(find.byType(MapLibreMap));
      expect(map.onCameraMoveStarted, same(started));
      expect(map.onCameraMove, same(moved));
      expect(map.onMapIdle, same(idle));
      expect(map.trackCameraPosition, isTrue);
    });

    testWidgets('open maps keep their key, new maps use the new one', (
      tester,
    ) async {
      await EzconGeo.initialize(
        apiKey: _key1,
        baseUrl: _base,
        platform: const EzconPlatformInfo.android('vn.x.driver'),
      );
      const a = ValueKey('a');
      const b = ValueKey('b');
      Widget maps({required bool withB}) => Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            const Expanded(child: EzconMap(key: a)),
            if (withB) const Expanded(child: EzconMap(key: b)),
          ],
        ),
      );

      await tester.pumpWidget(maps(withB: false));
      expect(styleOf(tester, a), contains('key=$_key1'));

      EzconGeo.setApiKey(_key2);
      await tester.pumpWidget(maps(withB: true));
      expect(styleOf(tester, a), contains('key=$_key1'));
      expect(styleOf(tester, b), contains('key=$_key2'));
    });

    testWidgets('requires EzconGeo.initialize or a client', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: EzconMap(),
        ),
      );
      expect(tester.takeException(), isA<StateError>());
    });

    testWidgets('onMapCreated gives a controller; disposal is safe', (
      tester,
    ) async {
      EzconMapController? controller;
      await tester.pumpWidget(
        EzconMap(
          client: EzconGeoClient(apiKey: _key1, baseUrl: _base),
          onMapCreated: (c) => controller = c,
        ),
      );
      platform.onPlatformViewCreated!(0);
      await tester.pump();
      expect(controller, isNotNull);
      expect(controller!.mapLibreController, isA<MapLibreMapController>());
      expect(controller!.isDisposed, isFalse);

      await tester.pumpWidget(const SizedBox());
      expect(controller!.isDisposed, isTrue);
      // The style never loaded, yet drawing after disposal neither hangs nor
      // throws.
      await controller!.showRoute(RouteResult.fromJson(sampleRoute));
      await controller!.clearRoute();
    });
  });

  group('EzconMapController', () {
    late FakeMapController maplibre;
    late EzconMapController controller;
    late RouteResult route;

    setUp(() {
      maplibre = FakeMapController();
      controller = EzconMapController.forTesting(maplibre);
      route = RouteResult.fromJson(sampleRoute);
    });

    test('showRoute draws the decoded polyline and fits the camera', () async {
      await controller.showRoute(route);
      final line = maplibre.addedLines.single;
      expect(line.geometry, route.points);
      expect(line.geometry, hasLength(3));
      expect(line.lineColor, '#1a73e8');
      expect(line.lineWidth, 5);
      expect(line.lineOpacity, 1);

      final update = maplibre.camera.single;
      expect(update[0], 'newLatLngBounds');
      final bounds = update[1] as List;
      expect((bounds[0] as List)[0], closeTo(10.29, 1e-9)); // south
      expect((bounds[0] as List)[1], closeTo(105.759, 1e-9)); // west
      expect((bounds[1] as List)[0], closeTo(10.2921, 1e-9)); // north
      expect((bounds[1] as List)[1], closeTo(105.761, 1e-9)); // east
      expect(update.sublist(2), [48, 48, 48, 48]);
    });

    test('options: color, width, no camera move', () async {
      await controller.showRoute(
        route,
        color: const Color(0x80FF0000),
        width: 8,
        fitBounds: false,
      );
      final line = maplibre.addedLines.single;
      expect(line.lineColor, '#ff0000');
      expect(line.lineOpacity, closeTo(0.5, 0.01));
      expect(line.lineWidth, 8);
      expect(maplibre.camera, isEmpty);
    });

    test(
      'a new route replaces the previous one; clearRoute removes it',
      () async {
        await controller.showRoute(route);
        await controller.showRoute(route);
        expect(maplibre.addedLines, hasLength(2));
        expect(maplibre.removedLines.single.id, 'line1');
        await controller.clearRoute();
        expect(maplibre.removedLines.map((l) => l.id), ['line1', 'line2']);
        await controller.clearRoute();
        expect(maplibre.removedLines, hasLength(2));
      },
    );

    test('drawing waits for the style', () async {
      final style = Completer<void>();
      final waiting = EzconMapController.forTesting(
        maplibre,
        styleLoaded: style.future,
      );
      var done = false;
      unawaited(waiting.showRoute(route).then((_) => done = true));
      await Future<void>.delayed(Duration.zero);
      expect(maplibre.addedLines, isEmpty);
      expect(done, isFalse);
      style.complete();
      await waiting.styleLoaded;
      await Future<void>.delayed(Duration.zero);
      expect(maplibre.addedLines, hasLength(1));
      expect(done, isTrue);
    });

    test('markers are circles', () async {
      final m1 = await controller.addMarker(const LatLng(10.29, 105.75));
      await controller.addMarker(
        const LatLng(10.3, 105.76),
        color: const Color(0xFF00AA00),
        radius: 9,
      );
      expect(maplibre.addedCircles, hasLength(2));
      expect(maplibre.addedCircles[0].circleColor, '#e53935');
      expect(maplibre.addedCircles[0].circleStrokeColor, '#ffffff');
      expect(maplibre.addedCircles[1].circleColor, '#00aa00');
      expect(maplibre.addedCircles[1].circleRadius, 9);
      expect(m1.position, const LatLng(10.29, 105.75));
      expect(controller.markers, hasLength(2));

      await controller.removeMarker(m1);
      expect(maplibre.removedCircles, hasLength(1));
      await controller.clearMarkers();
      expect(maplibre.removedCircles, hasLength(2));
      expect(controller.markers, isEmpty);
    });

    test('fitBounds on a single point zooms to it', () async {
      final point = const LatLng(10.29, 105.75);
      await controller.fitBounds(computeBounds([point]));
      expect(maplibre.camera.single[0], 'newLatLngZoom');
      expect(maplibre.camera.single[2], 16);
    });
  });
}
