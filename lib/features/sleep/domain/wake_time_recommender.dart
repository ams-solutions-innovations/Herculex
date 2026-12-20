// When to be in bed and when to wake, in whole sleep cycles, and how a wake
// time the user picks sits against those cycles. Pure Dart; every time comes
// in as an argument.
//
// Sleep lasts real minutes, so the arithmetic here is on durations, not on
// wall-clock fields: a night that crosses a daylight-saving change is one
// hour longer or shorter on the clock and still 90 minutes per cycle.

import 'dart:math' as math;

import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';

/// Tuning for the recommender. All heuristics, not measurements.
abstract final class WakeTimeParams {
  /// One sleep cycle.
  static const int cycleMinutes = 90;

  /// A night this much shorter than the need still counts as meeting it, so
  /// 8 h fits in five cycles (7 h 30 min) rather than six (9 h).
  static const int shortfallToleranceMin = 30;

  /// Time from the alarm to the first event: up, fed, out of the door.
  static const int firstEventLeadMin = 60;

  /// An alarm this close to the end of a cycle fits.
  static const int fitMarginMin = 10;

  static const int minCycles = 3;
  static const int maxCycles = 7;

  /// Times shown are multiples of this.
  static const int roundMin = 5;
}

/// What the alarm is fitted to.
enum WakeAnchorKind {
  /// The first training session of the day.
  firstEvent,

  /// The first timed event of the day in the phone's calendar.
  calendarEvent,

  /// The time the user usually wakes on that weekday.
  usualWake,
}

/// The latest time the alarm may ring, and why.
class WakeBy {
  const WakeBy({required this.time, required this.kind});

  final DateTime time;
  final WakeAnchorKind kind;
}

/// The earlier of "an hour before [firstEvent]" and [usualWake], or null when
/// neither is known. [firstEventKind] says what the event is.
WakeBy? chooseWakeBy({
  DateTime? firstEvent,
  WakeAnchorKind firstEventKind = WakeAnchorKind.firstEvent,
  DateTime? usualWake,
}) {
  final byEvent = firstEvent?.subtract(
    const Duration(minutes: WakeTimeParams.firstEventLeadMin),
  );
  if (byEvent != null && (usualWake == null || !usualWake.isBefore(byEvent))) {
    return WakeBy(time: byEvent, kind: firstEventKind);
  }
  if (usualWake != null) {
    return WakeBy(time: usualWake, kind: WakeAnchorKind.usualWake);
  }
  return null;
}

