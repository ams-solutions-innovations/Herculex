import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

const _home = 'home screen';
const _pushed = 'pushed screen';

/// The app's theme on [platform], a home screen and a button that pushes a
/// second, ordinary screen.
Future<void> _pumpApp(WidgetTester tester, TargetPlatform platform) async {
  final theme = AppTheme.buildTheme(
    Brightness.dark,
    AppColorTheme.classicBlue,
  ).copyWith(platform: platform);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const Scaffold(body: Center(child: Text(_pushed))),
                ),
              ),
              child: const Text(_home),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The decorated box the transition paints behind the pushed screen, if any.
Iterable<BoxDecoration> _backdropsBehind(WidgetTester tester, Finder screen) =>
    tester
        .widgetList<DecoratedBox>(
          find.ancestor(of: screen, matching: find.byType(DecoratedBox)),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.gradient != null);

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    group('page transitions on ${platform.name}', () {
      testWidgets(
        'a pushed screen paints the app backdrop under itself while it slides',
        (tester) async {
          await _pumpApp(tester, platform);
          await tester.tap(find.text(_home));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 150));

          // Mid-slide both screens are on screen. Every Scaffold is
          // transparent, so without its own backdrop the screen coming in
          // shows the one underneath through it.
          expect(find.text(_home), findsOneWidget);
          final backdrops = _backdropsBehind(tester, find.text(_pushed));
          expect(backdrops, isNotEmpty);
          expect(
            backdrops.first.gradient,
            HxColors.classicBlueDark.backgroundGradient,
          );
        },
      );

      testWidgets('swiping from the left edge still goes back', (tester) async {
        await _pumpApp(tester, platform);
        await tester.tap(find.text(_home));
        await tester.pumpAndSettle();
        expect(find.text(_pushed), findsOneWidget);

        final gesture = await tester.startGesture(const Offset(5, 300));
        await gesture.moveBy(const Offset(400, 0));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(find.text(_pushed), findsNothing);
        expect(find.text(_home), findsOneWidget);
      });
    });
  }
}
