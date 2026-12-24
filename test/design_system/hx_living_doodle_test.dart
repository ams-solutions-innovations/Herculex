import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_living_doodle.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/analytics/presentation/sheets/insight_explain_sheet.dart';
import 'package:herculex/features/dashboard/application/home_today_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/widgets/block_figure.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_greeting_card.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_today_tiles.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _scaleKey = ValueKey('hx-living-scale');
const _breathKey = ValueKey('hx-living-breath');

// One instance each: a new theme object would animate and ask for frames.
ThemeData _sage(bool drawings) => AppTheme.buildTheme(
  Brightness.light,
  AppColorTheme.classicBlue,
  HxDesign.sage,
  drawings,
);
final _themes = {true: _sage(true), false: _sage(false)};

Widget _app(Widget child, {bool drawings = true, bool calm = false}) =>
    MaterialApp(
      theme: _themes[drawings],
      home: HxMotionScope(
        calm: calm,
        child: Scaffold(
          body: Center(child: SizedBox(width: 390, child: child)),
        ),
      ),
    );

Widget _figure(HxDoodleId id, {bool calm = false}) =>
    _app(HxLivingDoodle(id, size: 96), calm: calm);

Matrix4 _matrix(WidgetTester t, Key key) =>
    t.widget<Transform>(find.byKey(key).last).transform;

double _scale(WidgetTester t) => _matrix(t, _scaleKey).entry(0, 0);
double _lift(WidgetTester t) => _matrix(t, _breathKey).entry(1, 3);
double _stretch(WidgetTester t) => _matrix(t, _breathKey).entry(1, 1);

/// Starts the animation that the last pumpWidget asked for, then runs it on.
Future<void> _run(WidgetTester t, int ms) async {
  await t.pump(Duration(milliseconds: ms));
}

