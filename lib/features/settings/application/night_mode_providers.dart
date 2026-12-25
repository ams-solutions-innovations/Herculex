import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/settings/domain/night_window.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What Auto night keeps on the phone, so the first frame of a cold start can
/// already be dark.
abstract final class NightPrefs {
  static const auto = 'theme_auto_night';
  static const zone = 'theme_night_zone';

  /// Worked out from the account's sleep, so unlike the other two it does not
  /// survive an account switch.
  static const bedtime = 'theme_night_bedtime';

  /// Whether Auto is on and the night holds at [now], from what was last
  /// stored. For the moment before any provider exists.
  static bool isNightAtStart(SharedPreferences prefs, DateTime now) =>
      (prefs.getBool(auto) ?? false) &&
      nightWindowAt(
        now,
        zone: prefs.getString(zone),
        bedtimeMinute: prefs.getInt(bedtime),
      ).contains(now);
}

/// Auto night: Sage turns dark at sunset or wind-down, whichever comes first.
/// A choice of this phone, like light/dark itself.
final autoNightProvider = StateNotifierProvider<AutoNightNotifier, bool>(
  (ref) => AutoNightNotifier(ref.watch(sharedPreferencesProvider)),
);

class AutoNightNotifier extends StateNotifier<bool> {
  AutoNightNotifier(this._prefs)
    : super(_prefs.getBool(NightPrefs.auto) ?? false);

  final SharedPreferences _prefs;

  void set(bool auto) {
    state = auto;
    unawaited(_prefs.setBool(NightPrefs.auto, auto));
  }
}

/// The phone's time zone, which is all Herculex needs to know where the sun
/// sets. Null when the platform will not say.
final deviceZoneProvider = FutureProvider<String?>((ref) async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    return null;
  }
});

/// Counts the moments the night has to be looked at again.
final nightTickProvider = StateProvider<int>((ref) => 0);

/// The zone in use: the one just read, or else the one stored.
final nightZoneProvider = Provider.autoDispose<String?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final zone = ref.watch(deviceZoneProvider).valueOrNull;
  if (zone == null) return prefs.getString(NightPrefs.zone);
  unawaited(prefs.setString(NightPrefs.zone, zone));
  return zone;
});

/// The usual bedtime in minutes after midnight, from the logged nights, or the
/// stored one until they have been read.
final nightBedtimeProvider = Provider.autoDispose<int?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final nights = ref.watch(nightFeaturesProvider).valueOrNull;
  if (nights == null) return prefs.getInt(NightPrefs.bedtime);
  final today = formatIsoDay(ref.watch(clockProvider).now());
  final minute = computeRhythm(nights, asOfIso: today).usualBedtimeMinute;
  unawaited(
    minute == null
        ? prefs.remove(NightPrefs.bedtime)
        : prefs.setInt(NightPrefs.bedtime, minute),
  );
  return minute;
});

/// The night that holds now, or the next one.
final nightWindowProvider = Provider.autoDispose<NightWindow>((ref) {
  ref.watch(nightTickProvider);
  return nightWindowAt(
    ref.watch(clockProvider).now(),
    zone: ref.watch(nightZoneProvider),
    bedtimeMinute: ref.watch(nightBedtimeProvider),
  );
});

/// Whether it is night by the clock. Holds one timer for the next change and
/// looks again when the app comes back, which may be in another zone.
final isNightNowProvider = NotifierProvider.autoDispose<NightNow, bool>(
  NightNow.new,
);

class NightNow extends AutoDisposeNotifier<bool> {
  @override
  bool build() {
    ref.watch(nightTickProvider);
    final window = ref.watch(nightWindowProvider);
    final now = ref.watch(clockProvider).now();
    final night = window.contains(now);
    final timer = Timer(
      (night ? window.end : window.start).difference(now),
      _lookAgain,
    );
    final resume = AppLifecycleListener(
      onResume: () {
        ref.invalidate(deviceZoneProvider);
        _lookAgain();
      },
    );
    ref.onDispose(() {
      timer.cancel();
      resume.dispose();
    });
    return night;
  }

  void _lookAgain() => ref.read(nightTickProvider.notifier).state++;
}
