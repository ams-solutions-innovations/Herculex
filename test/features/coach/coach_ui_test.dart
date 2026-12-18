import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/analytics/presentation/views/insights_view.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/domain/coach_day.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_line_card.dart';

import '../../support/fake_clock.dart';

final _now = DateTime(2026, 12, 15, 9);

CoachItem _item(
  String id, {
  CoachDomain domain = CoachDomain.sleep,
  CoachKind kind = CoachKind.tip,
  String headline = 'Go to bed early',
  String body = '',
  bool hasStory = false,
  CoachAction? action,
  String? key,
}) => CoachItem(
  id: id,
  domain: domain,
  kind: kind,
  priority: 80,
  certainty: CoachCertainty.measured,
  headline: headline,
  body: body,
  cooldownKey: key ?? id,
  hasStory: hasStory,
  action: action,
);

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required List<Override> overrides,
}) async {
  tester.view.physicalSize = const Size(390, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: home),
      ),
      for (final path in [
        AppRoutes.insights,
        AppRoutes.insightsStory,
        AppRoutes.insightsTrends,
        AppRoutes.sleep,
      ])
        GoRoute(
          path: path,
          builder: (_, state) => Scaffold(body: Text('route ${state.uri}')),
        ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FakeClock(_now)),
        ...overrides,
      ],
      child: MaterialApp.router(
        theme: AppTheme.darkTheme,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Override _day(CoachDay day) =>
    coachDayProvider.overrideWith((ref) async => day);

void main() {
  group('the Home line', () {
    testWidgets('says the day\'s subject and carries its button', (
      tester,
    ) async {
      final recorded = <String>[];
      await _pump(
        tester,
        const CoachLineCard(),
        overrides: [
          _day(
            CoachDay(
              subject: _item(
                'sleep:strain',
                headline: 'Your body is under strain',
                body: 'Heart rate up, HRV down.',
                action: const CoachOpenRoute('Open Sleep', AppRoutes.sleep),
                key: 'sleep:strain',
              ),
            ),
          ),
          coachShownRecorderProvider.overrideWithValue(
            (items) async =>
                recorded.addAll([for (final i in items) i.cooldownKey]),
          ),
        ],
      );

      expect(find.text('Your body is under strain'), findsOneWidget);
      expect(find.text('Heart rate up, HRV down.'), findsOneWidget);
      expect(find.text('SLEEP'), findsOneWidget);
      expect(find.text('Open Sleep'), findsOneWidget);
      // Shown, so its cooldown starts.
      expect(recorded, ['sleep:strain']);

      await tester.tap(find.text('Open Sleep'));
      await tester.pumpAndSettle();
      expect(find.text('route ${AppRoutes.sleep}'), findsOneWidget);
    });

    testWidgets('opens the story when the subject has one', (tester) async {
      await _pump(
        tester,
        const CoachLineCard(),
        overrides: [
          _day(
            CoachDay(
              subject: _item(
                'brief:subject:sleep',
                kind: CoachKind.subject,
                headline: 'An early night is the thing to do today.',
                hasStory: true,
              ),
            ),
          ),
          coachShownRecorderProvider.overrideWithValue((_) async {}),
        ],
      );

      await tester.tap(find.text('An early night is the thing to do today.'));
      await tester.pumpAndSettle();

      expect(find.text('route ${AppRoutes.insightsStory}'), findsOneWidget);
    });

    testWidgets('with nothing to say it is the way into Insights', (
      tester,
    ) async {
      final recorded = <String>[];
      await _pump(
        tester,
        const CoachLineCard(),
        overrides: [
          _day(const CoachDay()),
          coachShownRecorderProvider.overrideWithValue(
            (items) async =>
                recorded.addAll([for (final i in items) i.cooldownKey]),
          ),
        ],
      );

      expect(find.text('Insights'), findsOneWidget);
      expect(
        find.text("Today's call and where you're heading"),
        findsOneWidget,
      );
      expect(recorded, isEmpty);

      await tester.tap(find.text('Insights'));
      await tester.pumpAndSettle();
      expect(find.text('route ${AppRoutes.insights}'), findsOneWidget);
    });
  });

  group('the story route', () {
    Future<String> route(CoachDay day) async {
      final container = ProviderContainer(overrides: [_day(day)]);
      addTearDown(container.dispose);
      return container.read(coachStoryRouteProvider.future);
    }

    test('is the four cards when the subject has them', () async {
      expect(
        await route(CoachDay(subject: _item('a', hasStory: true))),
        AppRoutes.insightsStory,
      );
    });

    test('is Insights when it has none, or there is no subject', () async {
      expect(await route(CoachDay(subject: _item('a'))), AppRoutes.insights);
      expect(await route(const CoachDay()), AppRoutes.insights);
    });
  });

  group('Insights reads the same list', () {
    final calls = [
      DailyCall(
        domain: CallDomain.sleep,
        title: 'Early night',
        line: 'Be in bed by 22:30.',
        action: const OpenSleep('Open sleep'),
      ),
      DailyCall(
        domain: CallDomain.workout,
        title: 'Upper day',
        line: 'Legs need a night.',
        action: const OpenTrain('Open workout'),
      ),
    ];
    final brief = DailyBrief(
      subject: const BriefSubject(
        kind: SubjectKind.sleep,
        summary: '3 h behind on sleep',
        headline: 'An early night is the thing to do today.',
      ),
      calls: calls,
      expectations: const Expectations(
        lines: [(when: 'Tomorrow', text: 'Legs back near 80%')],
        basis: 'Your last 4 weeks',
      ),
      story: const [StoryCard(title: 'One')],
    );

    List<Override> overrides(CoachDay day) => [
      dailyBriefProvider.overrideWith((ref) async => brief),
      _day(day),
      coachShownRecorderProvider.overrideWithValue((_) async {}),
    ];

    testWidgets('the hero is the top item, with its story when it has one', (
      tester,
    ) async {
      await _pump(
        tester,
        const InsightsView(),
        overrides: overrides(
          CoachDay(
            subject: _item(
              'brief:subject:sleep',
              kind: CoachKind.subject,
              hasStory: true,
            ),
          ),
        ),
      );

      expect(find.textContaining("TODAY'S SUBJECT"), findsOneWidget);
      expect(
        find.text('An early night is the thing to do today.'),
        findsOneWidget,
      );
      expect(find.textContaining("Read today's story"), findsOneWidget);
    });

    testWidgets('a top item with no story is a subject with its own button', (
      tester,
    ) async {
      await _pump(
        tester,
        const InsightsView(),
        overrides: overrides(
          CoachDay(
            subject: _item(
              'labs:f1',
              domain: CoachDomain.labs,
              headline: 'You sleep longer on rest days',
              action: const CoachOpenRoute('Open Labs', AppRoutes.labs),
            ),
          ),
        ),
      );

      expect(find.text("TODAY'S SUBJECT · LABS"), findsOneWidget);
      expect(find.text('You sleep longer on rest days'), findsOneWidget);
      expect(find.text('Open Labs'), findsOneWidget);
      expect(find.textContaining("Read today's story"), findsNothing);
    });

    testWidgets("Today's call is the ranked list, and the outlook follows it", (
      tester,
    ) async {
      final sleepCall = _item(
        'brief:call:sleep',
        headline: 'Early night',
        body: 'Be in bed by 22:30.',
        action: CoachBriefAction(const OpenSleep('Open sleep')),
      );
      final herculCall = _item(
        'hercul:legs',
        domain: CoachDomain.training,
        headline: 'Legs are still sore',
      );
      await _pump(
        tester,
        const InsightsView(),
        overrides: overrides(CoachDay(calls: [sleepCall, herculCall])),
      );

      expect(find.text('Early night'), findsOneWidget);
      expect(find.text('Legs are still sore'), findsOneWidget);
      // The brief's own workout call was replaced, so what it expects of
      // "both calls" no longer describes what is on the page.
      expect(find.text('Upper day'), findsNothing);
      expect(find.text('If both go well'), findsNothing);
    });

    testWidgets('the outlook stays when every call it counts on is shown', (
      tester,
    ) async {
      await _pump(
        tester,
        const InsightsView(),
        overrides: overrides(
          CoachDay(
            calls: [
              _item(
                'brief:call:sleep',
                headline: 'Early night',
                action: CoachBriefAction(const OpenSleep('Open sleep')),
              ),
              _item(
                'brief:call:workout',
                domain: CoachDomain.training,
                headline: 'Upper day',
                action: CoachBriefAction(const OpenTrain('Open workout')),
              ),
            ],
          ),
        ),
      );

      expect(find.text('If both go well'), findsOneWidget);
    });

    testWidgets('while the list loads, the brief stands in', (tester) async {
      await _pump(
        tester,
        const InsightsView(),
        overrides: [
          dailyBriefProvider.overrideWith((ref) async => brief),
          coachDayProvider.overrideWith((ref) async => throw Exception('no')),
          coachShownRecorderProvider.overrideWithValue((_) async {}),
        ],
      );

      expect(find.textContaining("TODAY'S SUBJECT"), findsOneWidget);
      expect(find.text('Early night'), findsOneWidget);
      expect(find.text('Upper day'), findsOneWidget);
    });
  });
}
