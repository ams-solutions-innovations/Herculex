import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';

/// The user's own normal for one sleep stage: the newest
/// [SleepIntelligenceParams.baselineNights] nights before [beforeIso] that
/// have [minutesOf], or null with fewer than
/// [SleepIntelligenceParams.minBaselineNights]. A hand-entered night has no
/// stages, and [excludeDates] (tagged unwell or travel) stay out of what
/// "normal" is.
RobustBaseline? stageBaseline(
  List<NightFeatures> nights, {
  required String beforeIso,
  required double? Function(NightFeatures night) minutesOf,
  Set<String> excludeDates = const {},
}) {
  final earlier = [
    for (final n in nights)
      if (!n.isManual &&
          n.dateIso.compareTo(beforeIso) < 0 &&
          !excludeDates.contains(n.dateIso))
        n,
  ]..sort((a, b) => b.dateIso.compareTo(a.dateIso));

  final values = <double>[];
  for (final n in earlier) {
    if (values.length >= SleepIntelligenceParams.baselineNights) break;
    final minutes = minutesOf(n);
    if (minutes != null && minutes > 0) values.add(minutes);
  }
  if (values.length < SleepIntelligenceParams.minBaselineNights) return null;
  return RobustBaseline.of(values);
}
