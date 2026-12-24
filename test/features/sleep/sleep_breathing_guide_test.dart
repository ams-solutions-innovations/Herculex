// The guided 4-7-8: it waits for Start, says what to do, counts each part
// down, buzzes once at each change and stops by itself after four rounds.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_wind_down_view.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_breathing_guide.dart';

Future<List<Object?>> _pump(
  WidgetTester tester, {
  bool calm = false,
  double textScale = 1,
}) async {
  final buzzes = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') buzzes.add(call.arguments);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: HxMotionScope(calm: calm, child: child!),
      ),
      home: const SleepWindDownView(),
    ),
  );
  return buzzes;
}

Future<void> _start(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Start'));
  await tester.tap(find.text('Start'));
  // The first tick.
  await tester.pump();
}

Future<void> _wait(WidgetTester tester, num seconds) =>
    tester.pump(Duration(microseconds: (seconds * 1e6).round()));

double _ring(WidgetTester tester) => tester
    .widget<Transform>(find.byKey(const ValueKey('breathing-ring')))
    .transform
    .storage[0];

void _says(String heading, String line) {
  expect(find.text(heading), findsOneWidget, reason: heading);
  expect(find.text(line), findsOneWidget, reason: line);
}

const _ready = 'Sit or lie down. Rest your tongue behind your top teeth.';
const _in = 'Quietly, through your nose.';
const _hold = 'Keep still. Let your shoulders drop.';
const _out = 'Slowly, through your mouth, with a soft whoosh.';
const _done = 'Breathe normally. Ready for bed.';

void main() {
  testWidgets('waits for Start', (tester) async {
    final buzzes = await _pump(tester);
    _says('Ready when you are', _ready);
    expect(
      find.text('Light-headed? Stop and breathe normally.'),
      findsOneWidget,
    );
    expect(_ring(tester), closeTo(SleepBreathingGuide.smallestScale, 1e-6));

    await _wait(tester, 30);
    _says('Ready when you are', _ready);
    expect(tester.hasRunningAnimations, isFalse);
    expect(buzzes, isEmpty);
  });

  testWidgets('guides in, hold and out, counting down', (tester) async {
    final buzzes = await _pump(tester);
    await _start(tester);

    _says('Breathe in', _in);
    expect(find.text('Round 1 of 4'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(buzzes, ['HapticFeedbackType.lightImpact']);
    for (final left in ['3', '2', '1']) {
      await _wait(tester, 1);
      expect(find.text(left), findsOneWidget);
    }

    await _wait(tester, 1.05);
    _says('Hold', _hold);
    expect(find.text('7'), findsOneWidget);
    expect(_ring(tester), closeTo(1, 1e-3));
    expect(buzzes, hasLength(2));

    await _wait(tester, 7);
    _says('Breathe out', _out);
    expect(find.text('8'), findsOneWidget);
    expect(buzzes, hasLength(3));

    await _wait(tester, 8);
    _says('Breathe in', _in);
    expect(find.text('Round 2 of 4'), findsOneWidget);
    expect(buzzes, hasLength(4));
  });

  testWidgets('stops by itself after four rounds', (tester) async {
    final buzzes = await _pump(tester);
    await _start(tester);
    for (var i = 0; i < 77; i++) {
      await _wait(tester, 1);
    }

    _says('Done', _done);
    expect(find.text('Start'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    expect(_ring(tester), closeTo(SleepBreathingGuide.smallestScale, 1e-6));
    // Twelve parts, then Done.
    expect(buzzes, hasLength(13));
    await _wait(tester, 30);
    expect(buzzes, hasLength(13));
  });

  testWidgets('Stop goes back to the beginning, quietly', (tester) async {
    final buzzes = await _pump(tester);
    await _start(tester);
    await _wait(tester, 6);
    await tester.ensureVisible(find.text('Stop'));
    await tester.tap(find.text('Stop'));
    await tester.pump();

    _says('Ready when you are', _ready);
    final said = buzzes.length;
    await _wait(tester, 30);
    expect(buzzes, hasLength(said));
  });

  testWidgets('waits, silent, while the app is in the background', (
    tester,
  ) async {
    final buzzes = await _pump(tester);
    await _start(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await _wait(tester, 30);
    expect(buzzes, hasLength(1));
    expect(tester.hasRunningAnimations, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    _says('Breathe in', _in);
    await _wait(tester, 4.1);
    _says('Hold', _hold);
  });

  for (final (name, calm, phone) in [
    ('Calm motion', true, false),
    ('the phone reducing motion', false, true),
  ]) {
    testWidgets('with $name the ring is still and the rest goes on', (
      tester,
    ) async {
      if (phone) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(
              disableAnimations: true,
              reduceMotion: true,
            );
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      final buzzes = await _pump(tester, calm: calm);
      await _start(tester);
      final at = _ring(tester);
      await _wait(tester, 2);
      expect(_ring(tester), at);
      expect(find.text('2'), findsOneWidget);
      await _wait(tester, 2.1);
      _says('Hold', _hold);
      expect(_ring(tester), at);
      expect(buzzes, hasLength(2));
    });
  }

  testWidgets('a screen reader hears each part once, not every second', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    await _start(tester);

    String heard() => tester
        .getSemantics(find.byKey(const ValueKey('breathing-words')))
        .label;
    final first = heard();
    expect(first, 'Breathe in. $_in');
    await _wait(tester, 2);
    expect(heard(), first);
    // The count is for the eyes only.
    expect(find.bySemanticsLabel('2'), findsNothing);
    await _wait(tester, 2.1);
    expect(heard(), 'Hold. $_hold');
    semantics.dispose();
  });

  testWidgets('fits at 200% text on a small phone', (tester) async {
    tester.view.physicalSize = const Size(960, 1704);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _pump(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    await _start(tester);
    for (var i = 0; i < 20; i++) {
      await _wait(tester, 1);
      expect(tester.takeException(), isNull);
    }
  });
}
