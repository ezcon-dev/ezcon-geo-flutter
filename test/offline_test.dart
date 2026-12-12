import 'package:ezcon_geo/ezcon_geo.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart'
    show
        DownloadRegionStatus,
        Error,
        InProgress,
        OfflineRegion,
        OfflineRegionDefinition,
        Success;
import 'package:maplibre_gl_platform_interface/maplibre_gl_platform_interface.dart'
    show MapLibreGlobalPlatform;

const _base = 'https://api.example.test/v1';
const _key = 'ezg_pk_test_000SYW7RiJxkEgOGusQGwp49gwe7';

/// Records offline calls instead of reaching MapLibre's native store.
class FakeGlobal extends MapLibreGlobalPlatform {
  final downloads = <OfflineRegionDefinition>[];
  final metadatas = <Map<String, dynamic>>[];
  final deleted = <int>[];
  void Function(DownloadRegionStatus event)? onEvent;

  @override
  Future<OfflineRegion> downloadOfflineRegion(
    OfflineRegionDefinition definition, {
    Map<String, dynamic> metadata = const {},
    void Function(DownloadRegionStatus event)? onEvent,
  }) async {
    downloads.add(definition);
    metadatas.add(metadata);
    this.onEvent = onEvent;
    return OfflineRegion(id: 7, definition: definition, metadata: metadata);
  }

  @override
  Future<List<OfflineRegion>> getListOfRegions() async => [];

  @override
  Future<void> deleteOfflineRegion(int id) async => deleted.add(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _bounds = LatLngBounds(
  southwest: const LatLng(10.42, 105.60),
  northeast: const LatLng(10.49, 105.67),
);

void main() {
  late FakeGlobal global;

  setUp(() async {
    global = FakeGlobal();
    MapLibreGlobalPlatform.instance = global;
    await EzconGeo.initialize(
      apiKey: _key,
      baseUrl: _base,
      platform: const EzconPlatformInfo.android('vn.x.customer'),
    );
  });

  test('downloads with the keyed style URL and caps the zoom at 15', () async {
    final region = await EzconOffline.download(
      bounds: _bounds,
      maxZoom: 16,
      metadata: const {'name': 'cao-lanh'},
    );
    expect(region.id, 7);
    final d = global.downloads.single;
    expect(
      d.mapStyleUrl,
      '$_base/styles/streets.json?key=$_key&app=android%3Avn.x.customer',
    );
    expect(d.minZoom, 12);
    expect(d.maxZoom, EzconOffline.maxTileZoom);
    expect(d.bounds, _bounds);
    expect(global.metadatas.single, {'name': 'cao-lanh'});
    expect(global.onEvent, isNull, reason: 'no callbacks, no listener');
  });

  test('uses the key in force when the download starts', () async {
    EzconGeo.setApiKey('ezg_pk_live_7n42DGM5Tflk9n8mt7Fhc72YMp9m');
    await EzconOffline.download(bounds: _bounds);
    expect(
      global.downloads.single.mapStyleUrl,
      contains('key=ezg_pk_live_7n42DGM5Tflk9n8mt7Fhc72YMp9m'),
    );
  });

  test('maps download events to the three callbacks', () async {
    final progress = <double>[];
    var done = 0;
    final errors = <PlatformException>[];
    await EzconOffline.download(
      bounds: _bounds,
      onProgress: progress.add,
      onDone: () => done++,
      onError: errors.add,
    );
    global.onEvent!(InProgress(0));
    global.onEvent!(InProgress(42.5));
    global.onEvent!(Success());
    global.onEvent!(
      Error(PlatformException(code: 'TILE_COUNT_LIMIT_EXCEEDED')),
    );
    expect(progress, [0, 42.5]);
    expect(done, 1);
    expect(errors.single.code, 'TILE_COUNT_LIMIT_EXCEEDED');
  });

  test('rejects a zoom range that is inverted after the cap', () {
    expect(
      () => EzconOffline.download(bounds: _bounds, minZoom: 16),
      throwsArgumentError,
    );
    expect(
      () => EzconOffline.download(bounds: _bounds, minZoom: -1),
      throwsArgumentError,
    );
    expect(global.downloads, isEmpty);
  });

  test('list and delete go to MapLibre', () async {
    expect(await EzconOffline.list(), isEmpty);
    await EzconOffline.delete(3);
    expect(global.deleted, [3]);
  });
}
