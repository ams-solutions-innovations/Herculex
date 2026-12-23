// Sage says nothing about a link until the sessions behind it cover two weeks.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/biometric_correlations.dart';
import 'package:herculex/features/analytics/domain/training_snapshot.dart';
import 'package:herculex/features/analytics/presentation/views/insights_trends_view.dart';
import 'package:herculex/features/sleep/domain/sleep_lifting_correlation.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_lifting_correlation_chart.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/card_harness.dart';
import '../../support/fake_clock.dart';
import 'daily_brief/brief_fixtures.dart';

const _sleepWait = 'Shown after 2 weeks of sessions with sleep and RPE.';
const _hrWait = 'Shown after 2 weeks of sessions with resting heart rate.';

final _start = DateTime(2026, 10, 1, 10);

/// One session [daysIn] days after [_start].
ResolvedSet _set(int id, int daysIn) {
  final at = _start.add(Duration(days: daysIn));
  return ResolvedSet(
    session: WorkoutSessionData(id: id, startedAt: at),
    workoutExercise: WorkoutExerciseData(
      id: id,
      sessionId: id,
      exerciseId: 1,
      orderIndex: 0,
      plannedAllowsAdvancedTechniques: false,
    ),
    exercise: const ExerciseCatalogData(
      id: 1,
      name: 'Bench Press',
      primaryMuscle: 'Chest',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'push',
      plane: 'horizontal',
      defaultRestSeconds: 120,
      isCustom: false,
      category: 'strength',
      modality: 'barbell',
      cnsScore: 5,
      recoveryImpact: 3,
      loggingMetric: 'weight_reps',
      supportsWeightedBodyweight: false,
      isReviewed: true,
    ),
    set: SetEntryData(
      id: id,
      workoutExerciseId: id,
      setIndex: 0,
      weightKg: 100,
      reps: 8,
      rpeX10: 70 + id * 5,
      isWarmup: false,
      isCompleted: true,
      completedAt: at,
      setType: 'standard',
    ),
    setType: SetType.fromId('standard'),
    bands: const [],
    accessoryNames: const [],
    forearmMultiplier: 1,
  );
}

List<DateTime> _dates(List<int> daysIn) => [
  for (final d in daysIn) _start.add(Duration(days: d)),
];

HealthSampleData _sample(int id, int daysIn, String kind, double value) {
  final at = _start.add(Duration(days: daysIn));
  final iso =
      '${at.year}-${at.month.toString().padLeft(2, '0')}'
      '-${at.day.toString().padLeft(2, '0')}';
  return HealthSampleData(id: id, dateIso: iso, kind: kind, value: value);
}

/// Sessions spread evenly over [span] days.
List<DateTime> _over(int span) => [
  for (var i = 0; i <= 6; i++) _start.add(Duration(days: span * i ~/ 6)),
];

BiometricCorrelationResult _resultOn(List<DateTime> days) =>
    BiometricCorrelationResult(
      points: [
        for (var i = 0; i < days.length; i++)
          CorrelationPoint(6 + i * 0.3, 9 - i * 0.3),
      ],
      r2: 0.9,
      sampleSize: days.length,
      days: days,
    );

SleepLiftingCorrelation _sleepOn(List<DateTime> days) =>
    SleepLiftingCorrelation(
      sleepVsRpePoints: _resultOn(days).points,
      r2Rpe: 0.9,
      sleepVsTonnagePoints: const [],
      r2Tonnage: 0,
      rpeInsight: 'Strong inverse correlation (R² = 0.90).',
      tonnageInsight: '',
      days: days,
    );

Future<T> _never<T>() => Completer<T>().future;

