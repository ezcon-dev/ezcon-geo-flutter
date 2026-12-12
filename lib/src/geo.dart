import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;

/// Decodes a Google encoded polyline.
///
/// [precision] is the number of decimals the coordinates were encoded with.
/// Routes from the EZCON Geo API use 6 (`RouteResult.polylinePrecision`);
/// Google's own polylines use 5.
///
/// Throws a [FormatException] if [encoded] is malformed (truncated or with
/// characters outside the polyline alphabet).
List<LatLng> decodePolyline(String encoded, [int precision = 6]) {
  if (precision < 0 || precision > 10) {
    throw ArgumentError.value(precision, 'precision', 'must be 0..10');
  }
  final factor = math.pow(10, precision).toDouble();
  final points = <LatLng>[];
  var index = 0;
  var lat = 0;
  var lng = 0;

  int nextValue() {
    var result = 0;
    var shift = 0;
    int byte;
    do {
      if (index >= encoded.length) {
        throw FormatException('Truncated polyline', encoded, index);
      }
      byte = encoded.codeUnitAt(index++) - 63;
      if (byte < 0 || byte > 63) {
        throw FormatException('Invalid polyline character', encoded, index - 1);
      }
      if (shift > 30) {
        throw FormatException('Polyline value too large', encoded, index - 1);
      }
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    return (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
  }

  while (index < encoded.length) {
    lat += nextValue();
    lng += nextValue();
    points.add(LatLng(lat / factor, lng / factor));
  }
  return points;
}

/// Smallest [LatLngBounds] containing all [points].
///
/// Throws an [ArgumentError] if [points] is empty. Does not handle routes
/// crossing the antimeridian (not relevant for Vietnam).
LatLngBounds computeBounds(Iterable<LatLng> points) {
  final iterator = points.iterator;
  if (!iterator.moveNext()) {
    throw ArgumentError.value(points, 'points', 'must not be empty');
  }
  var minLat = iterator.current.latitude;
  var maxLat = minLat;
  var minLng = iterator.current.longitude;
  var maxLng = minLng;
  while (iterator.moveNext()) {
    final p = iterator.current;
    minLat = math.min(minLat, p.latitude);
    maxLat = math.max(maxLat, p.latitude);
    minLng = math.min(minLng, p.longitude);
    maxLng = math.max(maxLng, p.longitude);
  }
  return LatLngBounds(
    southwest: LatLng(minLat, minLng),
    northeast: LatLng(maxLat, maxLng),
  );
}
