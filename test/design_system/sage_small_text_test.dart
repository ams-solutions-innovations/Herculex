// Small text in Simplified · Sage must read (4.5:1) on what it sits on, by day
// and at night.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/data/analytics_repository.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/presentation/views/personal_records_view.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_calls_card.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_hero_card.dart';
import 'package:herculex/features/buddy/application/buddy_social_providers.dart';
import 'package:herculex/features/buddy/data/buddy_social_repository.dart';
import 'package:herculex/features/buddy/domain/gym_buddy_social.dart';
import 'package:herculex/features/buddy/presentation/gym_buddy_hub_view.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_subject_card.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_widgets.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';
import 'package:herculex/features/gamification/domain/fun_facts/fun_fact_generator.dart';
import 'package:herculex/features/gamification/domain/fun_facts/weight_equivalents.dart';
import 'package:herculex/features/hercul/application/hercul_providers.dart';
import 'package:herculex/features/hercul/domain/hercul_assessment.dart';
import 'package:herculex/features/hercul/domain/hercul_context.dart';
import 'package:herculex/features/labs/application/labs_providers.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';
import 'package:herculex/features/labs/presentation/labs_view.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/application/tdee_providers.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_email_page.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_intro_page.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/profile/presentation/profile_view.dart';
import 'package:herculex/features/programs/presentation/widgets/day_column_card.dart';
import 'package:herculex/features/steps/application/steps_providers.dart';
import 'package:herculex/features/steps/domain/step_record.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/micro_workouts_repository.dart';
import 'package:herculex/features/workouts/presentation/views/micro_workouts_view.dart';

import 'package:shared_preferences/shared_preferences.dart';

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
  // The share-a-record sheet reads this one, which otherwise opens the
  // database.
  userGymBuddyProfileProvider.overrideWithValue(
    _buddy('me', 'Aleks', isUser: true),
  ),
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

final _records = <Override>[
  allOneRmsProvider.overrideWith(
    (ref) async => const [
      OneRmProjection(
        exerciseId: 1,
        exerciseName: 'Deadlift',
        estimatedOneRmKg: 180,
      ),
      OneRmProjection(
        exerciseId: 2,
        exerciseName: 'Back Squat',
        estimatedOneRmKg: 160,
      ),
      OneRmProjection(
        exerciseId: 3,
        exerciseName: 'Bench Press',
        estimatedOneRmKg: 120,
      ),
      OneRmProjection(
        exerciseId: 4,
        exerciseName: 'Overhead Press',
        estimatedOneRmKg: 70,
      ),
    ],
  ),
];

/// The round mark behind a record's rank number, if it has one.
Finder _disc(String rank) => find.ancestor(
  of: find.text(rank),
  matching: find.byWidgetPredicate(
    (w) =>
        w is DecoratedBox &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).shape == BoxShape.circle,
  ),
);

/// A button's label colour and the fill behind it.
(Color, Color) _button(WidgetTester t, String label) {
  final fill = t
      .widget<Material>(
        find
            .ancestor(of: find.text(label), matching: find.byType(Material))
            .first,
      )
      .color!;
  final text = t.renderObject<RenderParagraph>(find.text(label));
  return (text.text.style!.color!, fill);
}

/// The fill behind the selected tab.
Color _tabFill(WidgetTester t, String label) {
  final box = t.widget<DecoratedBox>(
    find
        .ancestor(of: find.text(label), matching: find.byType(DecoratedBox))
        .first,
  );
  return (box.decoration as BoxDecoration).color!;
}

class _NoMeasurements extends Fake implements MeasurementsRepository {
  @override
  Stream<List<BodyMeasurementData>> watchAll() => Stream.value(const []);

  @override
  Future<void> syncOnStartup() async {}
}

final _trainingFinding = <Override>[
  herculInsightsReportProvider.overrideWith(
    (ref) async => HerculInsightsReport.build(
      context: HerculContext(now: DateTime(2026, 12, 25)),
      messages: const [],
    ),
  ),
  labsConsentProvider.overrideWithValue(
    const LabsConsent(enabled: true, categories: {LabsCategory.training}),
  ),
  labsSnapshotProvider.overrideWith(
    (ref, days) async => LabsSnapshot(
      period: LabsPeriod(DateTime(2026, 12), DateTime(2026, 12, 25)),
      generatedAt: DateTime(2026, 12, 25),
      findings: const [
        LabsFinding(
          id: 'a',
          category: LabsCategory.training,
          title: 'Three days a week suited you',
          detail: '',
          support: '',
          points: [],
          coverage: 1,
          delta: 1,
        ),
      ],
    ),
  ),
];

