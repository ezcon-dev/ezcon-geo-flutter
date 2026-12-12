// Data types of the public API v1, hand-written to match
// api/openapi/v1.yaml (components/schemas). Field names are camelCase
// versions of the JSON names; units are in the name (`distanceM`, `durationS`).

import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;

import 'geo.dart';
import 'json.dart';

/// Kind of a search or reverse result (`PlaceType`).
enum PlaceType {
  /// Point of interest: shop, school, market…
  poi,

  /// A street.
  street,

  /// A house address.
  address,

  /// A village, hamlet or neighbourhood.
  locality,

  /// A commune, ward or special zone (xã, phường, đặc khu).
  commune,

  /// A province or centrally-run city.
  province,

  /// A value this SDK version does not know yet.
  unknown;

  /// Parses the API value; unknown values become [unknown].
  static PlaceType fromValue(String value) => PlaceType.values.firstWhere(
    (t) => t.name == value && t != unknown,
    orElse: () => unknown,
  );
}

/// Travel mode for routing and matrix (`TravelMode`).
enum TravelMode {
  /// Motorbike (xe máy).
  motorcycle,

  /// Car (ô tô).
  car;

  /// The value sent to the API.
  String get value => name;
}

/// Turn instruction kind of a [RouteStep] (`Maneuver`).
enum Maneuver {
  /// Start of the route.
  depart('depart'),

  /// Keep going (API value `continue`, a reserved word in Dart).
  continueStraight('continue'),

  /// Slight left.
  slightLeft('slight_left'),

  /// Left.
  left('left'),

  /// Sharp left.
  sharpLeft('sharp_left'),

  /// Slight right.
  slightRight('slight_right'),

  /// Right.
  right('right'),

  /// Sharp right.
  sharpRight('sharp_right'),

  /// U-turn.
  uturn('uturn'),

  /// Roundabout.
  roundabout('roundabout'),

  /// Ferry crossing.
  ferry('ferry'),

  /// Intermediate stop.
  waypoint('waypoint'),

  /// Arrival.
  arrive('arrive'),

  /// A value this SDK version does not know yet.
  unknown('unknown');

  const Maneuver(this.value);

  /// The API value.
  final String value;

  /// Parses the API value; unknown values become [unknown].
  static Maneuver fromValue(String value) => Maneuver.values.firstWhere(
    (m) => m.value == value && m != unknown,
    orElse: () => unknown,
  );
}

/// An administrative unit (`AdminUnit`).
@immutable
class AdminUnit {
  /// Creates an administrative unit.
  const AdminUnit({required this.name, this.code});

  /// Parses `AdminUnit` JSON.
  factory AdminUnit.fromJson(JsonMap json) =>
      AdminUnit(name: reqString(json, 'name'), code: optString(json, 'code'));

  /// Name, e.g. `Phường Sa Đéc`.
  final String name;

  /// Code per Decision 19/2025/QĐ-TTg, when known.
  final String? code;

  @override
  String toString() => code == null ? name : '$name ($code)';
}

/// Commune and province of a place (`AdminHierarchy`).
@immutable
class AdminHierarchy {
  /// Creates an administrative hierarchy.
  const AdminHierarchy({this.commune, this.province});

  /// Parses `AdminHierarchy` JSON.
  factory AdminHierarchy.fromJson(JsonMap json) {
    final commune = optMap(json, 'commune');
    final province = optMap(json, 'province');
    return AdminHierarchy(
      commune: commune == null ? null : AdminUnit.fromJson(commune),
      province: province == null ? null : AdminUnit.fromJson(province),
    );
  }

  /// Commune, ward or special zone.
  final AdminUnit? commune;

  /// Province or centrally-run city.
  final AdminUnit? province;
}

/// One autocomplete suggestion (`AutocompleteItem`). Has no coordinates:
/// call `search.place(item.placeId)` to get them.
@immutable
class AutocompleteItem {
  /// Creates a suggestion.
  const AutocompleteItem({
    required this.placeId,
    required this.name,
    required this.address,
    required this.type,
    this.category,
    this.distanceM,
  });

  /// Parses `AutocompleteItem` JSON.
  factory AutocompleteItem.fromJson(JsonMap json) => AutocompleteItem(
    placeId: reqString(json, 'place_id'),
    name: reqString(json, 'name'),
    address: reqString(json, 'address'),
    type: PlaceType.fromValue(reqString(json, 'type')),
    category: optString(json, 'category'),
    distanceM: optDouble(json, 'distance_m'),
  );

  /// Opaque id, only for `search.place()`.
  final String placeId;

  /// Display name.
  final String name;

  /// Full address for display.
  final String address;

  /// Result kind.
  final PlaceType type;

  /// Place category, e.g. `cafe`, `school`.
  final String? category;