/// One stretch of 90 minutes.
class SleepCycle {
  const SleepCycle({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
}

/// A bedtime and an alarm that frame whole cycles.
class WakeRecommendation {
  const WakeRecommendation({
    required this.bedtime,
    required this.fallAsleepAt,
    required this.alarm,
    required this.latencyMinutes,
    required this.cycles,
    required this.kind,
    required this.wakeBy,
  });

  /// Into bed.
  final DateTime bedtime;

  /// Asleep, [latencyMinutes] after [bedtime].
  final DateTime fallAsleepAt;

  /// The end of the last cycle, never after [wakeBy].
  final DateTime alarm;
  final int latencyMinutes;
  final List<SleepCycle> cycles;
  final WakeAnchorKind kind;
  final DateTime wakeBy;

  int get cycleCount => cycles.length;
  int get sleepMinutes => cycleCount * WakeTimeParams.cycleMinutes;
}

/// Bedtime and alarm for a night that must end by [wakeBy].
///
/// The need is [needHours] plus up to one hour of [debtHours] (the same
/// repayment the evening outlook uses). It is met in whole cycles, at most
/// [WakeTimeParams.shortfallToleranceMin] short. Bedtime is rounded down to
/// five minutes, so the alarm lands on a cycle end at or just before [wakeBy].
WakeRecommendation recommendWake({
  required DateTime wakeBy,
  required WakeAnchorKind kind,
  required double needHours,
  required double debtHours,
  required int latencyMin,
}) {
  final repay = math.min(
    math.max(debtHours, 0),
    SleepIntelligenceParams.outlookMaxDebtRepayHours,
  );
  final needMin = ((needHours + repay) * 60).round();
  final count = _cyclesFor(
    needMin - WakeTimeParams.shortfallToleranceMin,
  ).clamp(WakeTimeParams.minCycles, WakeTimeParams.maxCycles);
  final sleepMin = count * WakeTimeParams.cycleMinutes;

  final bedtime = _floorToFive(
    wakeBy.subtract(Duration(minutes: sleepMin + latencyMin)),
  );
  final fallAsleepAt = bedtime.add(Duration(minutes: latencyMin));
  return WakeRecommendation(
    bedtime: bedtime,
    fallAsleepAt: fallAsleepAt,
    alarm: fallAsleepAt.add(Duration(minutes: sleepMin)),
    latencyMinutes: latencyMin,
    cycles: [
      for (var i = 0; i < count; i++)
        SleepCycle(
          start: fallAsleepAt.add(
            Duration(minutes: i * WakeTimeParams.cycleMinutes),
          ),
          end: fallAsleepAt.add(
            Duration(minutes: (i + 1) * WakeTimeParams.cycleMinutes),
          ),
        ),
    ],
    kind: kind,
    wakeBy: wakeBy,
  );
}

/// Whether a picked alarm ends a cycle.
enum WakeFit { fits, cutsCycle }

/// How a wake time the user picked sits against the cycles of the night.
class WakeFeedback {
  const WakeFeedback({
    required this.fit,
    required this.sleepMinutes,
    required this.belowNeed,
    required this.lateForFirstEvent,
    this.earlier,
    this.later,
  });

  final WakeFit fit;

  /// From falling asleep to the alarm; 0 when the alarm is before that.
  final int sleepMinutes;

  /// Shorter than the need by more than the tolerance.
  final bool belowNeed;

  /// The picked alarm is after the latest time the first event allows.
  final bool lateForFirstEvent;

  /// The cycle end before the pick, when it still meets the need.
  final DateTime? earlier;

  /// The cycle end after the pick, or the first one that meets the need when
  /// the pick is short. Null when it would be after the first event.
  final DateTime? later;
}

/// [alarm] against a night that starts with the user in bed at [bedtime].
WakeFeedback wakeFeedback({
  required DateTime alarm,
  required DateTime bedtime,
  required int latencyMin,
  required double needHours,
  DateTime? wakeBy,
}) {
  const cycle = WakeTimeParams.cycleMinutes;
  final asleep = bedtime.add(Duration(minutes: latencyMin));
  final minutes = (alarm.difference(asleep).inSeconds / 60).round();
  final needFloor =
      (needHours * 60).round() - WakeTimeParams.shortfallToleranceMin;
  final belowNeed = minutes < needFloor;
  final late = wakeBy != null && alarm.isAfter(wakeBy);

  DateTime end(int cycles) =>
      _nearestFive(asleep.add(Duration(minutes: cycles * cycle)));
  DateTime? withinFirstEvent(DateTime t) =>
      wakeBy != null && t.isAfter(wakeBy) ? null : t;

  final into = minutes > 0 ? minutes % cycle : 0;
  final onEnd =
      minutes > 0 &&
      (into <= WakeTimeParams.fitMarginMin ||
          cycle - into <= WakeTimeParams.fitMarginMin);
  final fit = onEnd ? WakeFit.fits : WakeFit.cutsCycle;

  if (belowNeed) {
    return WakeFeedback(
      fit: fit,
      sleepMinutes: math.max(minutes, 0),
      belowNeed: true,
      lateForFirstEvent: late,
      later: withinFirstEvent(end(math.max(_cyclesFor(needFloor), 1))),
    );
  }
  if (onEnd) {
    return WakeFeedback(
      fit: fit,
      sleepMinutes: minutes,
      belowNeed: false,
      lateForFirstEvent: late,
    );
  }
  final done = minutes ~/ cycle;
  return WakeFeedback(
    fit: fit,
    sleepMinutes: minutes,
    belowNeed: false,
    lateForFirstEvent: late,
    earlier: done >= 1 && done * cycle >= needFloor ? end(done) : null,
    later: withinFirstEvent(end(done + 1)),
  );
}

/// Where a handle dragged to [rawMinutes] after falling asleep lands: on the
/// end of a cycle when it is within [WakeTimeParams.fitMarginMin] of one,
/// otherwise on the nearest five minutes. [cycleEnd] is the number of that
/// cycle when it snapped, null otherwise. The result stays inside
/// [minMinutes]..[maxMinutes].
({int minutes, int? cycleEnd}) snapWakeMinutes(
  int rawMinutes, {
  required int minMinutes,
  required int maxMinutes,
}) {
  const cycle = WakeTimeParams.cycleMinutes;
  final raw = rawMinutes.clamp(minMinutes, maxMinutes);
  final nearestEnd = (raw / cycle).round();
  final end = nearestEnd * cycle;
  if (nearestEnd >= 1 &&
      (raw - end).abs() <= WakeTimeParams.fitMarginMin &&
      end >= minMinutes &&
      end <= maxMinutes) {
    return (minutes: end, cycleEnd: nearestEnd);
  }
  const step = WakeTimeParams.roundMin;
  return (
    minutes: ((raw / step).round() * step).clamp(minMinutes, maxMinutes),
    cycleEnd: null,
  );
}

/// Whole cycles that cover [minutes] (at least zero).
int _cyclesFor(int minutes) => minutes <= 0
    ? 0
    : (minutes + WakeTimeParams.cycleMinutes - 1) ~/
          WakeTimeParams.cycleMinutes;

DateTime _floorToFive(DateTime t) => t.subtract(
  Duration(
    minutes: t.minute % WakeTimeParams.roundMin,
    seconds: t.second,
    milliseconds: t.millisecond,
    microseconds: t.microsecond,
  ),
);

DateTime _nearestFive(DateTime t) {
  final floor = _floorToFive(t);
  final rest = t.difference(floor).inSeconds;
  return rest * 2 >= WakeTimeParams.roundMin * 60
      ? floor.add(const Duration(minutes: WakeTimeParams.roundMin))
      : floor;
}
