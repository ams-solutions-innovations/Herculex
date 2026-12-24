import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/home_today_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_greeting_card.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_scroll_depth.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_today_tiles.dart';

const _slim = 'Slim greeting';

const _greeting = HomeGreeting(
  band: HomeBand.morning,
  doodle: HxDoodleId.coffee,
  kicker: 'GOOD MORNING',
  headline: 'Headline',
  sentence: 'Sentence.',
  actionLabel: 'Go',
  target: HomeGreetingTarget.recovery,
);

const _tiles = [
  HomeTile(
    doodle: HxDoodleId.sleep,
    label: 'SLEEP',
    value: '7 h',
    hint: 'last night',
    target: HomeGreetingTarget.sleep,
  ),
];

final _drawing = find.byKey(const ValueKey('home-greeting-drawing'));
final _tileDrawing = find.byKey(const ValueKey('home-tile-drawing'));
final _copy = find.byKey(const ValueKey('home-greeting-copy'));

/// Where [finder] sits inside its card, so scrolling itself cancels out.
Offset _within(WidgetTester tester, Finder finder, Type card) =>
    tester.getCenter(finder) - tester.getTopLeft(find.byType(card).first);

Future<(ScrollController, List<int>)> _pump(
  WidgetTester tester, {
  HxDesign design = HxDesign.sage,
  bool calm = false,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final controller = ScrollController();
  addTearDown(controller.dispose);
  final behind = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(
        Brightness.light,
        AppColorTheme.classicBlue,
        design,
      ),
      builder: (context, child) => HxMotionScope(calm: calm, child: child!),
      home: Scaffold(
        body: Stack(
          fit: StackFit.passthrough,
          children: [
            HomeScrollScope(
              controller: controller,
              child: SingleChildScrollView(
                controller: controller,
                child: Column(
                  children: [
                    SizedBox(
                      height: 44,
                      width: double.infinity,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => behind.add(1),
                      ),
                    ),
                    HomeGreetingCard(greeting: _greeting, onAction: (_) {}),
                    HomeTodayTiles(tiles: _tiles, onTap: (_) {}),
                    const SizedBox(height: 1200),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: HomeSlimHeader(controller: controller, greeting: _slim),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (controller, behind);
}

Future<void> _scrollTo(
  WidgetTester tester,
  ScrollController controller,
  double offset,
) async {
  controller.jumpTo(offset);
  await tester.pumpAndSettle();
}

void main() {
  test('the depth of a scroll', () {
    final d = HomeScrollDepth.at(140);
    expect(d.drawingDy, closeTo(-49, .01));
    expect(d.drawingDegrees, -8);
    expect(d.drawingScale, closeTo(.88, .001));
    expect(d.greetingOpacity, closeTo(.4, .001));
    expect(d.tileDrawingDy, closeTo(-8.4, .01));
    expect((d.headerOpacity, d.headerDy), (1, 0));

    // It stops growing where the design says it does.
    final far = HomeScrollDepth.at(1000);
    expect(far.drawingDy, closeTo(-56, .01));
    expect(far.drawingDegrees, -8);
    expect(far.tileDrawingDy, closeTo(-24, .01));

    // iOS overscroll.
    final over = HomeScrollDepth.at(-80);
    expect(over.drawingDy, 0);
    expect(over.drawingScale, 1);
    expect(over.greetingOpacity, 1);
    expect(over.tileDrawingDy, 0);
    expect(over.headerOpacity, 0);
  });

  testWidgets('scrolling lifts the drawings and fades the greeting', (
    tester,
  ) async {
    final (controller, _) = await _pump(tester);
    final drawing = _within(tester, _drawing, HomeGreetingCard);
    final tile = _within(tester, _tileDrawing, HomeTodayTiles);

    await _scrollTo(tester, controller, 140);

    expect(
      _within(tester, _drawing, HomeGreetingCard).dy,
      closeTo(drawing.dy - 49, .5),
    );
    expect(
      _within(tester, _tileDrawing, HomeTodayTiles).dy,
      closeTo(tile.dy - 8.4, .5),
    );
    expect(tester.widget<Opacity>(_copy).opacity, closeTo(.4, .001));
  });

  for (final (name, design, calm) in [
    ('Calm motion', HxDesign.sage, true),
    ('Standard', HxDesign.standard, false),
  ]) {
    testWidgets('$name keeps every drawing where it is', (tester) async {
      final (controller, _) = await _pump(tester, design: design, calm: calm);
      final drawing = find.descendant(
        of: find.byType(HomeGreetingCard),
        matching: find.byType(Text),
      );
      final text = _within(tester, drawing.first, HomeGreetingCard);
      final copy = tester.widget<Opacity>(_copy).opacity;
      // Standard has no figures, so there is nothing of theirs to move.
      final figures = design == HxDesign.sage;
      expect(_drawing, figures ? findsOneWidget : findsNothing);
      final tile = figures
          ? _within(tester, _tileDrawing, HomeTodayTiles)
          : null;
      final hero = figures ? _within(tester, _drawing, HomeGreetingCard) : null;

      await _scrollTo(tester, controller, 140);

      expect(_within(tester, drawing.first, HomeGreetingCard), text);
      expect(tester.widget<Opacity>(_copy).opacity, copy);
      expect(copy, 1);
      if (figures) {
        expect(_within(tester, _tileDrawing, HomeTodayTiles), tile);
      }
      if (figures) {
        expect(_within(tester, _drawing, HomeGreetingCard), hero);
      }
    });
  }

  testWidgets('the slim header arrives once the greeting has gone', (
    tester,
  ) async {
    final (controller, behind) = await _pump(tester);
    final semantics = tester.ensureSemantics();

    // Out of sight: no taps, nothing for a screen reader.
    expect(find.bySemanticsLabel(_slim), findsNothing);
    await tester.tapAt(const Offset(200, 20));
    expect(behind, hasLength(1));

    await _scrollTo(tester, controller, 140);
    expect(find.bySemanticsLabel(_slim), findsOneWidget);
    expect(tester.getTopLeft(find.text(_slim)).dy, lessThan(44));
    semantics.dispose();
  });

  testWidgets('with Calm motion the header fades in without moving', (
    tester,
  ) async {
    final (controller, _) = await _pump(tester, calm: true);
    final at = tester.getTopLeft(find.text(_slim));

    controller.jumpTo(140);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(find.text(_slim)), at);
    final fade = tester.widget<FadeTransition>(
      find
          .ancestor(of: find.text(_slim), matching: find.byType(FadeTransition))
          .first,
    );
    expect(fade.opacity.value, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
  });

  testWidgets('without a scroll scope the card draws as it always did', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.light,
          AppColorTheme.classicBlue,
          HxDesign.sage,
        ),
        home: Scaffold(
          body: HomeGreetingCard(greeting: _greeting, onAction: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(HxDoodle), findsOneWidget);
    expect(tester.widget<Opacity>(_copy).opacity, 1);
  });
}