  /// Distance to the `focus` point in metres, when a focus was given.
  final double? distanceM;

  @override
  String toString() => 'AutocompleteItem($placeId, $name)';
}

/// Place details (`Place`).
@immutable
class Place {
  /// Creates a place.
  const Place({
    required this.placeId,
    required this.name,
    required this.address,
    required this.type,
    required this.location,
    this.category,
    this.houseNumber,
    this.street,
    this.admin,
  });

  /// Parses `Place` JSON.
  factory Place.fromJson(JsonMap json) {
    final admin = optMap(json, 'admin');
    return Place(
      placeId: reqString(json, 'place_id'),
      name: reqString(json, 'name'),
      address: reqString(json, 'address'),
      type: PlaceType.fromValue(reqString(json, 'type')),
      location: latLngFromJson(reqMap(json, 'location')),
      category: optString(json, 'category'),
      houseNumber: optString(json, 'house_number'),
      street: optString(json, 'street'),
      admin: admin == null ? null : AdminHierarchy.fromJson(admin),
    );
  }

  /// Opaque id.
  final String placeId;

  /// Display name.
  final String name;

  /// Full address for display.
  final String address;

  /// Result kind.
  final PlaceType type;

  /// Coordinates (WGS84).
  final LatLng location;

  /// Place category, e.g. `cafe`, `school`.
  final String? category;

  /// House number, when known.
  final String? houseNumber;

  /// Street name, when known.
  final String? street;

  /// Commune and province.
  final AdminHierarchy? admin;

  @override
  String toString() => 'Place($placeId, $name, $location)';
}

/// A reverse-geocoding candidate (`ReverseItem`): a [Place] plus its distance
/// to the queried point.
@immutable
class ReverseItem extends Place {
  /// Creates a reverse-geocoding candidate.
  const ReverseItem({
    required super.placeId,
    required super.name,
    required super.address,
    required super.type,
    required super.location,
    required this.distanceM,
    super.category,
    super.houseNumber,
    super.street,
    super.admin,
  });

  /// Parses `ReverseItem` JSON.
  factory ReverseItem.fromJson(JsonMap json) {
    final place = Place.fromJson(json);
    return ReverseItem(
      placeId: place.placeId,
      name: place.name,
      address: place.address,
      type: place.type,
      location: place.location,
      distanceM: reqDouble(json, 'distance_m'),
      category: place.category,
      houseNumber: place.houseNumber,
      street: place.street,
      admin: place.admin,
    );
  }

  /// Distance from the queried point, in metres.
  final double distanceM;
}

/// Result of reverse geocoding (`ReverseResponse`).
@immutable
class ReverseResult {
  /// Creates a reverse-geocoding result.
  const ReverseResult({required this.results, this.admin});

  /// Parses `ReverseResponse` JSON.
  factory ReverseResult.fromJson(JsonMap json) {
    final admin = optMap(json, 'admin');
    return ReverseResult(
      results: reqList(json, 'results', ReverseItem.fromJson),
      admin: admin == null ? null : AdminHierarchy.fromJson(admin),
    );
  }

  /// Address candidates, nearest first.
  final List<ReverseItem> results;

  /// Commune and province containing the queried point.
  final AdminHierarchy? admin;
}

/// One instruction of a route (`RouteStep`).
@immutable
class RouteStep {
  /// Creates a step.
  const RouteStep({
    required this.maneuver,
    required this.instruction,
    required this.distanceM,
    required this.durationS,
    required this.polylineIndex,
    this.name,
  });

  /// Parses `RouteStep` JSON.
  factory RouteStep.fromJson(JsonMap json) => RouteStep(
    maneuver: Maneuver.fromValue(reqString(json, 'maneuver')),
    instruction: reqString(json, 'instruction'),
    distanceM: reqDouble(json, 'distance_m'),
    durationS: reqDouble(json, 'duration_s'),
    polylineIndex: reqInt(json, 'polyline_index'),
    name: optString(json, 'name'),
  );

  /// Kind of turn.
  final Maneuver maneuver;

  /// Vietnamese instruction, e.g. `Rẽ phải vào Đường Nguyễn Huệ`.
  final String instruction;

  /// Name of the road taken next.
  final String? name;

  /// Length of this step in metres.
  final double distanceM;

  /// Duration of this step in seconds.
  final double durationS;

  /// Index of the polyline vertex where this step starts.
  final int polylineIndex;
}

/// The part of a route between two consecutive points (`RouteLeg`).
@immutable
class RouteLeg {
  /// Creates a leg.
  const RouteLeg({
    required this.distanceM,
    required this.durationS,
    required this.steps,
  });

