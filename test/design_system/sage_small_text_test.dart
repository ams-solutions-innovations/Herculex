// Small text in Simplified · Sage must read (4.5:1) on what it sits on, by day
// and at night.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_calls_card.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_hero_card.dart';
import 'package:herculex/features/buddy/application/buddy_social_providers.dart';
import 'package:herculex/features/buddy/data/buddy_social_repository.dart';
import 'package:herculex/features/buddy/domain/gym_buddy_social.dart';
import 'package:herculex/features/buddy/presentation/gym_buddy_hub_view.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_subject_card.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/micro_workouts_view.dart';

import '../support/card_harness.dart';
import '../support/fake_clock.dart';

GymBuddyProfile _buddy(String id, String name, {bool isUser = false}) =>
    GymBuddyProfile(
      id: id,
      name: name,
      levelTitle: 'Novice I',
      levelNumber: 1,
      goalPhase: 'Cut',
      currentWeightKg: 80,
      targetWeightKg: 75,
      goalProgressPercent: 0.5,
      benchmarkLifts: const {'bench': 100, 'squat': 120, 'deadlift': 140},
      lastWorkout: 'Today',
      isUser: isUser,
    );

final _hub = <Override>[
  allBuddiesWithUserProvider.overrideWithValue([
    _buddy('me', 'Aleks', isUser: true),
    _buddy('b1', 'Martin'),
  ]),
  buddyPrFeedProvider.overrideWith(
    (ref) => Stream.value([
      BuddyPrActivity(
        id: 'p1',
        buddyId: 'b1',
        buddyName: 'Martin',
        exerciseName: 'Bench Press',
        weightKg: 110,
        improvementKg: 2.5,
        achievedAt: DateTime(2026, 12, 20),
      ),
    ]),
  ),
  comparisonExercisesProvider.overrideWith(
    (ref) => Stream.value(BuddySocialRepository.defaultComparisonExercises),
  ),
];

const _hubTabs = ['Comparison', 'Friends', 'PR Activity'];

class _NoMiniRepo extends Fake implements MicroWorkoutsRepository {}

final _mini = MicroWorkoutStatus(
  MicroWorkoutData(
    id: 1,
    name: '20 Push-ups',
    exerciseId: 1,
    targetReps: 20,
    timesPerDay: 3,
    active: true,
    createdAt: DateTime(2026, 12),
  ),
  1,
);

final _miniView = <Override>[
  clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 25, 12))),
  microWorkoutsRepositoryProvider.overrideWith((ref) => _NoMiniRepo()),
  microWorkoutsTodayProvider.overrideWith((ref) => Stream.value([_mini])),
  microWorkoutsAllProvider.overrideWith((ref) => Stream.value([_mini])),
  microWorkoutsWeeklyStatsProvider.overrideWith(
    (ref) => Stream.value(
      const MicroWorkoutWeeklyStats(
        dailySets: {},
        totalRepsWeek: 0,
        streakDays: 0,
      ),
    ),
  ),
  microWorkoutsTodayLogsProvider.overrideWith((ref) => Stream.value(const [])),
];

const _miniTabs = ['Today', 'All Habits', "Today's Log"];

const _trainingCall = CoachItem(
  id: 't',
  domain: CoachDomain.training,
  kind: CoachKind.tip,
  priority: 80,
  certainty: CoachCertainty.measured,
  headline: 'Swap legs for upper body',
  body: 'Legs are still tired.',
  cooldownKey: 't',
);

void main() {
  for (final b in Brightness.values) {
    final hx = paletteOf(HxDesign.sage, b);

    Future<void> screen(
      WidgetTester t,
      Widget view,
      List<Override> overrides,
    ) => pumpCard(
      t,
      view,
      overrides: overrides,
      brightness: b,
      // Wide on purpose: button labels draw in the test font, which is twice
      // as wide as a phone's, and these tests are about colour.
      size: const Size(600, 1400),
      width: 600,
      height: 1400,
    );

    testWidgets('the gym buddy tabs read, $b', (t) async {
      await screen(t, const GymBuddyHubView(), _hub);
      final view = find.byType(GymBuddyHubView);

      for (final tab in _hubTabs) {
        await t.tap(find.text(tab));
        await t.pumpAndSettle();
        expect(
          dimTexts(t, view, hx.background, skip: {..._hubTabs}),
          isEmpty,
          reason: tab,
        );
      }
    });

    testWidgets('the friend stats sheet reads, $b', (t) async {
      await screen(t, const GymBuddyHubView(), _hub);
      await t.tap(find.text('Friends'));
      await t.pumpAndSettle();
      await t.tap(find.text('Stats'));
      await t.pumpAndSettle();

      final sheet = find.byType(BottomSheet);
      expect(
        dimTexts(t, sheet, Theme.of(t.element(sheet)).colorScheme.surface),
        isEmpty,
      );
    });

    testWidgets('the coach training labels read, $b', (t) async {
      await pumpCard(
        t,
        const CoachSubjectCard(item: _trainingCall),
        brightness: b,
      );
      expect(
        dimTexts(t, find.byType(CoachSubjectCard), hx.background),
        isEmpty,
      );

      await pumpCard(
        t,
        const BriefCallsList(calls: [_trainingCall]),
        brightness: b,
      );
      expect(dimTexts(t, find.byType(BriefCallsList), hx.background), isEmpty);

      await pumpCard(
        t,
        const BriefHeroCard(
          subject: BriefSubject(
            kind: SubjectKind.recovery,
            summary: 'Legs are at 40%.',
            headline: 'Go easy on legs today.',
          ),
          cards: 0,
        ),
        brightness: b,
      );
      expect(dimTexts(t, find.byType(BriefHeroCard), hx.background), isEmpty);
    });

    testWidgets('the mini workouts screen reads, $b', (t) async {
      await screen(t, const MicroWorkoutsView(), _miniView);

      expect(
        dimTexts(
          t,
          find.byType(MicroWorkoutsView),
          hx.background,
          skip: {..._miniTabs},
        ),
        isEmpty,
      );
    });
  }
}
