import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';

/// Sleep debt over the last two weeks, with a quick decay so one long night
/// helps but a week of short ones is not forgiven at once.
class SleepDebtResult {
  const SleepDebtResult({
    required this.debtHours,
    required this.debtHoursWeekAgo,
    required this.series,
    required this.missingNights,
    this.freeDayAverageHours,
  });

  final double debtHours;
  final double debtHoursWeekAgo;

  /// Debt after each night of the window, oldest first.
  final List<({String dateIso, double debtHours})> series;

  /// Nights in the window with nothing recorded (they only decay the debt).
  final int missingNights;

  /// Mean sleep on Saturday and Sunday nights over four weeks, or null.
  final double? freeDayAverageHours;
}

/// `D = max(0, decay · D + need − slept)` per recorded night, `D = decay · D`
/// per missing one, over the [SleepIntelligenceParams.debtWindowNights]
/// calendar nights ending [asOfIso], starting from zero (spec §4).
SleepDebtResult computeSleepDebt(
  List<NightFeatures> nights, {
  required double needHours,
  required String asOfIso,
}) {
  final byDate = {
    for (final n in nights)
      if (n.dateIso.compareTo(asOfIso) <= 0) n.dateIso: n,
  };
  final series = _series(byDate, needHours, asOfIso);
  final weekAgo = _series(byDate, needHours, addIsoDays(asOfIso, -7));

  final from28 = addIsoDays(
    asOfIso,
    -(SleepIntelligenceParams.jetlagWindowNights - 1),
  );
  final free = [
    for (final n in byDate.values)
      if (n.dateIso.compareTo(from28) >= 0 && isFreeNight(n.dateIso))
        n.totalSleepMin / 60,
  ];

  return SleepDebtResult(
    debtHours: series.debts.last.debtHours,
    debtHoursWeekAgo: weekAgo.debts.last.debtHours,
    series: series.debts,
    missingNights: series.missing,
    freeDayAverageHours: free.length >= SleepIntelligenceParams.jetlagMinFree
        ? free.reduce((a, b) => a + b) / free.length
        : null,
  );
}

({List<({String dateIso, double debtHours})> debts, int missing}) _series(
  Map<String, NightFeatures> byDate,
  double needHours,
  String asOfIso,
) {
  final debts = <({String dateIso, double debtHours})>[];
  var debt = 0.0;
  var missing = 0;
  for (var i = SleepIntelligenceParams.debtWindowNights - 1; i >= 0; i--) {
    final iso = addIsoDays(asOfIso, -i);
    final night = byDate[iso];
    if (night == null) {
      missing++;
      debt *= SleepIntelligenceParams.debtDecay;
    } else {
      final next =
          SleepIntelligenceParams.debtDecay * debt +
          needHours -
          night.totalSleepMin / 60;
      debt = next < 0 ? 0 : next;
    }
    debts.add((dateIso: iso, debtHours: debt));
  }
  return (debts: debts, missing: missing);
}
