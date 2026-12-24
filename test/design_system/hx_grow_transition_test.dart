import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/motion/hx_grow_transition.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

const _tileAt = Rect.fromLTWH(30, 100, 100, 80);
const _screen = Rect.fromLTWH(0, 0, 800, 600);
final _window = find.byKey(const ValueKey('hx-grow-window'));
final _fade = find.byKey(const ValueKey('hx-grow-fade'));

/// A home screen with one tile at [_tileAt] that grows into a page.
Future<ValueNotifier<bool>> _pumpHome(
  WidgetTester tester, {
  bool calm = false,
  HxDesign design = HxDesign.sage,
}) async {
  final tile = GlobalKey();
  final shown = ValueNotifier(true);
  addTearDown(shown.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme(
        Brightness.light,
        AppColorTheme.classicBlue,
        design,
      ),
      builder: (context, child) => HxMotionScope(calm: calm, child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Stack(
            children: [
              ValueListenableBuilder(
                valueListenable: shown,
                builder: (_, visible, _) => visible
                    ? Positioned.fromRect(
                        rect: _tileAt,
                        child: GestureDetector(
                          key: tile,
                          onTap: () => showHxGrowingCard<void>(
                            context,
                            origin: tile,
                            builder: (_) => const Scaffold(
                              body: Center(child: Text('grown')),
                            ),
                          ),
                          child: const ColoredBox(color: Colors.green),
                        ),
                      )
                    : const SizedBox(),
              ),
              Positioned(
                left: 300,
                top: 400,
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const Scaffold(body: Center(child: Text('plain'))),
                    ),
                  ),
                  child: const Text('push plain'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return shown;
}

/// The tap, then the first frame on screen: a push's very first frame is
/// offstage.
Future<void> _open(WidgetTester tester) async {
  await tester.tapAt(_tileAt.center);
  await tester.pump();
  await tester.pump();
}

void _expectRect(Rect actual, Rect expected, {double within = 1}) {
  expect(actual.left, closeTo(expected.left, within));
  expect(actual.top, closeTo(expected.top, within));
  expect(actual.width, closeTo(expected.width, within));
  expect(actual.height, closeTo(expected.height, within));
}

void _back(WidgetTester tester) =>
    Navigator.of(tester.element(find.text('grown'))).pop();

void main() {
  testWidgets('opens from the tile and folds back into it', (tester) async {
    await _pumpHome(tester);
    await _open(tester);
    _expectRect(tester.getRect(_window), _tileAt);

    await tester.pump(const Duration(milliseconds: 420));
    _expectRect(tester.getRect(_window), _screen);
    await tester.pumpAndSettle();

    _back(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 339));
    _expectRect(tester.getRect(_window), _tileAt);
    await tester.pumpAndSettle();
    expect(find.text('grown'), findsNothing);
  });

  testWidgets('no origin left: fades, does not throw', (tester) async {
    final shown = await _pumpHome(tester);
    await _open(tester);
    await tester.pumpAndSettle();

    shown.value = false;
    await tester.pump();
    _back(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 270));

    _expectRect(tester.getRect(_window), _screen);
    final opacity = tester.widget<Opacity>(_fade).opacity;
    expect(opacity, greaterThan(0));
    expect(opacity, lessThan(1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('grown'), findsNothing);
  });

  testWidgets('back swipe follows the finger', (tester) async {
    await _pumpHome(tester);
    await _open(tester);
    await tester.pumpAndSettle();

    final swipe = await tester.startGesture(const Offset(5, 300));
    await swipe.moveBy(const Offset(40, 0));
    await swipe.moveBy(const Offset(360, 0));
    await tester.pump();

    final value = ModalRoute.of(
      tester.element(find.text('grown')),
    )!.animation!.value;
    expect(value, inInclusiveRange(0.3, 0.7));
    _expectRect(tester.getRect(_window), Rect.lerp(_tileAt, _screen, value)!);

    await swipe.up();
    await tester.pumpAndSettle();
  });

  testWidgets('Calm motion: 200 ms fade, nothing scales or slides', (
    tester,
  ) async {
    await _pumpHome(tester, calm: true);
    await _open(tester);
    await tester.pump(const Duration(milliseconds: 100));
    _expectRect(tester.getRect(_window), _screen);
    expect(tester.widget<Opacity>(_fade).opacity, closeTo(0.5, 0.05));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<Opacity>(_fade).opacity, 1);
  });

  testWidgets('Calm motion: an ordinary page fades in place', (tester) async {
    await _pumpHome(tester, calm: true);
    await tester.tap(find.text('push plain'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final early = tester.getCenter(find.text('plain'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(early, const Offset(400, 300));
    expect(tester.getCenter(find.text('plain')), early);
    expect(
      tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.text('plain'),
                  matching: find.byKey(const ValueKey('hx-page-fade')),
                )
                .first,
          )
          .opacity,
      1,
    );
    await tester.pumpAndSettle();
  });

  testWidgets('Standard keeps its present page transition', (tester) async {
    // Calm is a Simplified setting; a phone that reduces motion must not
    // change how Standard moves either.
    await _pumpHome(tester, calm: true, design: HxDesign.standard);
    await tester.tap(find.text('push plain'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getCenter(find.text('plain')).dx, greaterThan(401));
    expect(find.byKey(const ValueKey('hx-page-fade')), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('content comes in after the card, one part after another', (
    tester,
  ) async {
    final tile = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: tile,
                onPressed: () => showHxGrowingCard<void>(
                  context,
                  origin: tile,
                  builder: (_) => const Scaffold(
                    body: Column(
                      children: [
                        HxGrowIn(order: 0, child: Text('first')),
                        HxGrowIn(order: 1, child: Text('second')),
                      ],
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();

    double opacityOf(String text) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.text(text),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    await tester.pump(const Duration(milliseconds: 130));
    expect(opacityOf('first'), 0);
    await tester.pump(const Duration(milliseconds: 60));
    expect(opacityOf('first'), greaterThan(0));
    expect(opacityOf('second'), 0);
    await tester.pumpAndSettle();
    expect(opacityOf('second'), 1);
  });

  testWidgets('a growable page grows only when a tile asked for it', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    const page = HxGrowPage<void>(child: SizedBox());

    HxGrowOrigin.set(GlobalKey());
    expect(page.createRoute(context), isA<HxGrowRoute<void>>());
    expect(page.createRoute(context), isNot(isA<HxGrowRoute<void>>()));
  });
}
