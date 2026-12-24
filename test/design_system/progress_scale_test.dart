import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_progress_ring.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/progress_scale.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

void main() {
  final hx = HxColors.of(Brightness.dark, AppColorTheme.values.first);

  group('HxProgressScale', () {
    test('day Sage steps from green to orange, never through brown', () {
      final sage = HxColors.of(
        Brightness.light,
        AppColorTheme.values.first,
        HxDesign.sage,
      );
      for (var i = 0; i <= 20; i++) {
        final c = HxProgressScale.colorOfRatio(sage, i / 20);
        expect(c, anyOf(sage.success, sage.warning), reason: 'ratio ${i / 20}');
      }
      expect(HxProgressScale.colorOfRatio(sage, 0.6), sage.success);
      expect(HxProgressScale.colorOfRatio(sage, 0.9), sage.warning);
    });

    test('red means over, and only over', () {
      expect(HxProgressScale.isOver(2093, 2093), isFalse);
      expect(HxProgressScale.isOver(2094, 2093), isTrue);
      expect(
        HxProgressScale.colorOf(hx, value: 2093, goal: 2093),
        isNot(hx.danger),
      );
      expect(HxProgressScale.colorOf(hx, value: 2094, goal: 2093), hx.danger);
    });

    test('1561 of 2093 kcal is not red (the old screen painted it red)', () {
      expect(
        HxProgressScale.colorOf(hx, value: 1561, goal: 2093),
        isNot(hx.danger),
      );
    });

    test('plenty of room is green, nearing the goal slides to amber', () {
      expect(HxProgressScale.colorOfRatio(hx, 0), hx.success);
      expect(HxProgressScale.colorOfRatio(hx, 0.5), hx.success);
      expect(HxProgressScale.colorOfRatio(hx, 1), hx.warning);
      final mid = HxProgressScale.colorOfRatio(hx, 0.75);
      expect(mid, isNot(hx.success));
      expect(mid, isNot(hx.warning));
      // The nearer the goal, the further from green.
      double red(Color c) => c.r;
      expect(
        red(HxProgressScale.colorOfRatio(hx, 0.9)),
        greaterThan(red(HxProgressScale.colorOfRatio(hx, 0.6))),
      );
    });

    test('no goal is neutral-green, never red', () {
      expect(HxProgressScale.colorOf(hx, value: 9999, goal: null), hx.success);
      expect(HxProgressScale.colorOf(hx, value: 9999, goal: 0), hx.success);
      expect(HxProgressScale.isOver(5, 0), isFalse);
    });
  });

  group('HxProgressRing', () {
    Widget host({double value = 0.5, bool reduceMotion = false}) => MaterialApp(
      theme: AppTheme.darkTheme,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Scaffold(
          body: Center(
            child: HxProgressRing(
              value: value,
              color: Colors.green,
              child: const Text('hi'),
            ),
          ),
        ),
      ),
    );

    testWidgets('sweeps in, and shows its content', (tester) async {
      await tester.pumpWidget(host());
      expect(find.text('hi'), findsOneWidget);
      final builder = tester.widget<TweenAnimationBuilder<double>>(
        find.byType(TweenAnimationBuilder<double>),
      );
      expect(builder.duration, HxMotion.slower);
      await tester.pumpAndSettle();
    });

    testWidgets('Reduce Motion: no sweep', (tester) async {
      await tester.pumpWidget(host(reduceMotion: true));
      final builder = tester.widget<TweenAnimationBuilder<double>>(
        find.byType(TweenAnimationBuilder<double>),
      );
      expect(builder.duration, Duration.zero);
    });

    testWidgets('a value past 1 or below 0 is held inside the ring', (
      tester,
    ) async {
      await tester.pumpWidget(host(value: 3));
      await tester.pumpAndSettle();
      final over = tester.widget<TweenAnimationBuilder<double>>(
        find.byType(TweenAnimationBuilder<double>),
      );
      expect(over.tween.end, 1);
      await tester.pumpWidget(host(value: -2));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TweenAnimationBuilder<double>>(
              find.byType(TweenAnimationBuilder<double>),
            )
            .tween
            .end,
        0,
      );
    });
  });
}
