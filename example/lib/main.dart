import 'dart:async';

import 'package:ezcon_geo/ezcon_geo.dart';
import 'package:flutter/material.dart';

import 'app_config.dart';
import 'mock_backend.dart';

/// Where the app fetches its configuration. Replace with your backend.
final configApi = AppConfigApi(
  configUrl: Uri.parse('https://api.your-company.example/app-config'),
  httpClient: mockBackendClient(), // remove in a real app
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ExampleApp());
}

/// 1. Ask our own server for the configuration (which carries the key).
/// 2. Initialize EZCON Geo with that key.
/// 3. If EZCON Geo later rejects the key (revoked, rotated), ask the server
///    again and switch to the new key: maps opened afterwards use it.
Future<void> bootstrap() async {
  final config = await configApi.fetch();
  await EzconGeo.initialize(
    apiKey: config.mapsKey,
    onKeyRejected: (error) async {
      debugPrint('EZCON Geo key rejected (${error.code}), refreshing config');
      try {
        final fresh = await configApi.fetch();
        if (fresh.mapsKey != EzconGeo.client.apiKey) {
          EzconGeo.setApiKey(fresh.mapsKey);
        }
      } on Object catch (e) {
        debugPrint('Could not refresh the key: $e');
      }
    },
  );
}

class ExampleApp extends StatefulWidget {
  const ExampleApp({super.key});

  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  late Future<void> _ready = bootstrap();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EZCON Geo',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1A73E8)),
      home: FutureBuilder<void>(
        future: _ready,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return _StartupError(
              error: snapshot.error!,
              onRetry: () => setState(() => _ready = bootstrap()),
            );
          }
          return const RoutePlannerPage();
        },
      ),
    );
  }
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final missingKey =
        error is EzconGeoException &&
        (error as EzconGeoException).code == EzconErrorCode.missingKey;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                missingKey
                    ? 'Máy chủ giả chưa có khoá.\nChạy: flutter run '
                          '--dart-define=EZG_DEMO_KEY=ezg_pk_test_…'
                    : 'Không khởi động được: $error',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Thử lại')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Autocomplete → place → route drawn on the map.
class RoutePlannerPage extends StatefulWidget {
  const RoutePlannerPage({super.key});

  @override
  State<RoutePlannerPage> createState() => _RoutePlannerPageState();
}

class _RoutePlannerPageState extends State<RoutePlannerPage> {
  /// Fixed start point for the demo: central Sa Đéc, Đồng Tháp.
  static const origin = LatLng(10.2918, 105.7590);

  final _searchController = TextEditingController();
  EzconMapController? _map;
  Timer? _debounce;
  int _searchSeq = 0;
  List<AutocompleteItem> _suggestions = const [];
  Place? _destination;
  RouteResult? _route;
  TravelMode _mode = TravelMode.motorcycle;
  bool _busy = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onMapCreated(EzconMapController controller) {
    _map = controller;
    controller.addMarker(origin, color: const Color(0xFF1A73E8));
  }

  void _onTextChanged(String text) {
    _debounce?.cancel();
    if (text.trim().length < 2) {
      setState(() => _suggestions = const []);
      return;
    }
    // Wait until the user pauses typing; the SDK reuses one session for all
    // these calls and closes it when place() is called.
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final seq = ++_searchSeq;
      try {
        final hits = await EzconGeo.search.autocomplete(
          text.trim(),
          focus: origin,
          limit: 6,
        );
        if (mounted && seq == _searchSeq) setState(() => _suggestions = hits);
      } on EzconGeoException catch (e) {
        if (mounted && seq == _searchSeq) _showError(e);
      }
    });
  }

  Future<void> _select(AutocompleteItem item) async {
    FocusScope.of(context).unfocus();
    _searchSeq++; // ignore late suggestions
    setState(() {
      _suggestions = const [];
      _searchController.text = item.name;
      _busy = true;
    });
    try {
      final place = await EzconGeo.search.place(item.placeId);
      _destination = place;
      await _computeRoute();
    } on EzconGeoException catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _computeRoute() async {
    final destination = _destination;
    if (destination == null) return;
    final route = await EzconGeo.routing.route([
      origin,
      destination.location,
    ], mode: _mode);
    if (!mounted) return;
    setState(() => _route = route);
    final map = _map;
    if (map == null) return;
    await map.clearMarkers();
    await map.addMarker(origin, color: const Color(0xFF1A73E8));
    await map.addMarker(destination.location);
    await map.showRoute(
      route,
      padding: const EdgeInsets.fromLTRB(48, 160, 48, 220),
    );
  }

  Future<void> _changeMode(TravelMode mode) async {
    setState(() {
      _mode = mode;
      _busy = true;
    });
    try {
      await _computeRoute();
    } on EzconGeoException catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(EzconGeoException e) {
    final text = switch (e.code) {
      EzconErrorCode.network => 'Không kết nối được máy chủ. Kiểm tra mạng.',
      EzconErrorCode.rateLimited => 'Đang gửi quá nhanh, thử lại sau giây lát.',
      EzconErrorCode.routeUnsnappablePoint => 'Điểm đến quá xa đường đi được.',
      EzconErrorCode.routeOutOfBounds => 'Điểm đến nằm ngoài vùng có dữ liệu.',
      EzconErrorCode.notFound => 'Không tìm thấy địa điểm.',
      _ => 'Lỗi ${e.code}: ${e.message}',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    return Scaffold(
      body: Stack(
        children: [
          EzconMap(
            style: EzconStyle.streets,
            initialCamera: const CameraPosition(target: origin, zoom: 14),
            onMapCreated: _onMapCreated,
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Card(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _searchController,
                      onChanged: _onTextChanged,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Tìm địa điểm, vd "chợ sa đéc"',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _busy
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                      ),
                    ),
                    if (_suggestions.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 320),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final item in _suggestions)
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.place_outlined),
                                title: Text(item.name),
                                subtitle: Text(
                                  item.address,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: item.distanceM == null
                                    ? null
                                    : Text(formatDistance(item.distanceM!)),
                                onTap: () => _select(item),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (route != null && _destination != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 36, // leaves room for the map attribution
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _destination!.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${formatDistance(route.distanceM)} · '
                        '${formatDuration(route.durationS)}',
                      ),
                      if (route.steps.isNotEmpty)
                        Text(
                          route.steps.first.instruction,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      const SizedBox(height: 8),
                      SegmentedButton<TravelMode>(
                        segments: const [
                          ButtonSegment(
                            value: TravelMode.motorcycle,
                            label: Text('Xe máy'),
                            icon: Icon(Icons.two_wheeler),
                          ),
                          ButtonSegment(
                            value: TravelMode.car,
                            label: Text('Ô tô'),
                            icon: Icon(Icons.directions_car),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: _busy
                            ? null
                            : (selection) => _changeMode(selection.first),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
