import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/application/daily_brief_actions.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/application/insight_notes_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/analytics/presentation/views/insights_story_view.dart';
import 'package:herculex/features/analytics/presentation/views/insights_trends_view.dart';
import 'package:herculex/features/analytics/presentation/views/insights_view.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_trend_rows.dart';
import 'package:herculex/features/analytics/presentation/widgets/insight_note_card.dart';
import 'package:herculex/features/analytics/presentation/widgets/trend_detail.dart';
import 'package:herculex/features/programs/domain/day_swap_planner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/card_harness.dart';
import '../../support/fake_clock.dart';
import 'daily_brief/brief_fixtures.dart';

/// A read that stays loading.
Future<T> _never<T>() => Completer<T>().future;

class _Actions implements DailyBriefActions {
  final swaps = <DaySwapPlan>[];

  @override
  Future<bool> applySwap(DaySwapPlan plan) async {
    swaps.add(plan);
    return true;
  }

  @override
  Future<bool> setBedtimeReminder(RemindBedtime action) async => true;
}

final _newAccount = DailyBriefInputs(
  now: now,
  training: const BriefTraining(),
  weight: const BriefWeight(),
);

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required List<Override> overrides,
  Size size = const Size(390, 3200),
  bool settle = true,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => home),
      for (final path in [AppRoutes.insightsStory, AppRoutes.insightsTrends])
        GoRoute(
          path: path,
          builder: (_, state) => Scaffold(body: Text('route ${state.uri}')),
        ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(
        theme: theme ?? AppTheme.darkTheme,
        routerConfig: router,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

List<Override> _brief(DailyBriefInputs inputs, [_Actions? actions]) => [
  clockProvider.overrideWithValue(FakeClock(now)),
  dailyBriefInputsProvider.overrideWith((ref) async => inputs),
  dailyBriefProvider.overrideWith((ref) async => composeDailyBrief(inputs)),
  if (actions != null) dailyBriefActionsProvider.overrideWithValue(actions),
];

const _linkLine = 'A link in your own data, not proof of cause.';

InsightNote _note(String id, String title, {Confidence? confidence}) =>
    InsightNote(
      id: id,
      area: InsightArea.training,
      title: title,
      sentence: 'A sentence about $title.',
      confidence: confidence ?? Confidence.early,
      evidence: '3 weeks, 6 entries',
      rows: const [(label: 'Now', value: '100 kg')],
    );

InsightNotes _notes({
  bool patterns = true,
  Confidence confidence = Confidence.early,
}) => (
  patterns: [if (patterns) _note('p', 'Sleep → Squat')],
  trends: {'lift-1': _note('t', 'Bench Press', confidence: confidence)},
);

/// The Insights page in Sage, over [notes].
Future<void> _pumpSage(
  WidgetTester tester, {
  required Future<InsightNotes> Function() notes,
  Size size = const Size(390, 4000),
  bool settle = true,
}) async {
  final (old, oldDesign) = (AppColors.brightness, AppColors.design);
  AppColors.brightness = Brightness.light;
  AppColors.design = HxDesign.sage;
  addTearDown(() {
    AppColors.brightness = old;
    AppColors.design = oldDesign;
  });
  await _pump(
    tester,
    const InsightsView(),
    overrides: [
      ..._brief(fullDay()),
      insightNotesProvider.overrideWith((ref) => notes()),
    ],
    size: size,
    settle: settle,
    theme: AppTheme.buildTheme(
      Brightness.light,
      AppColorTheme.classicBlue,
      HxDesign.sage,
    ),
  );
}

void main() {
  testWidgets('sage: a long measure name is not cut off', (tester) async {
    await tester.runAsync(loadAppFonts);
    await _pumpSage(
      tester,
      notes: () async => _notes(),
      size: const Size(360, 4000),
    );

    final label = tester.renderObject<RenderParagraph>(
      find.text('Resting heart rate'),
    );
    expect(label.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sage: wins, then patterns, then trends', (tester) async {
    await _pumpSage(tester, notes: () async => _notes());

    double top(Finder f) => tester.getTopLeft(f).dy;
    expect(top(find.text('Well done!')), lessThan(top(find.text('Patterns'))));
    expect(top(find.text('Patterns')), lessThan(top(find.text('Trends'))));
    expect(find.byType(InsightNoteCard), findsOneWidget);
    expect(find.byType(BriefTrendRows), findsNothing);
    expect(find.text('Early pattern'), findsWidgets);
  });

  testWidgets('sage: no patterns, no heading over nothing', (tester) async {
    await _pumpSage(tester, notes: () async => _notes(patterns: false));

    expect(find.text('Patterns'), findsNothing);
    expect(find.byType(InsightNoteCard), findsNothing);
    expect(find.text('Trends'), findsOneWidget);
  });

  testWidgets('sage: a trend card explains itself and opens its chart', (
    tester,
  ) async {
    await _pumpSage(tester, notes: () async => _notes(patterns: false));

    // Only the trend with a note can be asked about.
    expect(find.text('What does this mean?'), findsOneWidget);
    await tester.tap(find.text('What does this mean?'));
    await tester.pumpAndSettle();
    expect(find.text(_linkLine), findsOneWidget);

    await tester.tap(find.text('Open chart'));
    await tester.pumpAndSettle();
    expect(
      find.text('route ${AppPaths.insightsTrends('lift-1')}'),
      findsOneWidget,
    );
  });

  testWidgets('sage: tapping a trend card still opens its chart', (
    tester,
  ) async {
    await _pumpSage(tester, notes: () async => _notes());

    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();
    expect(
      find.text('route ${AppPaths.insightsTrends('lift-1')}'),
      findsOneWidget,
    );
  });

  testWidgets('sage: a trend under two weeks asks nothing', (tester) async {
    await _pumpSage(
      tester,
      notes: () async => _notes(patterns: false, confidence: Confidence.hidden),
    );

    expect(find.text('What does this mean?'), findsNothing);
    expect(find.text('Bench Press'), findsOneWidget);
  });

  testWidgets('sage: the page does not wait for the notes', (tester) async {
    await _pumpSage(tester, notes: _never, settle: false);

    expect(find.text('Trends'), findsOneWidget);
    expect(find.text('Bench Press'), findsOneWidget);
    expect(find.text('Patterns'), findsNothing);
  });

  testWidgets('sage: a narrow phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(loadAppFonts);
    await _pumpSage(
      tester,
      notes: () async => _notes(),
      size: const Size(360, 640),
    );
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await tester.pumpAndSettle();
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('standard keeps the four-week rows and no cards', (tester) async {
    await _pump(tester, const InsightsView(), overrides: _brief(fullDay()));

    expect(find.byType(BriefTrendRows), findsOneWidget);
    expect(find.byType(InsightNoteCard), findsNothing);
    expect(find.text('Patterns'), findsNothing);
  });

  testWidgets('a full day: subject, calls, outlook, wins, trends', (
    tester,
  ) async {
    await _pump(tester, const InsightsView(), overrides: _brief(fullDay()));

    expect(find.textContaining("TODAY'S SUBJECT"), findsOneWidget);
    expect(find.text("Today's call"), findsOneWidget);
    expect(find.textContaining('Three moves'), findsOneWidget);
    expect(find.text('Swap to upper day'), findsOneWidget);
    expect(find.text('If all three go well'), findsOneWidget);
    expect(find.text('Well done!'), findsOneWidget);
    expect(find.text('Trends'), findsOneWidget);
    expect(
      find.text('See the numbers · every chart, in one place →'),
      findsOneWidget,
    );
  });

  testWidgets('it fits a narrow phone', (tester) async {
    await _pump(
      tester,
      const InsightsView(),
      overrides: _brief(fullDay()),
      size: const Size(320, 640),
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2400));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a new account is told what to log, and nothing more', (
    tester,
  ) async {
    await _pump(tester, const InsightsView(), overrides: _brief(_newAccount));

    expect(find.text('Nothing to tell you yet'), findsOneWidget);
    expect(find.text("Today's call"), findsNothing);
    expect(find.text('Trends'), findsNothing);
    await tester.tap(
      find.text('See the numbers · every chart, in one place →'),
    );
    await tester.pumpAndSettle();
    expect(find.text('route ${AppRoutes.insightsTrends}'), findsOneWidget);
  });

  testWidgets('the swap lists every move and Cancel changes nothing', (
    tester,
  ) async {
    final actions = _Actions();
    await _pump(
      tester,
      const InsightsView(),
      overrides: _brief(fullDay(), actions),
    );
    await tester.tap(find.text('Swap to upper day'));
    await tester.pumpAndSettle();

    expect(find.text('Wed 16 Dec → Today'), findsOneWidget);
    expect(find.text('Today → Tomorrow'), findsOneWidget);
    expect(find.text('Tomorrow → Wed 16 Dec'), findsOneWidget);
    expect(find.text('No rest day is used.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(actions.swaps, isEmpty);

    await tester.tap(find.text('Swap to upper day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move sessions'));
    await tester.pumpAndSettle();
    expect(actions.swaps, [swap]);
  });

  testWidgets('a trend row opens that trend', (tester) async {
    await _pump(tester, const InsightsView(), overrides: _brief(fullDay()));

    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();

    expect(
      find.text('route ${AppPaths.insightsTrends('lift-1')}'),
      findsOneWidget,
    );
  });

  testWidgets('the story steps through its cards and ends with the moves', (
    tester,
  ) async {
    await _pump(
      tester,
      const InsightsStoryView(),
      overrides: _brief(fullDay()),
      size: const Size(390, 900),
    );

    expect(find.text("What's going on"), findsOneWidget);
    expect(find.text('1 / 4'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Do this today'), findsOneWidget);
    // One way out at the end, not two that do the same.
    expect(find.text('Read again'), findsNothing);
    expect(find.text('Back'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(InsightsStoryView), findsNothing);
  });

  testWidgets('See the numbers: one trend in detail, then every chart', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await _pump(
      tester,
      const InsightsTrendsView(trendKey: 'lift-1'),
      overrides: [
        ..._brief(fullDay()),
        sharedPreferencesProvider.overrideWithValue(prefs),
        // The moved cards are their own story; here they only need to exist.
        insightsWeekSummaryProvider.overrideWith((ref) => _never()),
        recoveryV3Provider.overrideWith((ref) => _never()),
        recoveryWarningsProvider.overrideWith((ref) => _never()),
        cnsTrendsProvider.overrideWith((ref) => _never()),
        topOneRmsProvider.overrideWith((ref) => _never()),
        weeklyTonnageProvider.overrideWith((ref) => _never()),
        pushPullBalanceProvider.overrideWith((ref) => _never()),
        sleepVsRpeProvider.overrideWith((ref) => _never()),
        hrVsTonnageProvider.overrideWith((ref) => _never()),
      ],
      size: const Size(390, 6000),
      settle: false,
    );

    expect(find.text('Bench Press · estimated max'), findsOneWidget);
    expect(find.text('WHAT THIS MEANS'), findsOneWidget);
    for (final title in [
      'All the numbers',
      'TRAINING',
      'SLEEP',
      'FOOD',
      'BODY',
      'HOW THEY CONNECT',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }

    await tester.tap(find.text('Weight'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Body weight'), findsOneWidget);
    await tester.tap(find.text('1 year'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a trend in detail fits a narrow phone', (tester) async {
    await _pump(
      tester,
      Scaffold(body: ListView(children: const [TrendDetail()])),
      overrides: _brief(fullDay()),
      size: const Size(320, 1600),
    );

    expect(find.text('Body weight'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
