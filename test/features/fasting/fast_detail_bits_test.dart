import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/domain/food_free_window.dart';
import 'package:herculex/features/fasting/presentation/widgets/fast_detail_bits.dart';

DateTime d7(int h, int m) => DateTime(2026, 12, 7, h, m);
DateTime d8(int h, int m) => DateTime(2026, 12, 8, h, m);

void main() {
  final fast = (start: d7(19, 0), end: d8(15, 0));

  Future<void> pumpNotice(
    WidgetTester tester, {
    required List<DateTime> meals,
    required ValueChanged<DateTime> onEnd,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          foodFreeWindowProvider.overrideWith(
            (ref, span) async => computeFoodFreeWindow(
              fast: span,
              timedMeals: meals,
              now: d8(20, 0),
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: FastEatenNotice(fast: fast, onEndAtFirstMeal: onEnd),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('FastEatenNotice', () {
    testWidgets('says it in plain words and offers the first meal', (
      tester,
    ) async {
      DateTime? endedAt;
      await pumpNotice(
        tester,
        meals: [d8(8, 1), d8(11, 0)],
        onEnd: (t) => endedAt = t,
      );

      expect(
        find.text('You ate during this fast: 2 meals, the first at 8:01 AM.'),
        findsOneWidget,
      );
      await tester.tap(find.text('End the fast at the first meal (8:01 AM)'));
      expect(endedAt, d8(8, 1));
    });

    testWidgets('one meal is singular', (tester) async {
      await pumpNotice(tester, meals: [d8(8, 1)], onEnd: (_) {});
      expect(
        find.text('You ate during this fast: 1 meal, the first at 8:01 AM.'),
        findsOneWidget,
      );
    });

    testWidgets('shows nothing when no meal fell inside the fast', (
      tester,
    ) async {
      await pumpNotice(tester, meals: [d7(18, 45), d8(18, 0)], onEnd: (_) {});
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.textContaining('You ate'), findsNothing);
    });
  });

  group('FastDeleteButton', () {
    Future<Color?> iconColour(WidgetTester tester, ThemeData theme) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: FastDeleteButton(onPressed: () {})),
        ),
      );
      final style = tester.widget<IconButton>(find.byType(IconButton)).style!;
      expect(
        style.backgroundColor!.resolve({}),
        isNot(const Color(0x00000000)),
        reason: 'a solid fill, not the tonal blue',
      );
      return style.foregroundColor!.resolve({});
    }

    testWidgets('is a solid red circle with a black icon on the dark theme', (
      tester,
    ) async {
      expect(await iconColour(tester, AppTheme.darkTheme), Colors.black);
    });

    testWidgets('and a white icon on the light theme', (tester) async {
      expect(await iconColour(tester, AppTheme.lightTheme), Colors.white);
    });

    test('picks the icon colour that reads on the red', () {
      expect(FastDeleteButton.iconOn(const Color(0xFFFF453A)), Colors.black);
      expect(FastDeleteButton.iconOn(const Color(0xFFDC2626)), Colors.white);
    });
  });
}
