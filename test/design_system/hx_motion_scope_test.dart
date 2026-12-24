import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/design_system/motion/hx_burst.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<bool> _reduced(WidgetTester tester, {required bool? calm}) async {
  late bool seen;
  final probe = Builder(
    builder: (context) {
      seen = HxMotion.isReduced(context);
      return const SizedBox();
    },
  );
  await tester.pumpWidget(
    MaterialApp(
      home: calm == null ? probe : HxMotionScope(calm: calm, child: probe),
    ),
  );
  return seen;
}

void main() {
  testWidgets('calm motion makes HxMotion.isReduced true', (tester) async {
    expect(await _reduced(tester, calm: true), isTrue);
    expect(await _reduced(tester, calm: false), isFalse);
    expect(await _reduced(tester, calm: null), isFalse);
  });

  test('only the simplified look has living motion', () {
    expect(HxLook.standard.livingMotion, isFalse);
    expect(HxLook.sage.livingMotion, isTrue);
  });

  test('calm motion is off until chosen, kept and synced', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    expect(container.read(calmMotionProvider), isFalse);
    container.read(calmMotionProvider.notifier).set(true);
    expect(container.read(calmMotionProvider), isTrue);
    expect(prefs.getBool('calm_motion'), isTrue);
    expect(SyncedPreferenceKeys.isSynced('calm_motion'), isTrue);
  });

  group('burst', () {
    Future<void> pump(WidgetTester tester, {bool calm = false}) =>
        tester.pumpWidget(
          MaterialApp(
            home: HxMotionScope(
              calm: calm,
              child: const Center(
                child: SizedBox(
                  width: 120,
                  height: 120,
                  child: HxBurst(play: true),
                ),
              ),
            ),
          ),
        );

    final dots = find.byKey(const ValueKey('hx-burst-dots'));

    testWidgets('six dots once, after a short wait, then gone', (tester) async {
      await pump(tester);
      expect(dots, findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 100));
      expect(dots, findsOneWidget);
      await tester.pumpAndSettle();
      expect(dots, findsNothing);
    });

    testWidgets('no dots when motion is reduced', (tester) async {
      await pump(tester, calm: true);
      await tester.pump(const Duration(milliseconds: 300));
      expect(dots, findsNothing);
    });
  });
}