void main() {
  testWidgets('standard keeps its orange tabs and buttons', (t) async {
    final orange = paletteOf(
      HxDesign.standard,
      Brightness.light,
    ).domainTraining;
    Future<void> screen(Widget view, List<Override> overrides) => pumpCard(
      t,
      view,
      design: HxDesign.standard,
      overrides: overrides,
      size: const Size(600, 1400),
      width: 600,
      height: 1400,
    );

    await screen(const GymBuddyHubView(), _hub);
    expect(_tabFill(t, 'Comparison'), orange);
    await t.tap(find.text('Friends'));
    await t.pumpAndSettle();
    expect(_button(t, 'Train').$2, orange);

    await screen(const MicroWorkoutsView(), _miniView);
    expect(_tabFill(t, 'Today'), orange);
    expect(_button(t, 'New Mini Workout').$2, orange);
  });

  testWidgets('standard record ranks are unchanged', (t) async {
    await pumpCard(
      t,
      const PersonalRecordsView(),
      design: HxDesign.standard,
      overrides: _records,
      size: const Size(600, 1400),
      width: 600,
      height: 1400,
    );

    expect(
      t.widget<Text>(find.text('1')).style!.color,
      paletteOf(HxDesign.standard, Brightness.light).domainTraining,
    );
    expect(_disc('1'), findsNothing);
  });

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
        expect(dimTexts(t, view, hx.background), isEmpty, reason: tab);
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

    testWidgets('the button labels on orange read, $b', (t) async {
      void reads(String label) {
        final (ink, fill) = _button(t, label);
        expect(contrastOf(ink, fill), greaterThanOrEqualTo(4.5), reason: label);
      }

      Future<void> tap(String label) async {
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }

      Future<void> closeSheet() async {
        Navigator.of(t.element(find.byType(BottomSheet))).pop();
        await t.pumpAndSettle();
      }

      await screen(t, const GymBuddyHubView(), _hub);
      await tap('Friends');
      reads('Train');
      await tap('Comparison');
      await tap('Add Exercise');
      reads('Add to Comparison');
      await closeSheet();
      await tap('PR Activity');
      await tap('Share PR');
      reads('Publish Record');

      await screen(t, const MicroWorkoutsView(), _miniView);
      reads('New Mini Workout');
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

    testWidgets('record ranks read and the top three keep a mark, $b', (
      t,
    ) async {
      await screen(t, const PersonalRecordsView(), _records);

      expect(
        dimTexts(t, find.byType(PersonalRecordsView), hx.background),
        isEmpty,
      );
      for (final rank in ['1', '2', '3']) {
        final disc = t.widget<DecoratedBox>(_disc(rank)).decoration;
        expect(
          (disc as BoxDecoration).color,
          hx.domainTraining.withValues(alpha: 0.18),
        );
      }
      expect(_disc('4'), findsNothing);
    });

    testWidgets('a vacation on an empty day reads, $b', (t) async {
      await pumpCard(
        t,
        DayColumnCard(
          date: DateTime(2026, 12, 25),
          rows: const [],
          onOpenDay: (_) {},
          onOpenSession: (_) {},
          event: const ExternalEventData(
            id: 1,
            dateFromIso: '2026-12-25',
            dateToIso: '2026-12-26',
            type: 'vacation',
          ),
        ),
        brightness: b,
        overrides: [
          clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 25))),
        ],
      );

      expect(find.text('Vacation'), findsOneWidget);
      expect(dimTexts(t, find.byType(DayColumnCard), hx.background), isEmpty);
    });

    void readsOn(WidgetTester t, String label, Color paper) {
      final color = t.widget<Text>(find.text(label).first).style!.color!;
      expect(
        contrastOf(color, paper),
        greaterThanOrEqualTo(4.5),
        reason: label,
      );
    }

    testWidgets('the home mini workout card reads, $b', (t) async {
      await pumpCard(
        t,
        const MiniWorkoutsCard(),
        brightness: b,
        overrides: _miniView,
      );
      final tile = (b == Brightness.dark ? HxBlocks.night : HxBlocks.day);

      expect(find.text('+1'), findsOneWidget);
      expect(
        dimTexts(t, find.byType(MiniWorkoutsCard), tile.training),
        isEmpty,
      );
    });

    testWidgets('the sign-up labels read, $b', (t) async {
      await screen(
        t,
        OnboardingIntroPage(index: 0, onNext: () {}, onSkipIntro: () {}),
        const [],
      );
      readsOn(t, 'TRAINING', hx.background);

      final email = TextEditingController();
      final password = TextEditingController();
      addTearDown(email.dispose);
      addTearDown(password.dispose);
      await screen(
        t,
        OnboardingEmailPage(
          register: false,
          busy: false,
          emailCtrl: email,
          passwordCtrl: password,
          onBack: () {},
          onSubmit: () {},
          onToggleMode: () {},
          onForgotPassword: () {},
          onApple: () {},
          onGoogle: () {},
        ),
        const [],
      );
      readsOn(t, 'Returning member', hx.background);
    });

    testWidgets('a training finding in Labs reads, $b', (t) async {
      await screen(t, const LabsView(), _trainingFinding);
      readsOn(t, 'TRAINING CONFIGURATION', hx.surfaceContainerLowest);
    });

    testWidgets('the profile fun fact label reads, $b', (t) async {
      t.view.physicalSize = const Size(1080, 4800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authSessionProvider.overrideWith((ref) => Stream.value(null)),
          syncStateProvider.overrideWith(
            (ref) => Stream.value(const SyncState(phase: SyncPhase.disabled)),
          ),
          measurementsRepositoryProvider.overrideWithValue(_NoMeasurements()),
          activePhysiqueGoalProvider.overrideWith((ref) => Stream.value(null)),
          dreamPhysiqueSummaryProvider.overrideWith(
            (ref) => Stream.value(null),
          ),
          latestTdeeEstimateProvider.overrideWith((ref) => Stream.value(null)),
          levelProgressProvider.overrideWith((ref) => const Stream.empty()),
          funFactProvider.overrideWith(
            (ref) async => const FunFact(
              kind: FunFactKind.todayHeaviestSet,
              kg: 140,
              comparison: WeightComparison(
                WeightEquivalent('a giant panda', 'giant pandas', 100),
                1.4,
              ),
            ),
          ),
          effectiveTargetsProvider.overrideWith((ref, _) async => null),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(localProfileRepositoryProvider)
          .save(
            const Profile(
              goal: FitnessGoal.maintenance,
              activityLevel: ActivityLevel.lightlyActive,
              weightKg: 80,
            ),
          );
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.buildTheme(
              b,
              AppColorTheme.classicBlue,
              HxDesign.sage,
            ),
            home: const ProfileView(),
          ),
        ),
      );
      await t.pumpAndSettle();

      // The card washes itself with its own orange.
      readsOn(
        t,
        'FUN FACT',
        Color.alphaBlend(
          hx.domainTraining.withValues(alpha: hx.isDark ? 0.16 : 0.12),
          hx.surfaceContainerLowest,
        ),
      );

      await t.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('the steps value reads on its tile, $b', (t) async {
      await pumpCard(
        t,
        const StepsDashboardCard(),
        brightness: b,
        overrides: [
          todayStepsProvider.overrideWith(
            (ref) => Stream.value(
              const StepRecord(
                dateIso: '2026-12-25',
                stepCount: 6420,
                goal: 9000,
                distanceKm: 4,
                activeKcal: 200,
                activeMinutes: 40,
              ),
            ),
          ),
          stepGoalProvider.overrideWith((ref) => 9000),
        ],
      );
      final tile = (b == Brightness.dark ? HxBlocks.night : HxBlocks.day).body;

      expect(find.text('6,420'), findsOneWidget);
      expect(dimTexts(t, find.byType(StepsDashboardCard), tile), isEmpty);
    });

    testWidgets('the mini workouts screen reads, $b', (t) async {
      await screen(t, const MicroWorkoutsView(), _miniView);

      expect(
        dimTexts(t, find.byType(MicroWorkoutsView), hx.background),
        isEmpty,
      );
    });
  }
}