void main() {
  testWidgets('a new pose arrives at .92 and grows to full size', (t) async {
    await t.pumpWidget(_figure(HxDoodleId.wakeUp));
    await t.pump();
    expect(_scale(t), closeTo(.92, .001));
    await _run(t, 600);
    expect(_scale(t), closeTo(1, .001));
  });

  testWidgets('it breathes exactly twice and then holds still', (t) async {
    await t.pumpWidget(_figure(HxDoodleId.wakeUp));
    await t.pump();
    await _run(t, 450);
    expect(_lift(t), closeTo(0, .01));
    await _run(t, 1200); // top of the first breath
    expect(_lift(t), closeTo(-3, .01));
    expect(_stretch(t), closeTo(1.025, .001));
    await _run(t, 1200); // between the two
    expect(_lift(t), closeTo(0, .01));
    await _run(t, 1200); // top of the second
    expect(_lift(t), closeTo(-3, .01));
    await _run(t, 1250);
    await t.pump();
    expect(_lift(t), closeTo(0, .01));
    expect(_stretch(t), closeTo(1, .001));
    expect(t.binding.hasScheduledFrame, isFalse);
    await _run(t, 1200);
    expect(_lift(t), closeTo(0, .01));
  });

  testWidgets('the same pose does not start again on a rebuild', (t) async {
    await t.pumpWidget(_figure(HxDoodleId.wakeUp));
    await t.pumpAndSettle();
    await t.pumpWidget(_figure(HxDoodleId.wakeUp));
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('another pose cross-fades for half a second', (t) async {
    await t.pumpWidget(_figure(HxDoodleId.wakeUp));
    await t.pumpAndSettle();
    await t.pumpWidget(_figure(HxDoodleId.coffee));
    await t.pump();
    await _run(t, 250);
    expect(find.byType(HxDoodle), findsNWidgets(2));
    await _run(t, 270);
    await t.pump();
    expect(find.byType(HxDoodle), findsOneWidget);
    expect(t.widget<HxDoodle>(find.byType(HxDoodle)).id, HxDoodleId.coffee);
  });

  testWidgets('Calm motion only fades', (t) async {
    await t.pumpWidget(_figure(HxDoodleId.wakeUp, calm: true));
    await t.pump();
    expect(_scale(t), 1);
    expect(_lift(t), 0);
    await t.pumpAndSettle();
    await t.pumpWidget(_figure(HxDoodleId.coffee, calm: true));
    await t.pump();
    await _run(t, 100);
    expect(find.byType(HxDoodle), findsNWidgets(2));
    expect(_scale(t), 1);
    await _run(t, 120);
    await t.pump();
    expect(find.byType(HxDoodle), findsOneWidget);
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  group('Drawings switch', () {
    test('is on until turned off, kept and synced', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(showDrawingsProvider), isTrue);
      container.read(showDrawingsProvider.notifier).set(false);
      expect(container.read(showDrawingsProvider), isFalse);
      expect(prefs.getBool('show_drawings'), isFalse);
      expect(SyncedPreferenceKeys.isSynced('show_drawings'), isTrue);
    });

    test('takes the figures out of a simplified look only', () {
      expect(HxLook.of(HxDesign.sage).showsDoodles, isTrue);
      expect(HxLook.of(HxDesign.sage, drawings: false).showsDoodles, isFalse);
      expect(HxLook.of(HxDesign.sage, drawings: false).calmHome, isTrue);
      expect(HxLook.of(HxDesign.sage, drawings: false).livingMotion, isTrue);
      expect(
        HxLook.of(HxDesign.standard, drawings: false),
        same(HxLook.standard),
      );
    });

    testWidgets('the Home card and tiles close up without a figure', (t) async {
      const greeting = HomeGreeting(
        band: HomeBand.morning,
        doodle: HxDoodleId.wakeUp,
        kicker: 'MORNING',
        headline: 'Good morning',
        sentence: 'You slept 7h 30.',
        actionLabel: 'Start',
        target: HomeGreetingTarget.workouts,
      );
      const tiles = [
        HomeTile(
          doodle: HxDoodleId.steps,
          label: 'STEPS',
          value: '6,420',
          hint: 'of 10,000',
          target: HomeGreetingTarget.steps,
        ),
      ];
      Widget home({required bool drawings}) => _app(
        SingleChildScrollView(
          child: Column(
            children: [
              HomeGreetingCard(greeting: greeting, onAction: (_) {}),
              HomeTodayTiles(tiles: tiles, onTap: (_) {}),
              const BlockFigure(
                doodle: HxDoodleId.sleep,
                label: 'SLEEP',
                value: '7h 30',
              ),
            ],
          ),
        ),
        drawings: drawings,
      );

      await t.pumpWidget(home(drawings: true));
      await t.pumpAndSettle();
      expect(find.byType(HxDoodle), findsNWidgets(3));
      expect(find.byType(HxLivingDoodle), findsOneWidget);
      final headline = t.getTopLeft(find.text('Good morning')).dx;
      final steps = t.getTopLeft(find.text('STEPS')).dy;

      await t.pumpWidget(home(drawings: false));
      await t.pumpAndSettle();
      expect(find.byType(HxDoodle), findsNothing);
      // The words take the figure's place.
      expect(t.getTopLeft(find.text('Good morning')).dx, lessThan(headline));
      expect(t.getTopLeft(find.text('STEPS')).dy, lessThan(steps));
      expect(t.takeException(), isNull);
    });

    testWidgets('the explanation shows an icon instead', (t) async {
      const note = InsightNote(
        id: 'sleep-lift',
        area: InsightArea.training,
        title: 'Sleep and lifting',
        sentence: 'You lift more after a long night.',
        evidence: '7 weeks, 12 nights',
        rows: [],
        confidence: Confidence.solid,
      );
      await t.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showInsightExplain(context, note),
              child: const Text('Explain'),
            ),
          ),
          drawings: false,
        ),
      );
      await t.tap(find.text('Explain'));
      await t.pumpAndSettle();
      expect(find.byType(HxDoodle), findsNothing);
      expect(find.byIcon(Icons.lightbulb_outline_rounded), findsOneWidget);
    });
  });
}
