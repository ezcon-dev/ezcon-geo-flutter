// Internal JSON helpers. Not exported.
//
// Every reader throws a FormatException naming the field when the server sends
// something that does not match api/openapi/v1.yaml; the client turns that
// into an EzconGeoException with code `internal`.

import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

typedef JsonMap = Map<String, dynamic>;

Never _bad(String key, String expected, Object? got) => throw FormatException(
  'Expected $expected at "$key", got ${got.runtimeType}',
);

String reqString(JsonMap json, String key) {
  final value = json[key];
  if (value is String) return value;
  _bad(key, 'string', value);
}

String? optString(JsonMap json, String key) {
  final value = json[key];
  if (value == null || value is String) return value as String?;
  _bad(key, 'string', value);
}

double reqDouble(JsonMap json, String key) {
  final value = json[key];
  if (value is num) return value.toDouble();
  _bad(key, 'number', value);
}

double? optDouble(JsonMap json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is num) return value.toDouble();
  _bad(key, 'number', value);
}

int reqInt(JsonMap json, String key) {
  final value = json[key];
  if (value is int) return value;
  if (value is double && value.isFinite && value == value.roundToDouble()) {
    return value.toInt();
  }
  _bad(key, 'integer', value);
}

JsonMap reqMap(JsonMap json, String key) {
  final value = json[key];
  if (value is Map) return value.cast<String, dynamic>();
  _bad(key, 'object', value);
}

JsonMap? optMap(JsonMap json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is Map) return value.cast<String, dynamic>();
  _bad(key, 'object', value);
}

List<T> reqList<T>(JsonMap json, String key, T Function(JsonMap item) parse) {
  final value = json[key];
  if (value is! List) _bad(key, 'array', value);
  return [
    for (final item in value)
      if (item is Map)
        parse(item.cast<String, dynamic>())
      else
        _bad('$key[]', 'object', item),
  ];
}

List<T> optList<T>(JsonMap json, String key, T Function(JsonMap item) parse) =>
    json[key] == null ? <T>[] : reqList(json, key, parse);

List<double> reqNumberList(JsonMap json, String key) {
  final value = json[key];
  if (value is! List) _bad(key, 'array', value);
  return [
    for (final item in value)
      if (item is num) item.toDouble() else _bad('$key[]', 'number', item),
  ];
}

LatLng latLngFromJson(JsonMap json) =>
    LatLng(reqDouble(json, 'lat'), reqDouble(json, 'lng'));

/// Rounds a coordinate to 7 decimals (about 1 cm).
///
/// maplibre_gl's [LatLng] normalizes longitudes with floating-point arithmetic
/// (`(lng + 180) % 360 - 180`), so `LatLng(10.29, 105.759).longitude` is
/// `105.75900000000001`. Rounding removes that noise so the SDK sends
/// `105.759`, as `test/conformance/requests.json` requires.
double roundCoordinate(double value) {
  final rounded = double.parse(value.toStringAsFixed(7));
  return rounded == 0 ? 0.0 : rounded; // no "-0.0"
}

/// Shortest decimal text for a coordinate: `10.5`, not `10.50` or `10.5000000`.
String formatCoordinate(double value) {
  var text = roundCoordinate(value).toStringAsFixed(7);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'0+$'), '');
    if (text.endsWith('.')) text = text.substring(0, text.length - 1);
  }
  return text;
}

Map<String, double> latLngToJson(LatLng point) => {
  'lat': roundCoordinate(point.latitude),
  'lng': roundCoordinate(point.longitude),
};
