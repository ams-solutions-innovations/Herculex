// The alarm the person set for tomorrow morning, and the small rules around
// it. Pure Dart.

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';

/// Minutes before bedtime that the wind-down reminder arrives.
const int windDownLeadMinutes = 45;

/// A bedtime of [minute] after midnight, on the evening of [eveningDate], as a
/// moment: before noon on the clock it falls after midnight, so on the next
/// date.
DateTime bedtimeOn(int minute, DateTime eveningDate) {
  final day = minute >= 12 * 60 ? eveningDate : eveningDate.addDays(1);
  return DateTime(day.year, day.month, day.day, 0, minute);
}

/// Whose time the alarm is.
enum WakeAlarmMode {
  /// The one the app recommended.
  recommended,

  /// One the person picked.
  own,
}

/// An alarm the person confirmed. Nothing builds one without a tap on "Set".
class WakeAlarmSetting {
  const WakeAlarmSetting({
    required this.alarm,
    required this.mode,
    this.windDownAt,
  });

  /// When it goes off.
  final DateTime alarm;
  final WakeAlarmMode mode;

  /// The wind-down reminder set with it, or null when none was asked for.
  final DateTime? windDownAt;

  /// The morning it wakes the person, as the check-in files it.
  String get nightIso => formatIsoDay(alarm);

  @override
  bool operator ==(Object other) =>
      other is WakeAlarmSetting &&
      other.alarm == alarm &&
      other.mode == mode &&
      other.windDownAt == windDownAt;

  @override
  int get hashCode => Object.hash(alarm, mode, windDownAt);
}

/// When the wind-down reminder comes for a night that starts at [bedtime], or
/// null when that moment has already passed at [now].
DateTime? windDownAtFor(DateTime bedtime, {required DateTime now}) {
  final at = bedtime.subtract(const Duration(minutes: windDownLeadMinutes));
  return at.isAfter(now) ? at : null;
}

/// When the first session of [day] starts, from sessions that are still to
/// come and have a time. Null when none does.
DateTime? firstSessionStart(
  DateTime day,
  Iterable<({String status, int? startMinutes})> sessions,
) {
  int? first;
  for (final s in sessions) {
    final minutes = s.startMinutes;
    if (minutes == null) continue;
    if (s.status == ScheduleStatus.done ||
        s.status == ScheduleStatus.skipped ||
        s.status == ScheduleStatus.moved) {
      continue;
    }
    if (first == null || minutes < first) first = minutes;
  }
  if (first == null) return null;
  // Wall-clock fields: a session at 07:30 is at 07:30 on a daylight-saving day.
  return DateTime(day.year, day.month, day.day, 0, first);
}

/// The first moment after [after] when the clock reads [minuteOfDay]
/// (minutes after midnight). Wall-clock fields, so a time picked as 06:30 is
/// 06:30 on a daylight-saving day too.
DateTime nextClockTime(DateTime after, int minuteOfDay) {
  final today = DateTime(after.year, after.month, after.day);
  final candidate = DateTime(
    today.year,
    today.month,
    today.day,
    0,
    minuteOfDay,
  );
  if (candidate.isAfter(after)) return candidate;
  final tomorrow = today.addDays(1);
  return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 0, minuteOfDay);
}

/// [t] rounded up to the next five minutes (unchanged on a multiple of five
/// with no seconds).
DateTime ceilToFive(DateTime t) {
  final past = t.minute % 5 * 60 + t.second;
  if (past == 0 && t.millisecond == 0 && t.microsecond == 0) return t;
  final floor = DateTime(
    t.year,
    t.month,
    t.day,
    t.hour,
    t.minute - t.minute % 5,
  );
  return floor.add(const Duration(minutes: 5));
}
