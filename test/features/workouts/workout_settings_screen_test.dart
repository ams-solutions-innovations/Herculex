import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:herculex/features/workouts/application/workout_options_providers.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_settings_sheet.dart';
import 'package:herculex/features/workouts/presentation/views/workout_settings_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Settings → Workouts and the in-workout sheet are two doors into the same
/// options: they read and write the same stored values.
void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<ProviderContainer> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(home: Scaffold(body: screen)),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
  }

  Finder switchOf(String label) => find.descendant(
    of: find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
    matching: find.byType(Switch),
  );

  bool switchValue(WidgetTester tester, String label) =>
      tester.widget<Switch>(switchOf(label).first).value;

  const surfaces = <String, Widget>{
    'the Settings screen': WorkoutSettingsView(),
    'the in-workout sheet': WorkoutSettingsSheet(),
  };

  for (final MapEntry(key: name, value: screen) in surfaces.entries) {
    group(name, () {
      testWidgets('shows the stored values', (tester) async {
        await prefs.setBool(rpeEnabledPrefsKey, false);
        await prefs.setBool(checkSetSoundPrefsKey, true);
        await pump(tester, screen);

        expect(switchValue(tester, 'RPE'), isFalse);
        expect(switchValue(tester, 'Check-set sound'), isTrue);
        expect(switchValue(tester, 'Live PR alert'), isTrue);
        expect(switchValue(tester, 'Superset auto-scroll'), isTrue);
      });

      testWidgets('writes the value the other one reads', (tester) async {
        final container = await pump(tester, screen);

        await tester.tap(switchOf('RPE'));
        await tester.pump();
        await tester.tap(switchOf('Superset auto-scroll'));
        await tester.pump();
        await tester.tap(switchOf('Live PR alert'));
        await tester.pump();
        await tester.tap(switchOf('Check-set sound'));
        await tester.pump();

        expect(container.read(rpeEnabledProvider), isFalse);
        expect(container.read(supersetAutoScrollProvider), isFalse);
        expect(container.read(livePrAlertProvider), isFalse);
        expect(container.read(checkSetSoundProvider), isTrue);
        expect(prefs.getBool(rpeEnabledPrefsKey), isFalse);
        expect(prefs.getBool(supersetAutoScrollPrefsKey), isFalse);
        expect(prefs.getBool(livePrAlertPrefsKey), isFalse);
        expect(prefs.getBool(checkSetSoundPrefsKey), isTrue);
      });
    });
  }

  testWidgets('a change made on the screen shows up in the sheet', (
    tester,
  ) async {
    await pump(tester, const WorkoutSettingsView());
    await tester.tap(switchOf('RPE'));
    await tester.pump();

    // A fresh app session on the same stored values opens the other door.
    await pump(tester, const WorkoutSettingsSheet());
    expect(switchValue(tester, 'RPE'), isFalse);
  });

  group('sync', () {
    test('the behaviour toggles and first weekday follow the account', () {
      for (final key in [
        rpeEnabledPrefsKey,
        supersetAutoScrollPrefsKey,
        livePrAlertPrefsKey,
        FirstWeekdayNotifier.prefsKey,
      ]) {
        expect(SyncedPreferenceKeys.isSynced(key), isTrue, reason: key);
      }
    });

    test('sounds and volume stay on this phone', () {
      for (final key in [
        checkSetSoundPrefsKey,
        RestTimerSoundNotifier.prefsKey,
        WorkoutSoundVolumeNotifier.prefsKey,
      ]) {
        expect(SyncedPreferenceKeys.isSynced(key), isFalse, reason: key);
      }
    });
  });
}
