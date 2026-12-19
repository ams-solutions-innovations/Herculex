// The one answer to "which day is the Sleep page on, and is it evening or
// morning?". Pure Dart. Every caller asks here; nothing else compares the
// clock's calendar date with a night.

import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';

/// Before this local hour the evening of the day before is not over: someone
/// awake at 00:30 is still in the same evening (heuristic).
const int defaultSleepDayCutoffHour = 4;

/// The shortest sleep that counts as the night. A nap that ends in the small
/// hours does not turn the evening into the morning (heuristic).
const Duration minMainSleep = Duration(hours: 3);

/// Evening is when the day is winding towards bed; morning is the stretch from
/// the cut-off to the evening.
enum SleepDayPhase { evening, morning }

/// One sleep, bed to wake, as local wall-clock times.
class SleepSpan {
  const SleepSpan({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
}

/// The day the Sleep page is on at one instant.
class SleepDay {
  const SleepDay({required this.date, required this.phase});

  /// Midnight of the calendar date the evening or morning belongs to. At
  /// 00:30 this is still the date that began the evening.
  final DateTime date;
  final SleepDayPhase phase;

  bool get isEvening => phase == SleepDayPhase.evening;
  bool get isMorning => phase == SleepDayPhase.morning;

  @override
  bool operator ==(Object other) =>
      other is SleepDay && other.date == date && other.phase == phase;

  @override
  int get hashCode => Object.hash(date, phase);

  @override
  String toString() => 'SleepDay($date, ${phase.name})';
}

/// The sleep day for [now].
///
/// Before [cutoffHour] it is still the evening of the calendar date before.
/// The morning starts at the cut-off, or earlier once [lastSleep] has ended:
/// a sleep of at least [minMainSleep] that ended after midnight and by [now].
/// From [eveningFromHour] on it is evening again.
///
/// Wall-clock arithmetic only (`addDays`, no 24-hour steps), so the two
/// daylight-saving nights are ordinary evenings with an odd hour in them.
SleepDay sleepDayFor(
  DateTime now, {
  SleepSpan? lastSleep,
  int cutoffHour = defaultSleepDayCutoffHour,
  int eveningFromHour = SleepIntelligenceParams.outlookFromHour,
}) {
  if (cutoffHour < 0 || cutoffHour >= eveningFromHour) {
    throw ArgumentError.value(
      cutoffHour,
      'cutoffHour',
      'must be at least 0 and before the evening hour ($eveningFromHour)',
    );
  }
  final today = now.dateOnly;
  if (now.hour < cutoffHour) {
    if (_endedSince(lastSleep, today, now)) {
      return SleepDay(date: today, phase: SleepDayPhase.morning);
    }
    return SleepDay(date: today.addDays(-1), phase: SleepDayPhase.evening);
  }
  return SleepDay(
    date: today,
    phase: now.hour >= eveningFromHour
        ? SleepDayPhase.evening
        : SleepDayPhase.morning,
  );
}

/// Whether [sleep] was a night's sleep that ended after [midnight] and by
/// [now].
bool _endedSince(SleepSpan? sleep, DateTime midnight, DateTime now) {
  if (sleep == null) return false;
  if (sleep.end.isBefore(midnight) || sleep.end.isAfter(now)) return false;
  return sleep.end.difference(sleep.start) >= minMainSleep;
}
