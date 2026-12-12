import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/features/hercul/domain/hercul_context.dart';
import 'package:intl/intl.dart';

/// How much data stands behind the numbers in a [HerculContext].
class HerculDataDepth {
  /// Complete days with food logged, of the last 7 and the last 14.
  final int nutritionDays7d;
  final int nutritionDays14d;

  /// Nights with a sleep total, of the last 7.
  final int sleepNights7d;

  /// `yyyy-MM-dd` of every bodyweight entry.
  final List<String> weighInDates;

  final DateTime? firstSessionAt;

  const HerculDataDepth({
    required this.nutritionDays7d,
    required this.nutritionDays14d,
    required this.sleepNights7d,
    required this.weighInDates,
    required this.firstSessionAt,
  });
}

/// Takes out of a context every number built from too little data, so no rule
/// and no status speaks from it, and records why.
abstract final class HerculDataGuards {
  /// Weekly counts say nothing until most of the week has happened.
  static const firstWeekday = DateTime.thursday;

  static const minNutritionDays7d = 4;
  static const minNutritionDays14d = 7;
  static const minSleepNights = 4;
  static const minTrendDays = 14;

  /// Weigh-ins needed inside a window of 7 days or more; a shorter window
  /// needs one.
  static const minTrendWeighIns = 3;

  static const _weekly = [
    HerculSignals.weeklySets,
    HerculSignals.weeklyTonnageKg,
    HerculSignals.pushPct,
    HerculSignals.pullPct,
    HerculSignals.sessionsThisWeek,
  ];

  static HerculContext apply(HerculContext context, HerculDataDepth depth) {
    final withheld = <String, String>{...context.withheld};

    void needs(int have, int need, String unit, List<String> signals) {
      if (have >= need) return;
      for (final signal in signals) {
        withheld[signal] = '$have of $need $unit';
      }
    }

    if (context.now.weekday < firstWeekday) {
      for (final signal in _weekly) {
        withheld[signal] = 'the week counts from Thursday';
      }
    }
    needs(depth.nutritionDays7d, minNutritionDays7d, 'logged days', [
      HerculSignals.proteinPct7d,
      HerculSignals.kcalPct7d,
    ]);
    needs(depth.nutritionDays14d, minNutritionDays14d, 'logged days', [
      HerculSignals.kcalPct14d,
    ]);
    needs(depth.sleepNights7d, minSleepNights, 'nights', [
      HerculSignals.sleepAvg7dHours,
    ]);
    final first = depth.firstSessionAt;
    needs(
      first == null ? 0 : first.calendarDaysUntil(context.now),
      minTrendDays,
      'days of training history',
      [HerculSignals.sessionsPerWeek4w, HerculSignals.tonnageDeltaPct7d],
    );

    final weight = context.series[HerculSignals.weightDeltaKg];
    for (final window in weight?.keys ?? const <String>[]) {
      final days = int.parse(window);
      final start = DateFormat('yyyy-MM-dd').format(context.now.addDays(-days));
      final inside = depth.weighInDates
          .where((d) => d.compareTo(start) > 0)
          .length;
      final need = days <= 3 ? 1 : minTrendWeighIns;
      needs(inside, need, 'weigh-ins in the last $days days', [
        '${HerculSignals.weightDeltaKg}:$window',
      ]);
    }

    final series = <String, SignalSeries>{};
    for (final entry in context.series.entries) {
      if (withheld.containsKey(entry.key)) continue;
      final kept = {
        for (final value in entry.value.entries)
          if (!withheld.containsKey('${entry.key}:${value.key}'))
            value.key: value.value,
      };
      if (kept.isNotEmpty) series[entry.key] = kept;
    }

    return context.copyWith(
      scalars: {
        for (final entry in context.scalars.entries)
          if (!withheld.containsKey(entry.key)) entry.key: entry.value,
      },
      series: series,
      withheld: withheld,
    );
  }
}
