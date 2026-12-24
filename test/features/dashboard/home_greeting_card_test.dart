import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_greeting_card.dart';

const _greeting = HomeGreeting(
  band: HomeBand.morning,
  doodle: HxDoodleId.wakeUp,
  pose: HxReadinessPose.good,
  kicker: 'Saturday · 07:24',
  headline: 'Good morning, Aleks.',
  sentence: 'Slept 7h 30, and Legs is on.',
  chip: 'Readiness 86',
  actionLabel: 'Start Legs',
  target: HomeGreetingTarget.workouts,
);

Future<void> pumpCard(
  WidgetTester t,
  HomeGreeting g, {
  required ValueChanged<HomeGreetingTarget> onAction,
  double width = 390,
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  await t.pumpWidget(
    MaterialApp(
      themeAnimationDuration: Duration.zero,
      theme: AppTheme.buildTheme(
        brightness,
        AppColorTheme.classicBlue,
        HxDesign.sage,
      ),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(
          c,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(
              child: HomeGreetingCard(greeting: g, onAction: onAction),
            ),
          ),
        ),
      ),
    ),
  );
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  // Let the figure finish arriving, so it is measured at its own size.
  await t.pumpAndSettle();
}

void main() {
  testWidgets('shows headline, sentence, chip and action', (t) async {
    final taps = <HomeGreetingTarget>[];
    await pumpCard(t, _greeting, onAction: taps.add);
    expect(find.text('Saturday · 07:24'), findsOneWidget);
    expect(find.text('Good morning, Aleks.'), findsOneWidget);
    expect(find.text('Slept 7h 30, and Legs is on.'), findsOneWidget);
    expect(find.text('Readiness 86'), findsOneWidget);
    expect(find.byType(HxDoodle), findsOneWidget);
    await t.tap(find.text('Start Legs'));
    expect(taps, [HomeGreetingTarget.workouts]);
  });

  testWidgets('greeting is the yellow block with dark ink, day and night', (
    t,
  ) async {
    for (final b in Brightness.values) {
      await pumpCard(t, _greeting, onAction: (_) {}, brightness: b);
      expect(
        t.widget<HxCard>(find.byType(HxCard)).fill,
        const Color(0xFFFFD84D),
        reason: '$b',
      );
      for (final text in [
        _greeting.kicker,
        _greeting.headline,
        _greeting.sentence,
        _greeting.chip!,
      ]) {
        expect(
          t.widget<Text>(find.text(text)).style?.color,
          HxBlocks.heroInk,
          reason: '$b $text',
        );
      }
      expect(t.widget<HxDoodle>(find.byType(HxDoodle)).onBrightFill, isTrue);
      final style = t.widget<FilledButton>(find.byType(FilledButton)).style!;
      expect(style.backgroundColor!.resolve({}), HxBlocks.heroInk);
      expect(style.foregroundColor!.resolve({}), Colors.white);
    }
  });

  testWidgets('no chip when chip is null', (t) async {
    const g = HomeGreeting(
      band: HomeBand.night,
      doodle: HxDoodleId.breathe,
      kicker: 'Saturday · 22:00',
      headline: 'Time to slow down.',
      sentence: 'An early night is the best thing you can add.',
      actionLabel: 'Wind down',
      target: HomeGreetingTarget.sleep,
    );
    await pumpCard(t, g, onAction: (_) {});
    expect(find.text('Time to slow down.'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-greeting-chip')), findsNothing);
  });

  testWidgets('fits a narrow box at large text', (t) async {
    await pumpCard(t, _greeting, onAction: (_) {}, width: 280, textScale: 2);
    expect(t.takeException(), isNull);
    final rect = t.getRect(find.byType(FilledButton));
    expect(rect.height, greaterThanOrEqualTo(44));
    expect(rect.right, lessThanOrEqualTo(280));
  });

  testWidgets('the drawing is hidden from semantics', (t) async {
    final handle = t.ensureSemantics();
    await pumpCard(t, _greeting, onAction: (_) {});
    expect(
      find.bySemanticsLabel(
        'Good morning, Aleks. Slept 7h 30, and Legs is on.',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Wake up'), findsNothing);
    handle.dispose();
  });

  testWidgets('the button row starts under the figure', (t) async {
    for (final g in [
      _greeting,
      const HomeGreeting(
        band: HomeBand.night,
        doodle: HxDoodleId.breathe,
        kicker: 'Saturday · 22:00',
        headline: 'Time to slow down.',
        sentence: 'An early night is the best thing you can add.',
        actionLabel: 'Wind down',
        target: HomeGreetingTarget.sleep,
      ),
    ]) {
      await pumpCard(t, g, onAction: (_) {}, width: 312);
      final figure = t.getRect(find.byType(HxDoodle));
      final first = g.chip == null
          ? find.byType(FilledButton)
          : find.byKey(const ValueKey('home-greeting-chip'));
      expect(t.getRect(first).left, figure.left, reason: g.headline);
      expect(t.getRect(first).top, greaterThanOrEqualTo(figure.bottom));
    }
  });

  testWidgets('fits a 360 px phone at text scale 2', (t) async {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await pumpCard(t, _greeting, onAction: (_) {}, width: 312, textScale: 2);
    expect(t.takeException(), isNull);
  });
}
