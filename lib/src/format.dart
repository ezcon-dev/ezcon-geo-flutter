/// Formats a distance in metres for Vietnamese UI, following
/// `test/conformance/format.json`:
///
/// - under 1 km: rounded to 10 m (`850 m`);
/// - under 10 km: one decimal with a decimal comma, `,0` dropped (`1,2 km`,
///   `1 km`);
/// - otherwise whole kilometres (`15 km`).
///
/// Rounding happens before choosing the unit, so 995 m is `1 km` (not
/// `1000 m`) and 9960 m is `10 km`. Negative values are treated as 0.
String formatDistance(num meters) {
  _checkFinite(meters, 'meters');
  final m = meters < 0 ? 0 : meters;

  final tens = (m / 10).round() * 10;
  if (tens < 1000) return '$tens m';

  final tenthsOfKm = (m / 100).round();
  if (tenthsOfKm < 100) {
    final whole = tenthsOfKm ~/ 10;
    final decimal = tenthsOfKm % 10;
    return decimal == 0 ? '$whole km' : '$whole,$decimal km';
  }
  return '${(m / 1000).round()} km';
}

/// Formats a duration in seconds for Vietnamese UI, following
/// `test/conformance/format.json`:
///
/// - under 60 s: `dưới 1 phút`;
/// - under 1 hour: rounded minutes (`2 phút`);
/// - otherwise `X giờ Y phút`, with the minutes dropped when 0 (`2 giờ`).
///
/// Minutes are rounded before choosing the unit, so 3570 s is `1 giờ`.
/// Negative values are treated as 0.
String formatDuration(num seconds) {
  _checkFinite(seconds, 'seconds');
  final s = seconds < 0 ? 0 : seconds;
  if (s < 60) return 'dưới 1 phút';

  final totalMinutes = (s / 60).round();
  if (totalMinutes < 60) return '$totalMinutes phút';

  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  return minutes == 0 ? '$hours giờ' : '$hours giờ $minutes phút';
}

void _checkFinite(num value, String name) {
  if (value is double && !value.isFinite) {
    throw ArgumentError.value(value, name, 'must be finite');
  }
}