Future<void> _pumpNumbers(
  WidgetTester t,
  HxDesign design, {
  required int span,
  List<DateTime>? days,
}) async {
  t.view.physicalSize = const Size(390, 6000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.runAsync(loadAppFonts);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final old = AppColors.design;
  AppColors.design = design;
  addTearDown(() => AppColors.design = old);
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        clockProvider.overrideWithValue(FakeClock(now)),
        dailyBriefInputsProvider.overrideWith((ref) async => fullDay()),
        sharedPreferencesProvider.overrideWithValue(prefs),
        insightsWeekSummaryProvider.overrideWith((ref) => _never()),
        recoveryV3Provider.overrideWith((ref) => _never()),
        recoveryWarningsProvider.overrideWith((ref) => _never()),
        cnsTrendsProvider.overrideWith((ref) => _never()),
        topOneRmsProvider.overrideWith((ref) => _never()),
        weeklyTonnageProvider.overrideWith((ref) => _never()),
        pushPullBalanceProvider.overrideWith((ref) => _never()),
        sleepVsRpeProvider.overrideWith(
          (ref) async => _resultOn(days ?? _over(span)),
        ),
        hrVsTonnageProvider.overrideWith(
          (ref) async => _resultOn(days ?? _over(span)),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.light,
          AppColorTheme.classicBlue,
          design,
        ),
        themeAnimationDuration: Duration.zero,
        home: const InsightsTrendsView(),
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

void main() {
  group('the dates behind the points', () {
    // Listed newest first: the dates must not depend on the order.
    final sets = [_set(3, 20), _set(1, 0), _set(2, 5)];

    test('sleep against RPE and resting heart rate against tonnage', () {
      final rpe = BiometricCorrelations.sleepVsRpe(
        healthSamples: [
          for (final (i, d) in const [0, 5, 20].indexed)
            _sample(i, d, 'sleep_hours', 7),
        ],
        resolvedSets: sets,
      );
      expect(rpe.days, _dates([0, 5, 20]));

      // Only the sessions with a reading count.
      final hr = BiometricCorrelations.restingHrVsTonnage(
        healthSamples: [
          _sample(1, 0, 'resting_hr', 55),
          _sample(2, 5, 'resting_hr', 57),
        ],
        resolvedSets: sets,
      );
      expect(hr.days, _dates([0, 5]));
    });

    test('sleep and lifting', () {
      final both = SleepLiftingCorrelation.compute(
        healthSamples: [
          _sample(1, 0, 'sleep_hours', 7),
          _sample(2, 20, 'sleep_hours', 8),
        ],
        resolvedSets: sets,
      );
      expect(both.days, _dates([0, 20]));

      expect(SleepLiftingCorrelation.empty().days, isEmpty);
    });
  });

  testWidgets('sage: under two weeks the dots stay and nothing is claimed', (
    t,
  ) async {
    await _pumpNumbers(t, HxDesign.sage, span: 4);

    expect(find.text(_sleepWait), findsOneWidget);
    expect(find.text(_hrWait), findsOneWidget);
    expect(find.textContaining('R² FIT'), findsNothing);
    expect(find.textContaining('correlation detected'), findsNothing);
    expect(find.text('Early pattern'), findsNothing);
  });

  testWidgets('sage: from two weeks it says early pattern', (t) async {
    await _pumpNumbers(t, HxDesign.sage, span: 20);

    expect(find.text(_sleepWait), findsNothing);
    expect(find.textContaining('R² FIT'), findsNWidgets(2));
    expect(find.text('Early pattern'), findsNWidgets(2));
  });

  testWidgets('sage: from six weeks no badge', (t) async {
    await _pumpNumbers(t, HxDesign.sage, span: 42);

    expect(find.textContaining('R² FIT'), findsNWidgets(2));
    expect(find.text('Early pattern'), findsNothing);
  });

  testWidgets('standard reads as before on three sessions', (t) async {
    await _pumpNumbers(t, HxDesign.standard, span: 4);

    expect(find.textContaining('R² FIT'), findsNWidgets(2));
    expect(find.text(_sleepWait), findsNothing);
    expect(find.text(_hrWait), findsNothing);
    expect(find.text('Early pattern'), findsNothing);
  });

  for (final (design, radius) in [
    (HxDesign.sage, HxLook.sage.cardRadius),
    (HxDesign.standard, 20.0),
  ]) {
    testWidgets('$design: the link cards have radius $radius', (t) async {
      await _pumpNumbers(t, design, span: 20);

      for (final title in ['Sleep vs. Gym RPE', 'Resting HR vs. Tonnage']) {
        final card = t.widget<Container>(
          find
              .ancestor(
                of: find.text(title),
                matching: find.byWidgetPredicate(
                  (w) => w is Container && w.decoration != null,
                ),
              )
              .first,
        );
        expect(
          (card.decoration! as BoxDecoration).borderRadius,
          BorderRadius.circular(radius),
          reason: title,
        );
      }
    });
  }

  testWidgets('sage: one old session and two recent ones is not solid', (
    t,
  ) async {
    await _pumpNumbers(t, HxDesign.sage, span: 0, days: _dates([0, 58, 60]));

    expect(find.text('Early pattern'), findsNWidgets(2));
  });

  testWidgets('sage: two sessions are no link', (t) async {
    await _pumpNumbers(t, HxDesign.sage, span: 0, days: _dates([0, 20]));

    expect(find.text(_sleepWait), findsOneWidget);
    expect(find.text(_hrWait), findsOneWidget);
    expect(find.textContaining('R² FIT'), findsNothing);
  });

  group('the sleep page chart', () {
    Future<void> pump(WidgetTester t, HxDesign design, int span) => pumpCard(
      t,
      SleepLiftingCorrelationChart(correlation: _sleepOn(_over(span))),
      design: design,
    );

    testWidgets('sage holds back under two weeks', (t) async {
      await pump(t, HxDesign.sage, 4);

      expect(find.text(_sleepWait), findsOneWidget);
      expect(find.textContaining('R²'), findsNothing);
    });

    testWidgets('sage says early pattern, then nothing extra', (t) async {
      await pump(t, HxDesign.sage, 20);
      expect(find.text('Early pattern'), findsOneWidget);
      expect(find.textContaining('R² FIT'), findsOneWidget);

      await pump(t, HxDesign.sage, 42);
      expect(find.text('Early pattern'), findsNothing);
      expect(find.textContaining('R² FIT'), findsOneWidget);
    });

    testWidgets('standard reads as before', (t) async {
      await pump(t, HxDesign.standard, 4);

      expect(find.textContaining('R² FIT'), findsOneWidget);
      expect(find.text(_sleepWait), findsNothing);
    });
  });
}
