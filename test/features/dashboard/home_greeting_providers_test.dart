import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/cns_trends.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/application/home_greeting_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/workouts/data/scheduled_workout_service.dart';

import '../../support/fake_clock.dart';
import '../../support/home_fixtures.dart';

Future<void> settle(ProviderContainer c) async {
  c.listen(homeGreetingProvider, (_, _) {});
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  final now = DateTime(2026, 12, 19, 7, 24);

  test('uses first name, sleep, readiness and the planned workout', () async {
    final c = container(now: now, overrides: morning());
    await settle(c);
    final g = c.read(homeGreetingProvider);
    expect(g.headline, 'Good morning, Aleks.');
    expect(g.sentence, 'Slept 7h 30, and Legs is on.');
    expect(g.chip, 'Readiness 86');
  });

  test('a failing or loading source is treated as no data', () async {
    final c = container(
      now: now,
      overrides: [
        cnsTrendsProvider.overrideWith((ref) async => throw StateError('x')),
        todaySleepProvider.overrideWith(
          (ref) => StreamController<SleepRecord?>().stream,
        ),
        todaysScheduledWorkoutsProvider.overrideWith(
          (ref) => Stream<List<TodaysScheduledWorkout>>.error('boom'),
        ),
        profileProvider.overrideWith((ref) => Stream<Profile?>.value(null)),
      ],
    );
    await settle(c);
    final g = c.read(homeGreetingProvider);
    expect(g.headline, 'Rest day, well earned.');
    expect(g.sentence, 'Walk, eat, sleep.');
    expect(g.chip, isNull);
  });

  test(
    'a new account with no training history has no readiness figure',
    () async {
      const empty = CnsTrendsResult(
        daily: [],
        currentLoad: 0,
        deloadSuggested: false,
        acuteWeeklyLoad: 0,
        chronicWeeklyLoad: 0,
      );
      final c = container(
        now: now,
        overrides: [
          ...morning(),
          cnsTrendsProvider.overrideWith((ref) async => empty),
        ],
      );
      await settle(c);
      expect(c.read(homeGreetingProvider).chip, isNull);
      expect(c.read(homeGreetingProvider).pose, isNull);
    },
  );

  test('a finished workout is not planned', () async {
    final c = container(
      now: now,
      overrides: morning(
        workouts: [workout('Legs', status: ScheduleStatus.done)],
      ),
    );
    await settle(c);
    final g = c.read(homeGreetingProvider);
    expect(g.headline, 'Rest day, well earned.');
    expect(g.actionLabel, 'See recovery');
  });

  group('protein left', () {
    List<Override> lunch(double eaten) => [
      ...morning(),
      remainingCaloriesProvider.overrideWith(
        (ref) => const RemainingCalories(goal: 2000, food: 840, exercise: 0),
      ),
      effectiveTargetsProvider.overrideWith(
        (ref, date) async => const MacroTargets(
          kcal: 2000,
          proteinG: 160,
          carbsG: 200,
          fatG: 60,
        ),
      ),
      dailyTotalsProvider.overrideWith(
        (ref, date) => Stream.value(DailyTotals(kcal: 840, proteinG: eaten)),
      ),
    ];

    test('is goal minus eaten', () async {
      final c = container(
        now: DateTime(2026, 12, 19, 12, 30),
        overrides: lunch(110),
      );
      await settle(c);
      final g = c.read(homeGreetingProvider);
      expect(g.sentence, '1,160 kcal left, and protein is the one to chase.');
      expect(g.chip, '50 g protein to go');
    });

    test('is never negative', () async {
      final c = container(
        now: DateTime(2026, 12, 19, 12, 30),
        overrides: lunch(200),
      );
      await settle(c);
      expect(c.read(homeGreetingProvider).chip, isNull);
    });
  });

  testWidgets('the card moves on with the clock', (t) async {
    final clock = FakeClock(DateTime(2026, 12, 19, 11, 59, 30));
    final c = container(clock: clock);
    c.listen(homeGreetingProvider, (_, _) {});
    // Let the stream sources deliver, so only the clock can change the card.
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(c.read(homeGreetingProvider).band, HomeBand.morning);

    clock.advance(const Duration(seconds: 45));
    await t.pump(const Duration(seconds: 60));
    expect(c.read(homeGreetingProvider).band, HomeBand.midday);
    expect(c.read(homeGreetingProvider).kicker, 'Saturday · 12:00');
    // The minute timer lives until its provider goes.
    c.dispose();
  });
}
