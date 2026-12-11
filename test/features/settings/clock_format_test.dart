import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/settings/presentation/widgets/clock_format_scope.dart';
import 'package:herculex/features/settings/presentation/widgets/time_format_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container(Map<String, Object> stored) async {
  SharedPreferences.setMockInitialValues(stored);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the clock format defaults to system', () async {
    final c = await _container({});
    expect(c.read(clockFormatProvider), ClockFormat.system);
  });

  test('an unknown stored id falls back to system', () async {
    final c = await _container({ClockFormatNotifier.prefsKey: '13h'});
    expect(c.read(clockFormatProvider), ClockFormat.system);
  });

  test('clock format survives a new provider container', () async {
    final first = await _container({});
    await first.read(clockFormatProvider.notifier).set(ClockFormat.twelveHour);
    final prefs = first.read(sharedPreferencesProvider);

    final second = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(second.dispose);
    expect(second.read(clockFormatProvider), ClockFormat.twelveHour);
  });

  test('clock format syncs across devices', () {
    expect(SyncedPreferenceKeys.isSynced('clock_format_v1'), isTrue);
  });

  testWidgets('ClockFormatScope makes TimeOfDay.format use 24 hours', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      ClockFormatNotifier.prefsKey: ClockFormat.twentyFourHour.id,
    });
    final prefs = await SharedPreferences.getInstance();
    late String shown;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MediaQuery(
          // A phone set to 12 hours.
          data: const MediaQueryData(),
          child: MaterialApp(
            home: ClockFormatScope(
              child: Builder(
                builder: (context) {
                  shown = const TimeOfDay(hour: 18, minute: 5).format(context);
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      ),
    );
    expect(shown, '18:05');
  });

  testWidgets('system leaves the platform setting alone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late String shown;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MediaQuery(
          data: const MediaQueryData(),
          child: MaterialApp(
            home: ClockFormatScope(
              child: Builder(
                builder: (context) {
                  shown = const TimeOfDay(hour: 18, minute: 5).format(context);
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      ),
    );
    expect(shown, '6:05 PM');
  });

  testWidgets('the Time format row saves the picked format', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const MaterialApp(home: Scaffold(body: TimeFormatTile())),
      ),
    );

    await tester.tap(find.text('24-hour'));
    await tester.pumpAndSettle();

    expect(prefs.getString(ClockFormatNotifier.prefsKey), '24h');
  });
}
