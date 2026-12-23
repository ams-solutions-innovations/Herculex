import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/measurements/presentation/weight_picker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('WeightPickerSheet', () {
    testWidgets('renders initial weight and components', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => WeightPickerSheet.show(
                    context,
                    initialKg: 80.0,
                    previousKg: 80.5,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Check header and title
      expect(find.text('Log weight'), findsOneWidget);
      expect(find.text('KG'), findsOneWidget);

      // Check step buttons
      expect(find.text('-1.0'), findsOneWidget);
      expect(find.text('-0.1'), findsOneWidget);
      expect(find.text('+0.1'), findsOneWidget);
      expect(find.text('+1.0'), findsOneWidget);

      // Check action buttons
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Save 80.0 kg'), findsOneWidget);
    });

    testWidgets('step buttons adjust weight and save returns kg', (
      tester,
    ) async {
      double? loggedKg;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    loggedKg = (await WeightPickerSheet.show(
                      context,
                      initialKg: 75.0,
                    ))?.kg;
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Tap +1.0
      await tester.tap(find.text('+1.0'));
      await tester.pumpAndSettle();
      expect(find.text('Save 76.0 kg'), findsOneWidget);

      // Tap +0.1
      await tester.tap(find.text('+0.1'));
      await tester.pumpAndSettle();
      expect(find.text('Save 76.1 kg'), findsOneWidget);

      // Tap -1.0
      await tester.tap(find.text('-1.0'));
      await tester.pumpAndSettle();
      expect(find.text('Save 75.1 kg'), findsOneWidget);

      // Tap Save
      await tester.tap(find.text('Save 75.1 kg'));
      await tester.pumpAndSettle();

      expect(find.text('Log weight'), findsNothing);
      expect(loggedKg, closeTo(75.1, 0.05));
    });

    testWidgets('unit toggle switches between KG and LB', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () =>
                      WeightPickerSheet.show(context, initialKg: 70.0),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('KG'), findsOneWidget);

      // Tap unit switch
      await tester.tap(find.text('KG'));
      await tester.pumpAndSettle();

      expect(find.text('LB'), findsOneWidget);

      // Tap unit switch back
      await tester.tap(find.text('LB'));
      await tester.pumpAndSettle();

      expect(find.text('KG'), findsOneWidget);
    });
  });

  group('WeightPickerSheet keyboard', () {
    // Opens the sheet, switches to manual entry and types [typed].
    // The returned list receives the value `show` completes with.
    Future<List<double?>> openAndType(
      WidgetTester tester, {
      String typed = '81.4',
      double? previousKg,
    }) async {
      final results = <double?>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async => results.add(
                    (await WeightPickerSheet.show(
                      context,
                      initialKg: 80.0,
                      previousKg: previousKg,
                    ))?.kg,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('80.0'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), typed);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      return results;
    }

    void expectClosed(WidgetTester tester) {
      expect(find.byType(WeightPickerSheet), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
    }

    testWidgets('cancel while typing a weight closes the keyboard', (
      tester,
    ) async {
      final results = await openAndType(tester);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expectClosed(tester);
      expect(results, [null]);
    });

    testWidgets('the close icon while typing closes the keyboard', (
      tester,
    ) async {
      final results = await openAndType(tester);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expectClosed(tester);
      expect(results, [null]);
    });

    testWidgets('dismissing the sheet by tapping outside closes the keyboard', (
      tester,
    ) async {
      final results = await openAndType(tester);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expectClosed(tester);
      expect(results, [null]);
    });

    testWidgets(
      'saving while typing returns the typed weight and closes the keyboard',
      (tester) async {
        final results = await openAndType(tester);

        expect(find.text('Save 81.4 kg'), findsOneWidget);
        await tester.tap(find.textContaining('Save '));
        await tester.pumpAndSettle();

        expectClosed(tester);
        expect(results.single, closeTo(81.4, 0.001));
      },
    );

    testWidgets('switching units while typing keeps the typed weight', (
      tester,
    ) async {
      final results = await openAndType(tester);

      await tester.tap(find.text('KG'));
      await tester.pumpAndSettle();

      // 81.4 kg is 179.5 lb.
      expect(find.text('Save 179.5 lb'), findsOneWidget);
      await tester.tap(find.textContaining('Save '));
      await tester.pumpAndSettle();
      expect(results.single, closeTo(81.4, 0.05));
    });

    testWidgets('a step button while typing adjusts the typed weight', (
      tester,
    ) async {
      final results = await openAndType(tester);

      await tester.tap(find.text('+1.0'));
      await tester.pumpAndSettle();

      expect(tester.testTextInput.isVisible, isFalse);
      await tester.tap(find.text('Save 82.4 kg'));
      await tester.pumpAndSettle();
      expect(results.single, closeTo(82.4, 0.001));
    });

    testWidgets('dragging the dial while typing changes what is saved', (
      tester,
    ) async {
      final results = await openAndType(tester);

      final onDial = tester.getCenter(find.byType(TextField));
      await tester.dragFrom(
        onDial + const Offset(0, -60),
        const Offset(-110, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Save '));
      await tester.pumpAndSettle();

      expect(results.single, greaterThan(82));
    });

    testWidgets('"Reset to last" while typing replaces the typed weight', (
      tester,
    ) async {
      final results = await openAndType(tester, previousKg: 78.0);

      await tester.tap(find.textContaining('Reset to last'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Save '));
      await tester.pumpAndSettle();

      expect(results.single, closeTo(78.0, 0.001));
    });

    testWidgets('a decimal comma from the number pad is understood', (
      tester,
    ) async {
      final results = await openAndType(tester, typed: '81,4');

      await tester.tap(find.textContaining('Save '));
      await tester.pumpAndSettle();

      expect(results.single, closeTo(81.4, 0.001));
    });

    // Logical width, height and number-pad height. The test font is wider than
    // the app's, so the narrowest width used here is 430.
    for (final (name, width, height, pad) in [
      ('a large phone', 430.0, 932.0, 346.0),
      ('a short phone', 430.0, 667.0, 260.0),
    ]) {
      testWidgets('the number pad does not cover Cancel and Save on $name', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width * 3, height * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final results = await openAndType(tester);

        tester.view.viewInsets = FakeViewPadding(bottom: pad * 3);
        await tester.pumpAndSettle();

        for (final finder in [
          find.text('Cancel'),
          find.textContaining('Save '),
          find.byType(TextField),
        ]) {
          final rect = tester.getRect(finder);
          expect(rect.bottom, lessThanOrEqualTo(height - pad));
          expect(rect.top, greaterThanOrEqualTo(0));
        }
        await tester.tap(find.text('Cancel'));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(results, [null]);
      });
    }

    testWidgets('a field behind the sheet does not get the keyboard back', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    const TextField(),
                    ElevatedButton(
                      onPressed: () =>
                          WeightPickerSheet.show(context, initialKg: 80.0),
                      child: const Text('Open'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.showKeyboard(find.byType(TextField));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expectClosed(tester);
    });

    testWidgets('sage sheet is flat and opaque', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: AppTheme.buildTheme(
              Brightness.light,
              AppColorTheme.classicBlue,
              HxDesign.sage,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () =>
                      WeightPickerSheet.show(context, initialKg: 80.0),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(WeightPickerSheet),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      final top = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(WeightPickerSheet),
              matching: find.byType(Container),
            ),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.borderRadius == HxRadius.sheetTop);
      expect(top.color!.a, 1.0);
      // Sage's glassBorder is transparent black, which alpha turns into a line.
      final hx = tester.element(find.byType(WeightPickerSheet)).hx;
      expect(
        (top.border! as Border).top.color.withValues(alpha: 1),
        hx.outlineVariant.withValues(alpha: 1),
      );
    });
  });
}
