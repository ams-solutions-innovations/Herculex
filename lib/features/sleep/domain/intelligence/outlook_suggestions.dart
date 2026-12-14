import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';

/// Something to do tonight, and the habit that would stop it coming up.
/// [addresses] is the exposure that triggered it.
class OutlookSuggestion {
  const OutlookSuggestion({
    required this.id,
    required this.addresses,
    required this.tonight,
    required this.nextTime,
  });

  final String id;
  final DayExposure? addresses;
  final String tonight;
  final String nextTime;
}

class _Entry {
  const _Entry(this.id, this.exposures, this.tonight, this.nextTime);

  final String id;
  final List<DayExposure> exposures;
  final String tonight;
  final String Function(DateTime? usualBedtime, bool use24h) nextTime;
}

String _caffeineCutoff(DateTime? usualBedtime, bool use24h) {
  if (usualBedtime == null) {
    return 'Set your caffeine cut-off about '
        '${SleepIntelligenceParams.caffeineCutoffHoursBeforeBed} hours before '
        'bed.';
  }
  final cutoff = usualBedtime.subtract(
    const Duration(hours: SleepIntelligenceParams.caffeineCutoffHoursBeforeBed),
  );
  return 'Set your caffeine cut-off at ${clockText(cutoff, use24h: use24h)}.';
}

final _entries = <_Entry>[
  _Entry(
    'windDown',
    const [
      DayExposure.lateSession,
      DayExposure.hardSession,
      DayExposure.heavyLowerBody,
      DayExposure.highVolume,
    ],
    'Give yourself a longer wind-down: dim lights, a warm shower and 20 calm '
        'minutes before bed.',
    (_, _) => 'Finish hard or heavy leg sessions at least 4 hours before bed.',
  ),
  _Entry(
    'alcohol',
    const [DayExposure.alcohol],
    'Switch to water now and leave 3 hours between your last drink and bed.',
    (_, _) =>
        'Keep drinks earlier in the evening, and skip them before hard '
        'training days.',
  ),
  _Entry(
    'caffeine',
    const [DayExposure.lateCaffeine],
    'No more caffeine today.',
    _caffeineCutoff,
  ),
  _Entry(
    'lightEvening',
    const [
      DayExposure.heavyDinner,
      DayExposure.highCarbDinner,
      DayExposure.highFatDinner,
      DayExposure.lateMeal,
    ],
    'Keep the rest of the evening light and leave 2–3 hours before lying '
        'down.',
    (_, _) => 'Move the biggest meal earlier in the day.',
  ),
  _Entry(
    'sodium',
    const [DayExposure.highSodium],
    'Have a glass of water now rather than a lot right before bed.',
    (_, _) => 'Spread salty food across the day.',
  ),
  _Entry(
    'lowCalorie',
    const [DayExposure.lowCalorieDay],
    "If you're hungry at bedtime, a small protein snack beats lying awake "
        'hungry.',
    (_, _) => "Keep some of the day's food for the evening.",
  ),
  _Entry(
    'stress',
    const [DayExposure.stress],
    "Write tomorrow's list down and take 20 screen-free minutes before bed.",
    (_, _) => 'Plan a wind-down slot on busy days.',
  ),
  _Entry(
    'screens',
    const [DayExposure.screens],
    'Put the phone away a while before you lie down and keep the lights low.',
    (_, _) => 'Charge the phone out of reach of the bed.',
  ),
  _Entry(
    'travel',
    const [DayExposure.travel],
    'Keep the room dark and cool.',
    (_, _) => 'Get outdoor light early tomorrow morning.',
  ),
  _Entry(
    'unwell',
    const [DayExposure.unwell],
    'Prioritise sleep tonight.',
    (_, _) => "Keep tomorrow's training easy.",
  ),
];

/// One suggestion per kind of exposure in [today], in a fixed order. Times
/// follow the clock setting ([use24h]); [usualBedtime] anchors the caffeine
/// cut-off.
List<OutlookSuggestion> suggestionsFor(
  Set<DayExposure> today, {
  required DateTime? usualBedtime,
  required bool use24h,
}) => [
  for (final e in _entries)
    if (e.exposures.any(today.contains))
      OutlookSuggestion(
        id: e.id,
        addresses: e.exposures.firstWhere(today.contains),
        tonight: e.tonight,
        nextTime: e.nextTime(usualBedtime, use24h),
      ),
];

/// What to do next time for [exposure], or null when it has no suggestion
/// (a rest day, a luteal phase and so on). Pattern insights reuse this text.
String? nextTimeSuggestionFor(
  DayExposure exposure, {
  required DateTime? usualBedtime,
  required bool use24h,
}) {
  for (final e in _entries) {
    if (e.exposures.contains(exposure)) {
      return e.nextTime(usualBedtime, use24h);
    }
  }
  return null;
}
