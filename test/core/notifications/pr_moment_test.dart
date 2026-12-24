import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/core/notifications/in_app_notification_overlay.dart';
import 'package:herculex/core/notifications/in_app_notification_overlay/pr_moment_card.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

InAppNotificationItem _weightPr([String name = 'Bench Press']) =>
    InAppNotificationItem.weightPr(
      exerciseName: name,
      weightFormatted: '105 kg',
      diffFormatted: '5 kg',
    );

class _App {
  _App(this.container, this.haptics, this.taps);

  final ProviderContainer container;
  final List<Object?> haptics;
  final List<int> taps;

  InAppNotificationNotifier get notices =>
      container.read(inAppNotificationControllerProvider.notifier);
}

Future<_App> _pump(
  WidgetTester tester, {
  HxDesign design = HxDesign.sage,
  bool calm = false,
}) async {
  SharedPreferences.setMockInitialValues({'app_design': design.name});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  final haptics = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  final taps = <int>[];
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.buildTheme(
          Brightness.light,
          AppColorTheme.classicBlue,
          design,
        ),
        builder: (context, child) => HxMotionScope(
          calm: calm,
          child: InAppNotificationHost(child: child!),
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: TextButton(
              onPressed: () => taps.add(1),
              child: const Text('tick the next set'),
            ),
          ),
        ),
      ),
    ),
  );
  return _App(container, haptics, taps);
}

/// Lets the card arrive, and every one-shot drawing finish.
Future<void> _arrive(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1200));
}

/// Past the auto-close and the exit.
Future<void> _leave(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 7));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
}

final _moment = find.byType(PrMomentCard);

void main() {
  testWidgets('a weight PR in Sage shows the moment with one buzz', (
    tester,
  ) async {
    final app = await _pump(tester);
    app.notices.show(_weightPr());
    await _arrive(tester);

    expect(_moment, findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('105 kg'), findsOneWidget);
    expect(find.text('Nice'), findsOneWidget);
    expect(app.haptics, ['HapticFeedbackType.mediumImpact']);

    // Still up after five seconds, gone by itself after six.
    await tester.pump(const Duration(seconds: 4));
    expect(_moment, findsOneWidget);
    await _leave(tester);
    expect(_moment, findsNothing);
  });

  testWidgets('the next set can be ticked while the moment is up', (
    tester,
  ) async {
    final app = await _pump(tester);
    app.notices.show(_weightPr());
    await _arrive(tester);

    await tester.tap(find.text('tick the next set'));
    expect(app.taps, hasLength(1));
    expect(_moment, findsOneWidget);
    await _leave(tester);
  });

  testWidgets('Nice closes it', (tester) async {
    final app = await _pump(tester);
    app.notices.show(_weightPr());
    await _arrive(tester);

    await tester.tap(find.text('Nice'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(_moment, findsNothing);
  });

  testWidgets('two PRs from one set give one moment', (tester) async {
    final app = await _pump(tester);
    app.notices.show(_weightPr().inGroup('set-1'));
    app.notices.show(_weightPr('Second').inGroup('set-1'));
    await _arrive(tester);
    expect(_moment, findsOneWidget);

    await _leave(tester);
    expect(_moment, findsNothing);

    // The next set's record is its own moment.
    app.notices.show(_weightPr().inGroup('set-2'));
    await _arrive(tester);
    expect(_moment, findsOneWidget);
    await _leave(tester);
  });

  testWidgets('Calm motion keeps the moment, without the dots', (tester) async {
    final app = await _pump(tester, calm: true);
    app.notices.show(_weightPr());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_moment, findsOneWidget);
    expect(find.byKey(const ValueKey('hx-burst-dots')), findsNothing);
    await _leave(tester);
  });

  testWidgets('a level-up uses the normal banner', (tester) async {
    final app = await _pump(tester);
    app.notices.show(InAppNotificationItem.workoutMilestone(count: 10));
    await _arrive(tester);
    expect(_moment, findsNothing);
    expect(find.text('10 workouts'), findsOneWidget);
    await _leave(tester);
  });

  testWidgets('any PR in Standard uses the normal banner', (tester) async {
    final app = await _pump(tester, design: HxDesign.standard);
    app.notices.show(_weightPr());
    await _arrive(tester);
    expect(_moment, findsNothing);
    expect(find.text('105 kg'), findsOneWidget);
    await _leave(tester);
  });
}
