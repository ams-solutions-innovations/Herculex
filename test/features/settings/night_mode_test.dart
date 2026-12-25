import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/solar_times.dart';
import 'package:herculex/features/settings/application/night_mode_providers.dart';
import 'package:herculex/features/settings/domain/night_window.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';

// An unknown zone gives the fixed 19:00–07:00, whatever zone runs the tests.
const _nowhere = 'Mars/Olympus';

DateTime _at(int hour, int minute, {int day = 23}) =>
    DateTime(2026, 12, day, hour, minute);

void main() {
  group('the night window', () {
    test('starts at wind-down when it comes before sunset', () {
      final window = nightWindow(sunset: _at(20, 57), windDown: _at(20, 30));
      expect(window.start, _at(20, 30));
      expect(window.startsAtWindDown, isTrue);
    });

    test('starts at sunset when that comes first, or no bedtime is known', () {
      expect(
        nightWindow(sunset: _at(16, 20), windDown: _at(22, 15)).start,
        _at(16, 20),
      );
      final unknown = nightWindow(sunset: _at(16, 20));
      expect(unknown.start, _at(16, 20));
      expect(unknown.startsAtWindDown, isFalse);
    });

    test('runs past midnight and ends in the morning', () {
      final window = nightWindow(sunset: _at(16, 20));
      expect(window.contains(_at(2, 0, day: 24)), isTrue);
      expect(window.end, _at(7, 0, day: 24));
      expect(window.contains(window.end), isFalse);
      expect(window.contains(_at(16, 19)), isFalse);
    });

    test('falls back to 19:00–07:00 without a known zone', () {
      final window = nightWindowAt(_at(12, 0), zone: _nowhere);
      expect(window.start, _at(19, 0));
      expect(window.end, _at(7, 0, day: 24));
      expect(nightWindowAt(_at(12, 0)), window);
    });

    test('in the small hours the night is the one that began yesterday', () {
      final window = nightWindowAt(_at(2, 0, day: 24), zone: _nowhere);
      expect(window.start, _at(19, 0));
    });

    test('stays on after wind-down has passed', () {
      // Bed at 19:30, so wind-down is 18:45, before the 19:00 fallback.
      final window = nightWindowAt(
        _at(18, 50),
        zone: _nowhere,
        bedtimeMinute: 19 * 60 + 30,
      );
      expect(window.start, _at(18, 45));
      expect(window.contains(_at(18, 50)), isTrue);
    });

    test('a bedtime after midnight winds down the evening before', () {
      final window = nightWindowAt(
        _at(12, 0),
        zone: _nowhere,
        bedtimeMinute: 30,
      );
      // 23:45 is later than 19:00, so the sun still decides.
      expect(window.start, _at(19, 0));
    });

    test('both DST change days follow the sun', () {
      for (final day in [DateTime(2026, 10, 25), DateTime(2027, 3, 28)]) {
        final noon = DateTime(day.year, day.month, day.day, 12);
        final window = nightWindowAt(noon, zone: 'Europe/Ljubljana');
        final sun = solarTimes(day, lat: 46.05, lon: 14.52)!;
        expect(
          window.start.difference(sun.sunset).inMinutes.abs(),
          lessThanOrEqualTo(1),
        );
        expect(
          window.end.difference(window.start).inHours,
          inInclusiveRange(10, 14),
        );
      }
    });
  });

  group('providers', () {
    late SharedPreferences prefs;
    late FakeClock clock;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      clock = FakeClock(_at(12, 0));
    });

    ProviderContainer container({
      String? zone = _nowhere,
      Stream<List<NightFeatures>>? nights,
    }) {
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(clock),
          deviceZoneProvider.overrideWith((ref) async => zone),
          nightFeaturesProvider.overrideWith(
            (ref) => nights ?? Stream.value(const []),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('Auto is off until chosen, and remembered on this phone', () {
      final c = container();
      expect(c.read(autoNightProvider), isFalse);
      c.read(autoNightProvider.notifier).set(true);
      expect(prefs.getBool(NightPrefs.auto), isTrue);
      expect(container().read(autoNightProvider), isTrue);
    });

    testWidgets('night comes on at its time and goes off in the morning', (
      t,
    ) async {
      final c = container();
      final seen = <bool>[];
      c.listen(
        isNightNowProvider,
        (_, night) => seen.add(night),
        fireImmediately: true,
      );
      await t.pump();
      expect(seen.last, isFalse);

      clock.set(_at(19, 0));
      await t.pump(const Duration(hours: 7));
      await t.pump();
      expect(seen.last, isTrue);

      clock.set(_at(7, 0, day: 24));
      await t.pump(const Duration(hours: 12));
      await t.pump();
      expect(seen.last, isFalse);
      c.dispose();
    });

    testWidgets('coming back to the app reads the clock again', (t) async {
      final c = container();
      c.listen(isNightNowProvider, (_, _) {});
      await t.pump();
      clock.set(_at(22, 0));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(c.read(isNightNowProvider), isTrue);
      c.dispose();
      await t.pump(const Duration(milliseconds: 1));
    });

    test('a new zone moves the night', () async {
      var zone = 'Europe/Ljubljana';
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          clockProvider.overrideWithValue(clock),
          deviceZoneProvider.overrideWith((ref) async => zone),
          nightFeaturesProvider.overrideWith((ref) => Stream.value(const [])),
        ],
      );
      addTearDown(c.dispose);
      c.listen(nightWindowProvider, (_, _) {});
      await c.read(deviceZoneProvider.future);
      final home = c.read(nightWindowProvider).start;

      zone = 'America/New_York';
      c.invalidate(deviceZoneProvider);
      await c.read(deviceZoneProvider.future);
      expect(c.read(nightWindowProvider).start, isNot(home));
      // The first frame of the next start reads it from here.
      expect(prefs.getString(NightPrefs.zone), 'America/New_York');
    });

    test('the stored bedtime holds until the nights are read', () async {
      await prefs.setInt(NightPrefs.bedtime, 19 * 60 + 30);
      final c = container(nights: const Stream.empty());
      c.listen(nightWindowProvider, (_, _) {});
      await c.read(deviceZoneProvider.future);
      expect(c.read(nightWindowProvider).start, _at(18, 45));
    });
  });
}
