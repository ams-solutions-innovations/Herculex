import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';

/// Nights before the start that the trial is compared with (spec §7).
const trialComparisonNights = SleepIntelligenceParams.baselineNights;

/// Recorded nights needed on each side before a change is quoted (heuristics:
/// a median of two nights says nothing).
const _minNightsBefore = 7;
const _minNightsDuring = 3;

/// One "try it for 10 nights" trial: skip [avoid] and watch [outcome] (spec
/// §7). The first night is [startIso], the night after the day the user began.
class SleepTrial {
  const SleepTrial({
    required this.id,
    required this.avoid,
    required this.outcome,
    required this.startIso,
    this.nights = SleepIntelligenceParams.trialNights,
  });

  final String id;
  final DayExposure avoid;
  final PatternOutcome outcome;
  final String startIso;
  final int nights;

  /// The last night of the trial.
  String get endIso => addIsoDays(startIso, nights - 1);

  Map<String, Object?> toJson() => {
    'id': id,
    'avoid': avoid.name,
    'outcome': outcome.name,
    'start': startIso,
    'nights': nights,
  };

  /// The trial in [json], or null when it is not one (a stored value from an
  /// older or damaged install is ignored, never fatal).
  static SleepTrial? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final start = json['start'];
    final nights = json['nights'] ?? SleepIntelligenceParams.trialNights;
    final avoid = DayExposure.values.asNameMap()[json['avoid']];
    final outcome = PatternOutcome.values.asNameMap()[json['outcome']];
    if (id is! String || avoid == null || outcome == null) return null;
    if (start is! String || !_isIsoDay(start)) return null;
    if (nights is! int || nights < 1 || nights > 30) return null;
    return SleepTrial(
      id: id,
      avoid: avoid,
      outcome: outcome,
      startIso: start,
      nights: nights,
    );
  }
}

bool _isIsoDay(String s) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return false;
  final d = parseIsoDay(s);
  return formatIsoDay(d) == s;
}

enum TrialStatus { running, done, abandoned }

/// Where a trial stands as of one night.
class TrialResult {
  const TrialResult({
    required this.status,
    required this.nightsDone,
    required this.nightsKept,
    this.medianDuring,
    this.medianBefore,
    this.delta,
  });

  final TrialStatus status;

  /// Trial nights that have happened, up to the trial's length.
  final int nightsDone;

  /// Of those, the nights known to be without the exposure.
  final int nightsKept;

  /// The outcome's median on the kept nights, and on the nights before the
  /// start, in the outcome's unit. Null until there are enough recorded
  /// nights.
  final double? medianDuring;
  final double? medianBefore;

  /// `medianDuring − medianBefore`.
  final double? delta;
}

/// A trial with its result, for the page.
class TrialProgress {
  const TrialProgress({required this.trial, required this.result});

  final SleepTrial trial;
  final TrialResult result;
}

int _dayIndex(String iso) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]).millisecondsSinceEpoch ~/ 86400000;
}

/// Where [trial] stands on the night [asOfIso].
///
/// A trial night is kept when its day is logged and holds no [SleepTrial.avoid]
/// (a day with nothing logged is not read as clean). "Before" is the
/// [trialComparisonNights] nights ahead of the start; "during" is the outcome
/// on the kept nights that have a record. The trial is done after its last
/// night, and abandoned as soon as fewer than half of its nights can still be
/// kept.
TrialResult evaluateTrial(
  SleepTrial trial,
  List<NightFeatures> nights,
  Map<String, Set<DayExposure>> exposuresByNight, {
  required String asOfIso,
}) {
  final elapsed = (_dayIndex(asOfIso) - _dayIndex(trial.startIso) + 1).clamp(
    0,
    trial.nights,
  );
  final trialDates = [
    for (var i = 0; i < elapsed; i++) addIsoDays(trial.startIso, i),
  ];
  final keptDates = {
    for (final d in trialDates)
      if (exposuresByNight[d] != null &&
          !exposuresByNight[d]!.contains(trial.avoid))
        d,
  };

  final from = addIsoDays(trial.startIso, -trialComparisonNights);
  final values = outcomeValuesByNight(trial.outcome, [
    for (final n in nights)
      if (n.dateIso.compareTo(from) >= 0 &&
          (n.dateIso.compareTo(trial.startIso) < 0 ||
              keptDates.contains(n.dateIso)))
        n,
  ]);
  final before = [
    for (final e in values.entries)
      if (e.key.compareTo(trial.startIso) < 0) e.value,
  ];
  final during = [
    for (final e in values.entries)
      if (e.key.compareTo(trial.startIso) >= 0) e.value,
  ];
  final medianBefore = before.length >= _minNightsBefore
      ? median(before)
      : null;
  final medianDuring = during.length >= _minNightsDuring
      ? median(during)
      : null;

  final remaining = trial.nights - elapsed;
  final status = (keptDates.length + remaining) * 2 < trial.nights
      ? TrialStatus.abandoned
      : remaining == 0
      ? TrialStatus.done
      : TrialStatus.running;

  return TrialResult(
    status: status,
    nightsDone: elapsed,
    nightsKept: keptDates.length,
    medianDuring: medianDuring,
    medianBefore: medianBefore,
    delta: medianBefore == null || medianDuring == null
        ? null
        : medianDuring - medianBefore,
  );
}
