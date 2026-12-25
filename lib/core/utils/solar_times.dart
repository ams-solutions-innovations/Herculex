/// Sunrise and sunset from a date and a place, with no network and no
/// location access. The equations are NOAA's solar calculator.
library;

import 'dart:math' as math;

/// The sun's centre this far below the horizon is what an almanac calls
/// sunrise or sunset: half its width plus the bending of the air.
const _horizonZenithDegrees = 90.833;

double _rad(double degrees) => degrees * math.pi / 180;
double _deg(double radians) => radians * 180 / math.pi;

/// Sunrise and sunset on [day]'s calendar date at [lat], [lon] (degrees, north
/// and east positive), in UTC. [day] is a date on a clock [utcOffset] ahead of
/// UTC. Null when the sun does not rise or set then.
({DateTime sunrise, DateTime sunset})? solarTimes(
  DateTime day, {
  required double lat,
  required double lon,
  Duration utcOffset = Duration.zero,
}) {
  // Past the date line (Samoa, Kiribati) the clock is a day ahead of the sun,
  // so the date to work from in UTC is the one before.
  final ahead = ((720 - 4 * lon + utcOffset.inMinutes) / Duration.minutesPerDay)
      .floor();
  final midnight = DateTime.utc(day.year, day.month, day.day - ahead);

  // [side] is 1 for the sunrise and -1 for the sunset.
  DateTime? event(int side) {
    // Start from noon by the sun, then place the sun again at the time found.
    var minutes = 720 - 4 * lon;
    for (var pass = 0; pass < 2; pass++) {
      final sun = _sunAt(midnight, minutes);
      final cosHourAngle =
          (math.cos(_rad(_horizonZenithDegrees)) -
              math.sin(_rad(lat)) * math.sin(sun.declination)) /
          (math.cos(_rad(lat)) * math.cos(sun.declination));
      if (cosHourAngle.abs() > 1) return null;
      final hourAngle = _deg(math.acos(cosHourAngle));
      minutes = 720 - 4 * (lon + side * hourAngle) - sun.equationOfTime;
    }
    return midnight.add(Duration(seconds: (minutes * 60).round()));
  }

  final sunrise = event(1);
  final sunset = event(-1);
  if (sunrise == null || sunset == null) return null;
  return (sunrise: sunrise, sunset: sunset);
}

/// Declination (radians) and equation of time (minutes) at [minutes] after the
/// UTC [midnight].
({double declination, double equationOfTime}) _sunAt(
  DateTime midnight,
  double minutes,
) {
  final julianDay =
      midnight.millisecondsSinceEpoch / Duration.millisecondsPerDay +
      2440587.5 +
      minutes / Duration.minutesPerDay;
  final t = (julianDay - 2451545) / 36525;

  final meanLongitude = _rad(
    (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360,
  );
  final anomaly = _rad(357.52911 + t * (35999.05029 - 0.0001537 * t));
  final eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
  final centre =
      math.sin(anomaly) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
      math.sin(2 * anomaly) * (0.019993 - 0.000101 * t) +
      math.sin(3 * anomaly) * 0.000289;
  final node = _rad(125.04 - 1934.136 * t);
  final apparentLongitude =
      meanLongitude + _rad(centre - 0.00569 - 0.00478 * math.sin(node));
  final meanObliquity =
      23 +
      (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60;
  final obliquity = _rad(meanObliquity + 0.00256 * math.cos(node));

  final y = math.pow(math.tan(obliquity / 2), 2).toDouble();
  final equationOfTime =
      4 *
      _deg(
        y * math.sin(2 * meanLongitude) -
            2 * eccentricity * math.sin(anomaly) +
            4 *
                eccentricity *
                y *
                math.sin(anomaly) *
                math.cos(2 * meanLongitude) -
            0.5 * y * y * math.sin(4 * meanLongitude) -
            1.25 * eccentricity * eccentricity * math.sin(2 * anomaly),
      );

  return (
    declination: math.asin(math.sin(obliquity) * math.sin(apparentLongitude)),
    equationOfTime: equationOfTime,
  );
}
