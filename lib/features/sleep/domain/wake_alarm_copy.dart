// What the alarm card says about a wake time. Plain words, no engine terms;
// every time goes through [clockText] so it follows the 12/24-hour setting.

import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';

/// A line about a picked time, and whether it deserves the warning colour.
typedef WakeLine = ({String text, bool warn});

/// What [feedback] means for the person. [kind] is what the alarm is fitted
/// to (null when there is nothing to fit it to), [needHours] the sleep goal.
WakeLine wakeFeedbackLine(
  WakeFeedback feedback, {
  required bool use24h,
  required double needHours,
  WakeAnchorKind? kind,
}) {
  String at(DateTime t) => clockText(t, use24h: use24h);
  final better = [
    if (feedback.earlier case final t?) at(t),
    if (feedback.later case final t?) at(t),
  ].join(' or ');

  final buffer = StringBuffer();
  if (feedback.belowNeed) {
    buffer.write(
      'That is ${formatSleepMinutes(feedback.sleepMinutes)} of sleep, '
      'under your ${formatSleepDuration(needHours)} goal.',
    );
    if (feedback.later case final t?) buffer.write(' ${at(t)} gets you there.');
  } else if (feedback.fit == WakeFit.fits) {
    buffer.write('That ends a full cycle. Waking then is usually easier.');
  } else {
    buffer.write('That cuts your last cycle.');
    if (better.isNotEmpty) buffer.write(' $better fits better.');
  }
  if (feedback.lateForFirstEvent) {
    buffer.write(switch (kind) {
      WakeAnchorKind.firstEvent =>
        " It is later than you need to be up for tomorrow's session.",
      WakeAnchorKind.calendarEvent =>
        " It is later than you need to be up for tomorrow's first calendar "
            'event.',
      WakeAnchorKind.usualWake || null => ' It is later than you usually wake.',
    });
  }
  final warn =
      feedback.belowNeed ||
      feedback.fit == WakeFit.cutsCycle ||
      feedback.lateForFirstEvent;
  return (text: buffer.toString(), warn: warn);
}

/// Why the app recommends this alarm, in one or two sentences.
String wakeRecommendationWhy(WakeRecommendation r) {
  final sleep =
      '${formatSleepMinutes(r.sleepMinutes)} of sleep in ${r.cycleCount} '
      'cycles. You usually fall asleep in about ${r.latencyMinutes} min.';
  return switch (r.kind) {
    WakeAnchorKind.firstEvent =>
      "$sleep The alarm is an hour before tomorrow's session.",
    WakeAnchorKind.calendarEvent =>
      '$sleep The alarm is an hour before your first calendar event '
          'tomorrow.',
    WakeAnchorKind.usualWake => '$sleep The alarm is when you usually wake.',
  };
}
