import 'dart:convert';
import 'dart:io';

import 'package:ezcon_geo/ezcon_geo.dart';
import 'package:http/http.dart' as http;

/// Loads `test/conformance/<name>`: a copy of the `conformance/` folder of
/// https://github.com/ezcon-dev/ezcon-geo-js (shared by all EZCON Geo SDKs).
/// `flutter test` runs with the package root as working directory.
Map<String, dynamic> loadConformance(String name) {
  final file = File('test/conformance/$name');
  if (!file.existsSync()) {
    throw StateError('Conformance file not found: ${file.absolute.path}');
  }
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

/// A JSON response encoded as UTF-8 (http.Response(String) would use latin1).
http.Response jsonResponse(
  Object? body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response.bytes(
  utf8.encode(body is String ? body : jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

LatLng latLngOf(Object? json) {
  final map = json! as Map<String, dynamic>;
  return LatLng((map['lat'] as num).toDouble(), (map['lng'] as num).toDouble());
}

// Sample responses matching api/openapi/v1.yaml.

const samplePlace = {
  'place_id': 'osm:n:123',
  'name': 'Chợ Sa Đéc',
  'address': 'Đường Hùng Vương, Phường Sa Đéc, Đồng Tháp',
  'type': 'poi',
  'category': 'marketplace',
  'location': {'lat': 10.2918, 'lng': 105.759},
  'house_number': '1',
  'street': 'Đường Hùng Vương',
  'admin': {
    'commune': {'name': 'Phường Sa Đéc', 'code': '29890'},
    'province': {'name': 'Đồng Tháp', 'code': '82'},
  },
};

const sampleAutocomplete = {
  'results': [
    {
      'place_id': 'osm:n:123',
      'name': 'Chợ Sa Đéc',
      'address': 'Đường Hùng Vương, Phường Sa Đéc, Đồng Tháp',
      'type': 'poi',
      'category': 'marketplace',
      'distance_m': 120.5,
    },
    {
      'place_id': 'osm:w:456',
      'name': 'Đường Hùng Vương',
      'address': 'Phường Sa Đéc, Đồng Tháp',
      'type': 'street',
    },
  ],
};

final sampleReverse = {
  'results': [
    {...samplePlace, 'type': 'address', 'distance_m': 8.2},
  ],
  'admin': {
    'commune': {'name': 'Phường Sa Đéc'},
    'province': {'name': 'Đồng Tháp', 'code': '82'},
  },
};

/// Encodes (10.2918,105.759) → (10.2921,105.76025) → (10.29,105.761)
/// (from test/conformance/polyline.json).
const sampleRoute = {
  'route': {
    'distance_m': 1234.5,
    'duration_s': 185.2,
    'polyline': 'oddsRop_vhEwQcmAfbC{m@',
    'polyline_precision': 6,
    'bbox': [105.759, 10.29, 105.761, 10.2921],
    'legs': [
      {
        'distance_m': 1234.5,
        'duration_s': 185.2,
        'steps': [
          {
            'maneuver': 'depart',
            'instruction': 'Đi về hướng đông trên Đường Hùng Vương',
            'name': 'Đường Hùng Vương',
            'distance_m': 600,
            'duration_s': 90,
            'polyline_index': 0,
          },
          {
            'maneuver': 'continue',
            'instruction': 'Đi tiếp',
            'distance_m': 634.5,
            'duration_s': 95.2,
            'polyline_index': 1,
          },
          {
            'maneuver': 'arrive',
            'instruction': 'Đến nơi',
            'distance_m': 0,
            'duration_s': 0,
            'polyline_index': 2,
          },
        ],
      },
    ],
  },
  'snapped': [
    {'lat': 10.2918, 'lng': 105.759},
    {'lat': 10.29, 'lng': 105.761},
  ],
};

const sampleMatrix = {
  'rows': [
    {
      'elements': [
        {'status': 'ok', 'duration_s': 300, 'distance_m': 2100},
        {'status': 'no_route'},
      ],
    },
  ],
};

/// The sample response for an API path.
Object sampleResponseFor(String path) {
  if (path.endsWith('/autocomplete')) return sampleAutocomplete;
  if (path.contains('/places/')) return samplePlace;
  if (path.endsWith('/reverse')) return sampleReverse;
  if (path.endsWith('/route')) return sampleRoute;
  if (path.endsWith('/matrix')) return sampleMatrix;
  throw StateError('No sample for $path');
}
