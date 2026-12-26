import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_progress_ring.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/micro_workouts_view.dart';

import '../../support/card_harness.dart';
import '../../support/fake_clock.dart';

class _NoRepo extends Fake implements MicroWorkoutsRepository {}

/// The day's ring used to be a 36 pt circle behind the text, so "100%" lay on
/// the stroke and could not be read.
void main() {
  final done = MicroWorkoutStatus(
    MicroWorkoutData(
      id: 1,
      name: '20 Push-ups',
      exerciseId: 1,
      targetReps: 20,
      timesPerDay: 3,
      active: true,
      createdAt: DateTime(2026, 12),
    ),
    3,
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets('"100%" stays inside the ring at text size $scale', (t) async {
      await pumpCard(
        t,
        const MicroWorkoutsView(),
        overrides: [
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 25))),
          microWorkoutsRepositoryProvider.overrideWith((ref) => _NoRepo()),
          microWorkoutsTodayProvider.overrideWith((r) => Stream.value([done])),
          microWorkoutsAllProvider.overrideWith((r) => Stream.value([done])),
          microWorkoutsWeeklyStatsProvider.overrideWith(
            (ref) => Stream.value(
              const MicroWorkoutWeeklyStats(
                dailySets: {},
                totalRepsWeek: 0,
                streakDays: 0,
              ),
            ),
          ),
          microWorkoutsTodayLogsProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
        ],
        size: const Size(800, 1600),
        width: 800,
        height: 1600,
        textScale: scale,
      );
      // Past the ring's sweep; the screen itself never settles.
      await t.pump(const Duration(seconds: 2));

      final text = find.text('100%').first;
      final ringFinder = find.ancestor(
        of: text,
        matching: find.byType(HxProgressRing),
      );
      final ring = t.widget<HxProgressRing>(ringFinder);
      final hole = t.getRect(ringFinder).deflate(ring.strokeWidth);
      final label = t.getRect(text);

      // Every corner of the text is within the hole, not on the stroke.
      for (final corner in [
        label.topLeft,
        label.topRight,
        label.bottomLeft,
        label.bottomRight,
      ]) {
        expect(
          (corner - hole.center).distance,
          lessThan(hole.width / 2),
          reason: '$corner lies on the ring',
        );
      }
    });
  }
}
