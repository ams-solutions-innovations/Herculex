import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/alcohol_day_summary.dart';

/// What the food log of [date] says about alcohol, with the calorie goal the
/// coach line measures it against. Follows the log: add a beer and it moves.
final alcoholDayProvider = FutureProvider.autoDispose
    .family<AlcoholDaySummary, DateTime>((ref, date) async {
      final entries = await ref.watch(entriesForDateProvider(date).future);
      if (entries.isEmpty) return AlcoholDaySummary.none;
      final repo = ref.watch(nutritionRepositoryProvider);
      final candidates = <AlcoholCandidate>[];
      for (final e in entries) {
        final m = await repo.macrosForEntry(e);
        var name = e.snapshotName ?? '';
        if (name.isEmpty && e.foodId != null) {
          name = (await repo.foodById(e.foodId!))?.name ?? '';
        }
        candidates.add(
          AlcoholCandidate(
            name: name,
            kcal: m.kcal,
            proteinG: m.proteinG,
            carbsG: m.carbsG,
            fatG: m.fatG,
            microsJson: e.snapshotMicrosJson,
          ),
        );
      }
      final targets =
          ref.watch(effectiveTargetsProvider(date)).asData?.value ??
          ref.watch(baselineTargetsProvider);
      return AlcoholDaySummary.from(candidates, goalKcal: targets?.kcal);
    });
