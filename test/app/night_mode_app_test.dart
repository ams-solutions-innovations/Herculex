import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/app.dart';
import 'package:herculex/app/night_fade.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/router.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/settings/application/night_mode_providers.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/workouts/application/rest_timer_wear_bridge.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_clock.dart';

/// The whole app with Auto night on: what turns it dark, what holds it back
/// and what must survive the change. An unknown zone keeps night at 19:00.
void main() {
  const day = 23;
  DateTime at(int hour) => DateTime(2026, 12, day, hour);

  group('resolveBrightness', () {
    Brightness resolve({
      ThemeMode mode = ThemeMode.light,
      Brightness platform = Brightness.light,
      bool auto = true,
      bool isNight = true,
      HxDesign design = HxDesign.sage,
    }) => resolveBrightness(
      mode: mode,
      platform: platform,
      auto: auto,
      isNight: isNight,
      design: design,
    );

    test('Auto applies in Sage only', () {
      expect(resolve(), Brightness.dark);
      expect(resolve(design: HxDesign.standard), Brightness.light);
    });

    test('in Sage the clock outranks the saved mode and the phone', () {
      expect(resolve(isNight: false, mode: ThemeMode.dark), Brightness.light);
      expect(
        resolve(
          isNight: false,
          mode: ThemeMode.system,
          platform: Brightness.dark,
        ),
        Brightness.light,
      );
    });

    test('without Auto the saved mode decides, as before', () {
      expect(resolve(auto: false), Brightness.light);
      expect(
        resolve(auto: false, mode: ThemeMode.system, platform: Brightness.dark),
        Brightness.dark,
      );
    });
  });

  late FakeClock clock;
  late AppDatabase db;
  late ProviderContainer container;

  Future<void> frames(WidgetTester tester, [int count = 10]) async {
    for (var i = 0; i < count; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> boot(
    WidgetTester tester, {
    required DateTime now,
    bool calm = false,
  }) async {
    // A load the previous test's app never finished would be waited on here.
    rootBundle.clear();
    clock = FakeClock(now);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({
      'herculex.profile': const Profile(
        goal: FitnessGoal.muscleGain,
        activityLevel: ActivityLevel.lightlyActive,
        ageYears: 30,
        weightKg: 80,
        heightCm: 180,
        sex: BiologicalSex.male,
      ).encode(),
      'app_design': 'sage',
      'theme_mode': 'light',
      NightPrefs.auto: true,
      NightPrefs.zone: 'Mars/Olympus',
      'calm_motion': calm,
    });
    final prefs = await SharedPreferences.getInstance();
    for (final name in const [
      'com.ams.herculex/widget',
      'dev.fluttercommunity.plus/connectivity_status',
      'dev.fluttercommunity.plus/connectivity',
      'com.example.herculex/wear',
      'plugins.flutter.io/quick_actions',
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(name),
        (call) async => name.endsWith('/connectivity') ? ['wifi'] : null,
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
          deviceZoneProvider.overrideWith((ref) async => 'Mars/Olympus'),
          // No watch here; their late syncs would outlive the test.
          wearSyncControllerProvider.overrideWith((ref) {}),
          wearWorkoutSyncControllerProvider.overrideWith((ref) {}),
          restTimerWearBridgeProvider.overrideWith((ref) {}),
        ],
        child: const HerculexApp(),
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(HerculexApp)),
    );
  }

  Future<void> shutDown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 20);
    await tester.pump(const Duration(seconds: 8));
    await tester.runAsync(db.close);
  }

  /// Database work started on the test's clock only finishes while frames are
  /// pumped; awaiting it directly would wait forever. The app's own startup
  /// writes go first, and they read assets, so it can take a while.
  Future<T> complete<T>(WidgetTester tester, Future<T> work) async {
    T? result;
    var done = false;
    work.then((value) {
      result = value;
      done = true;
    });
    for (var i = 0; i < 2000 && !done; i++) {
      await frames(tester, 1);
    }
    expect(done, isTrue, reason: 'the database work did not finish');
    return result as T;
  }

  Brightness brightness() =>
      Theme.of(rootNavigatorKey.currentContext!).brightness;

  /// What the night timer does when its time comes.
  Future<void> moveTo(WidgetTester tester, DateTime now) async {
    clock.set(now);
    container.read(nightTickProvider.notifier).state++;
    await frames(tester, 4);
  }

  Future<void> openForm(WidgetTester tester) async {
    rootNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: TextField(key: Key('weight'))),
      ),
    );
    await frames(tester);
  }

  Future<void> settleFade(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 50));
  }

  const fade = Key('night-fade');

  testWidgets('the first frame after a cold start at night is dark', (
    tester,
  ) async {
    await boot(tester, now: at(22));
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(find.byKey(fade), findsNothing);
    await frames(tester, 20);
    expect(brightness(), Brightness.dark);
    await shutDown(tester);
  });

  testWidgets('sunset during a workout waits until it ends', (tester) async {
    await boot(tester, now: at(18));
    await frames(tester, 30);
    final sessions = container.read(workoutsRepositoryProvider);
    final id = await complete(tester, sessions.startSession());
    await openForm(tester);
    await tester.enterText(find.byKey(const Key('weight')), '82.5');
    FocusManager.instance.primaryFocus?.unfocus();
    await frames(tester);

    await moveTo(tester, at(20));
    expect(brightness(), Brightness.light);
    expect(find.text('82.5'), findsOneWidget);

    await complete(tester, sessions.endSession(id));
    await frames(tester);
    expect(brightness(), Brightness.dark);
    expect(find.text('82.5'), findsOneWidget);
    await settleFade(tester);
    await shutDown(tester);
  });

  testWidgets('an open sheet delays the switch', (tester) async {
    await boot(tester, now: at(18));
    await frames(tester, 30);
    showModalBottomSheet<void>(
      context: rootNavigatorKey.currentContext!,
      builder: (_) => const SizedBox(height: 120, child: Text('sheet')),
    );
    await frames(tester);

    await moveTo(tester, at(20));
    expect(brightness(), Brightness.light);

    rootNavigatorKey.currentState!.pop();
    await frames(tester);
    expect(brightness(), Brightness.dark);
    await settleFade(tester);
    await shutDown(tester);
  });

  testWidgets('the fade starts only once a closed dialog is gone', (
    tester,
  ) async {
    await boot(tester, now: at(18));
    await frames(tester, 30);
    unawaited(
      showDialog<void>(
        context: rootNavigatorKey.currentContext!,
        builder: (_) => const AlertDialog(content: Text('finished?')),
      ),
    );
    await frames(tester);
    await moveTo(tester, at(20));
    expect(brightness(), Brightness.light);

    rootNavigatorKey.currentState!.pop();
    // One frame at a time through the dialog's closing animation.
    for (var i = 0; i < 40 && find.byKey(fade).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byKey(fade), findsOneWidget);
    expect(find.text('finished?'), findsNothing);
    await settleFade(tester);
    await shutDown(tester);
  });

  testWidgets('a focused field delays the switch', (tester) async {
    await boot(tester, now: at(18));
    await frames(tester, 30);
    await openForm(tester);
    await tester.enterText(find.byKey(const Key('weight')), '82.5');
    await frames(tester);

    await moveTo(tester, at(20));
    expect(brightness(), Brightness.light);

    FocusManager.instance.primaryFocus?.unfocus();
    await frames(tester);
    expect(brightness(), Brightness.dark);
    expect(find.text('82.5'), findsOneWidget);
    await settleFade(tester);
    await shutDown(tester);
  });

  testWidgets('the open page and tab survive the switch', (tester) async {
    await boot(tester, now: at(18));
    await frames(tester, 30);
    container.read(mainTabIndexProvider.notifier).state = MainTab.sleep.index;
    await openForm(tester);

    await moveTo(tester, at(20));
    expect(brightness(), Brightness.dark);
    expect(find.byKey(const Key('weight')), findsOneWidget);
    expect(container.read(mainTabIndexProvider), MainTab.sleep.index);
    await settleFade(tester);
    await shutDown(tester);
  });

  for (final calm in [false, true]) {
    final length = calm ? 200 : 1800;
    testWidgets('the fade takes $length ms${calm ? ' in Calm motion' : ''}', (
      tester,
    ) async {
      await boot(tester, now: at(18), calm: calm);
      await frames(tester, 30);
      clock.set(at(20));
      container.read(nightTickProvider.notifier).state++;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byKey(fade), findsOneWidget);

      await tester.pump(Duration(milliseconds: length - 100));
      expect(find.byKey(fade), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.byKey(fade), findsNothing);
      await shutDown(tester);
    });
  }

  testWidgets('turning Auto off puts the saved mode back at once', (
    tester,
  ) async {
    await boot(tester, now: at(22));
    await frames(tester, 30);
    expect(brightness(), Brightness.dark);

    container.read(autoNightProvider.notifier).set(false);
    await frames(tester);
    expect(brightness(), Brightness.light);
    expect(find.byKey(fade), findsNothing);
    await shutDown(tester);
  });
}
