import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/domain/tdee_trend.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/physique/application/physique_schedule_provider.dart';

import '../../support/fake_clock.dart';

/// A goal without a start weight took the first weigh-in ever logged, so the
/// plan line began at 95 kg for a member who started it at 92.8.
void main() {
  final started = DateTime(2026, 12, 26, 22, 38);

  Future<double?> startKg(List<WeightLog> logs, {double? goalKg}) async {
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 26, 23))),
        physiqueGoalProvider(1).overrideWith(
          (ref) => Stream.value(
            PhysiqueGoalData(
              id: 1,
              status: 'active',
              source: 'legacy_import',
              targetAestheticStyle: '',
              timeframeRange: '',
              startWeightKg: goalKg,
              startedAt: DateTime(2026, 12, 24),
              roadmapAcceptedAt: started,
            ),
          ),
        ),
        physiqueRoadmapPhasesProvider(1).overrideWith(
          (ref) => Stream.value([
            PhysiqueRoadmapPhaseData(
              id: 1,
              goalId: 1,
              orderIndex: 0,
              phaseType: 'cut',
              plannedWeeks: 8,
              targetWeightKg: 90.5,
              tempoCapped: false,
              status: 'current',
              startedAt: started,
            ),
          ]),
        ),
        physiqueWeightLogsProvider.overrideWith((ref) => Stream.value(logs)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(physiqueRoadmapScheduleProvider(1), (_, _) {});
    await pumpEventQueue();
    return container.read(physiqueRoadmapScheduleProvider(1))?.startWeightKg;
  }

  test('is the weight on the day the roadmap started', () async {
    expect(
      await startKg([
        WeightLog(DateTime(2025, 3, 1), 95),
        WeightLog(DateTime(2026, 12, 20), 93.4),
        WeightLog(DateTime(2026, 12, 26), 92.8),
        WeightLog(DateTime(2026, 12, 27), 92.5),
      ]),
      92.8,
    );
  });

  test('is the first weigh-in after it when there is none before', () async {
    expect(await startKg([WeightLog(DateTime(2026, 12, 27), 92.5)]), 92.5);
    expect(await startKg(const []), isNull);
  });

  test('is the goal\'s own when it has one', () async {
    expect(
      await startKg([WeightLog(DateTime(2026, 12, 26), 92.8)], goalKg: 94),
      94,
    );
  });
}