  /// Parses `RouteLeg` JSON.
  factory RouteLeg.fromJson(JsonMap json) => RouteLeg(
    distanceM: reqDouble(json, 'distance_m'),
    durationS: reqDouble(json, 'duration_s'),
    steps: optList(json, 'steps', RouteStep.fromJson),
  );

  /// Length in metres.
  final double distanceM;

  /// Duration in seconds.
  final double durationS;

  /// Instructions (empty when the route was requested with `steps: false`).
  final List<RouteStep> steps;
}

/// A computed route (`RouteResponse`).
class RouteResult {
  /// Creates a route.
  RouteResult({
    required this.distanceM,
    required this.durationS,
    required this.polyline,
    required this.polylinePrecision,
    required this.bbox,
    required this.legs,
    this.snapped = const [],
  });

  /// Parses `RouteResponse` JSON (the whole response, with `route` and
  /// `snapped`).
  factory RouteResult.fromJson(JsonMap json) {
    final route = reqMap(json, 'route');
    final bbox = reqNumberList(route, 'bbox');
    if (bbox.length != 4) {
      throw FormatException('Expected 4 numbers at "bbox", got ${bbox.length}');
    }
    return RouteResult(
      distanceM: reqDouble(route, 'distance_m'),
      durationS: reqDouble(route, 'duration_s'),
      polyline: reqString(route, 'polyline'),
      polylinePrecision: reqInt(route, 'polyline_precision'),
      bbox: bbox,
      legs: reqList(route, 'legs', RouteLeg.fromJson),
      snapped: optList(json, 'snapped', latLngFromJson),
    );
  }

  /// Total length in metres.
  final double distanceM;

  /// Total duration in seconds.
  final double durationS;

  /// Google encoded polyline of the geometry. See [points].
  final String polyline;

  /// Decimals used to encode [polyline] (6).
  final int polylinePrecision;

  /// `[min_lng, min_lat, max_lng, max_lat]`. See [bounds].
  final List<double> bbox;

  /// One leg per pair of consecutive input points.
  final List<RouteLeg> legs;

  /// Input points snapped onto the road network, in input order.
  final List<LatLng> snapped;

  List<LatLng>? _points;

  /// The decoded geometry (decoded once, on first access).
  List<LatLng> get points => _points ??= List.unmodifiable(
    decodePolyline(polyline, polylinePrecision),
  );

  /// Bounding box of the route.
  LatLngBounds get bounds => LatLngBounds(
    southwest: LatLng(bbox[1], bbox[0]),
    northeast: LatLng(bbox[3], bbox[2]),
  );

  /// All steps of all legs, in order.
  Iterable<RouteStep> get steps => legs.expand((leg) => leg.steps);

  @override
  String toString() => 'RouteResult(${distanceM}m, ${durationS}s)';
}

/// Status of one source–destination pair in a matrix.
enum MatrixStatus {
  /// A route was found.
  ok('ok'),

  /// No route between the two points.
  noRoute('no_route'),

  /// One of the points is too far from any road.
  unsnappable('unsnappable'),

  /// A value this SDK version does not know yet.
  unknown('unknown');

  const MatrixStatus(this.value);

  /// The API value.
  final String value;

  /// Parses the API value; unknown values become [unknown].
  static MatrixStatus fromValue(String value) => MatrixStatus.values.firstWhere(
    (s) => s.value == value && s != unknown,
    orElse: () => unknown,
  );
}

/// One cell of a matrix (`MatrixElement`).
@immutable
class MatrixElement {
  /// Creates a matrix cell.
  const MatrixElement({required this.status, this.durationS, this.distanceM});

  /// Parses `MatrixElement` JSON.
  factory MatrixElement.fromJson(JsonMap json) => MatrixElement(
    status: MatrixStatus.fromValue(reqString(json, 'status')),
    durationS: optDouble(json, 'duration_s'),
    distanceM: optDouble(json, 'distance_m'),
  );

  /// Whether a route was found.
  final MatrixStatus status;

  /// Duration in seconds, when [status] is [MatrixStatus.ok].
  final double? durationS;

  /// Distance in metres, when [status] is [MatrixStatus.ok].
  final double? distanceM;
}

/// Result of a matrix request (`MatrixResponse`).
@immutable
class MatrixResult {
  /// Creates a matrix result.
  const MatrixResult({required this.rows});

  /// Parses `MatrixResponse` JSON.
  factory MatrixResult.fromJson(JsonMap json) => MatrixResult(
    rows: reqList(
      json,
      'rows',
      (row) => List<MatrixElement>.unmodifiable(
        reqList(row, 'elements', MatrixElement.fromJson),
      ),
    ),
  );

  /// One row per source, one element per destination.
  final List<List<MatrixElement>> rows;

  /// The cell for source [source] and destination [destination].
  MatrixElement element(int source, int destination) =>
      rows[source][destination];
}
