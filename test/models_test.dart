import 'dart:convert';

import 'package:ezcon_geo/ezcon_geo.dart';
import 'package:ezcon_geo/src/json.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'support/helpers.dart';

/// Parses a JSON literal the way it arrives from the network.
Map<String, dynamic> wire(Object json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

void main() {
  group('models (api/openapi/v1.yaml)', () {
    test('AutocompleteResponse', () async {
      final client = EzconGeoClient(
        apiKey: 'KEY',
        baseUrl: 'https://api.example.test/v1',
        httpClient: MockClient((_) async => jsonResponse(sampleAutocomplete)),
      );
      final hits = await client.search.autocomplete('chợ');
      expect(hits, hasLength(2));
      expect(hits[0].placeId, 'osm:n:123');
      expect(hits[0].name, 'Chợ Sa Đéc');
      expect(hits[0].type, PlaceType.poi);
      expect(hits[0].category, 'marketplace');
      expect(hits[0].distanceM, 120.5);
      expect(hits[1].type, PlaceType.street);
      expect(hits[1].category, isNull);
      expect(hits[1].distanceM, isNull);
      expect(() => hits.add(hits.first), throwsUnsupportedError);
    });

    test('Place', () {
      final place = Place.fromJson(wire(samplePlace));
      expect(place.placeId, 'osm:n:123');
      expect(place.address, startsWith('Đường Hùng Vương'));
      expect(place.location.latitude, closeTo(10.2918, 1e-9));
      expect(place.location.longitude, closeTo(105.759, 1e-9));
      expect(place.houseNumber, '1');
      expect(place.street, 'Đường Hùng Vương');
      expect(place.admin!.commune!.name, 'Phường Sa Đéc');
      expect(place.admin!.commune!.code, '29890');
      expect(place.admin!.province!.name, 'Đồng Tháp');
    });

    test('Place with only required fields; unknown type', () {
      final place = Place.fromJson(
        wire({
          'place_id': 'p',
          'name': 'n',
          'address': 'a',
          'type': 'island',
          'location': {'lat': 10, 'lng': 106},
        }),
      );
      expect(place.type, PlaceType.unknown);
      expect(place.location, const LatLng(10, 106));
      expect(place.admin, isNull);
      expect(place.category, isNull);
    });

    test('ReverseResponse', () {
      final result = ReverseResult.fromJson(wire(sampleReverse));
      expect(result.results.single.type, PlaceType.address);
      expect(result.results.single.distanceM, 8.2);
      expect(result.results.single, isA<Place>());
      expect(result.admin!.commune!.code, isNull);
      expect(result.admin!.province!.code, '82');
    });

    test('ReverseItem requires distance_m', () {
      expect(
        () => ReverseItem.fromJson(wire(samplePlace)),
        throwsFormatException,
      );
    });

    test('RouteResponse', () {
      final route = RouteResult.fromJson(wire(sampleRoute));
      expect(route.distanceM, 1234.5);
      expect(route.durationS, 185.2);
      expect(route.polylinePrecision, 6);
      expect(route.points, hasLength(3));
      expect(route.points[1].latitude, closeTo(10.2921, 1e-9));
      expect(route.points[1].longitude, closeTo(105.76025, 1e-9));
      expect(route.bbox, [105.759, 10.29, 105.761, 10.2921]);
      expect(route.bounds.southwest.latitude, closeTo(10.29, 1e-9));
      expect(route.bounds.southwest.longitude, closeTo(105.759, 1e-9));
      expect(route.bounds.northeast.latitude, closeTo(10.2921, 1e-9));
      expect(route.bounds.northeast.longitude, closeTo(105.761, 1e-9));
      expect(route.legs.single.steps, hasLength(3));
      expect(route.steps.map((s) => s.maneuver), [
        Maneuver.depart,
        Maneuver.continueStraight,
        Maneuver.arrive,
      ]);
      final first = route.steps.first;
      expect(first.instruction, 'Đi về hướng đông trên Đường Hùng Vương');
      expect(first.name, 'Đường Hùng Vương');
      expect(first.distanceM, 600);
      expect(first.polylineIndex, 0);
      expect(route.steps.elementAt(1).name, isNull);
      expect(route.snapped, hasLength(2));
      expect(route.snapped.last.longitude, closeTo(105.761, 1e-9));
    });

    test('RouteResponse without snapped and with an unknown maneuver', () {
      final json = wire(sampleRoute);
      json.remove('snapped');
      (((json['route'] as Map)['legs'] as List).first as Map)['steps'] = [
        {
          'maneuver': 'merge',
          'instruction': 'Nhập làn',
          'distance_m': 1,
          'duration_s': 1.0,
          'polyline_index': 1.0,
        },
      ];
      final route = RouteResult.fromJson(json);
      expect(route.snapped, isEmpty);
      expect(route.steps.single.maneuver, Maneuver.unknown);
      expect(route.steps.single.polylineIndex, 1);
    });

    test('RouteResponse with a bad bbox is rejected', () {
      final json = wire(sampleRoute);
      (json['route'] as Map)['bbox'] = [1, 2, 3];
      expect(() => RouteResult.fromJson(json), throwsFormatException);
    });

    test('MatrixResponse', () {
      final matrix = MatrixResult.fromJson(wire(sampleMatrix));
      expect(matrix.rows, hasLength(1));
      expect(matrix.element(0, 0).status, MatrixStatus.ok);
      expect(matrix.element(0, 0).durationS, 300);
      expect(matrix.element(0, 0).distanceM, 2100);
      expect(matrix.element(0, 1).status, MatrixStatus.noRoute);
      expect(matrix.element(0, 1).durationS, isNull);
      expect(
        MatrixElement.fromJson(wire({'status': 'unsnappable'})).status,
        MatrixStatus.unsnappable,
      );
      expect(
        MatrixElement.fromJson(wire({'status': 'later'})).status,
        MatrixStatus.unknown,
      );
    });

    test('wrong types name the field', () {
      expect(
        () => Place.fromJson(wire({...samplePlace, 'name': 3})),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('"name"'),
          ),
        ),
      );
    });

    test('TravelMode values', () {
      expect(TravelMode.motorcycle.value, 'motorcycle');
      expect(TravelMode.car.value, 'car');
    });
  });

  group('coordinates sent to the API', () {
    test('LatLng float noise is removed', () {
      // maplibre_gl's LatLng normalizes longitudes with float arithmetic.
      const p = LatLng(10.2918, 105.759);
      expect(p.longitude, isNot(105.759));
      expect(formatCoordinate(p.longitude), '105.759');
      expect(latLngToJson(const LatLng(10.3, 105.76)), {
        'lat': 10.3,
        'lng': 105.76,
      });
    });

    test('shortest form', () {
      expect(formatCoordinate(10.5), '10.5');
      expect(formatCoordinate(106.0), '106');
      expect(formatCoordinate(-0.0), '0');
      expect(formatCoordinate(-1e-6), '-0.000001');
      expect(formatCoordinate(10.123456789), '10.1234568');
    });
  });

  group('decodePolyline', () {
    test('malformed input throws FormatException', () {
      expect(() => decodePolyline('oddsR'), throwsFormatException);
      expect(() => decodePolyline('o d'), throwsFormatException);
    });

    test('default precision is 6', () {
      expect(
        decodePolyline('oddsRop_vhE').single.latitude,
        closeTo(10.2918, 1e-9),
      );
    });
  });

  group('computeBounds', () {
    test('of points', () {
      final b = computeBounds(const [
        LatLng(10.3, 105.7),
        LatLng(10.1, 105.9),
        LatLng(10.2, 105.8),
      ]);
      expect(b.southwest, const LatLng(10.1, 105.7));
      expect(b.northeast, const LatLng(10.3, 105.9));
    });

    test('empty throws', () {
      expect(() => computeBounds(const []), throwsArgumentError);
    });
  });

  group('format edge cases', () {
    test('negative values are 0, non-finite throw', () {
      expect(formatDistance(-5), '0 m');
      expect(formatDuration(-5), 'dưới 1 phút');
      expect(() => formatDistance(double.nan), throwsArgumentError);
      expect(() => formatDuration(double.infinity), throwsArgumentError);
    });

    test('doubles', () {
      expect(formatDistance(9949.0), '9,9 km');
      expect(formatDistance(1050.0), '1,1 km');
      expect(formatDuration(185.2), '3 phút');
    });
  });
}
