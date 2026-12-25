/// When night starts and ends for the Auto setting. Pure Dart.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/solar_times.dart';
import 'package:herculex/core/utils/zone_coordinates.dart';
import 'package:herculex/features/sleep/domain/wake_alarm.dart';

/// Night when the sun cannot be worked out: an unknown zone, or a place where
/// it does not set that day.
const _fallbackStartHour = 19;
const _fallbackEndHour = 7;

/// One night, from [start] up to but not including [end], on the phone's clock.
@immutable
class NightWindow {
  const NightWindow({
    required this.start,
    required this.end,
    this.startsAtWindDown = false,
  });

  final DateTime start;
  final DateTime end;

  /// Winding down came before the sunset.
  final bool startsAtWindDown;

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);

  @override
  bool operator ==(Object other) =>
      other is NightWindow &&
      other.start == start &&
      other.end == end &&
      other.startsAtWindDown == startsAtWindDown;

  @override
  int get hashCode => Object.hash(start, end, startsAtWindDown);

  @override
  String toString() => 'NightWindow($start – $end)';
}

/// Night from [sunset] or [windDown], whichever comes first, until [sunrise].
NightWindow nightWindow({
  required DateTime sunset,
  DateTime? sunrise,
  DateTime? windDown,
}) {
  final early = windDown != null && windDown.isBefore(sunset);
  return NightWindow(
    start: early ? windDown : sunset,
    end:
        sunrise ??
        DateTime(sunset.year, sunset.month, sunset.day + 1, _fallbackEndHour),
    startsAtWindDown: early,
  );
}

/// The sunset of [day] where [zone] is, on the phone's clock, or 19:00 when it
/// cannot be worked out.
DateTime sunsetOn(DateTime day, String? zone) =>
    _sun(day, zone)?.sunset.toLocal() ??
    DateTime(day.year, day.month, day.day, _fallbackStartHour);

/// The night that holds at [now], or the next one. [bedtimeMinute] is the
/// usual bedtime in minutes after midnight; night starts when winding down for
/// it does, if that is before the sunset.
NightWindow nightWindowAt(DateTime now, {String? zone, int? bedtimeMinute}) {
  final today = now.dateOnly;
  final last = _nightFrom(today.addDays(-1), zone, bedtimeMinute);
  return now.isBefore(last.end) ? last : _nightFrom(today, zone, bedtimeMinute);
}

/// The night that begins on the evening of [evening].
NightWindow _nightFrom(DateTime evening, String? zone, int? bedtimeMinute) {
  final morning = evening.addDays(1);
  return nightWindow(
    sunset: sunsetOn(evening, zone),
    sunrise:
        _sun(morning, zone)?.sunrise.toLocal() ??
        DateTime(morning.year, morning.month, morning.day, _fallbackEndHour),
    windDown: bedtimeMinute == null
        ? null
        : bedtimeOn(
            bedtimeMinute,
            evening,
          ).subtract(const Duration(minutes: windDownLeadMinutes)),
  );
}

({DateTime sunrise, DateTime sunset})? _sun(DateTime day, String? zone) {
  final at = zone == null ? null : zoneCoordinates(zone);
  if (at == null) return null;
  return solarTimes(
    day,
    lat: at.lat,
    lon: at.lon,
    // [zone] is the phone's own, so the phone's clock says how far it is ahead.
    utcOffset: DateTime(day.year, day.month, day.day, 12).timeZoneOffset,
  );
}
