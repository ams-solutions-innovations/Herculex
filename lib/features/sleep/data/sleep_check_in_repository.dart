import 'dart:async';
import 'dart:convert';

import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The morning ratings, kept on this device only, one per night's `dateIso`.
///
/// Like the evening tags, the keys are not in `SyncedPreferenceKeys`, so they
/// never sync, and they are not device-scoped, so they leave the phone with the
/// account they belong to.
class SleepCheckInRepository {
  SleepCheckInRepository(this._prefs);

  static const keyPrefix = 'sleep_check_in_v1_';

  /// The last morning the user chose "Skip for today".
  static const skippedKey = 'sleep_check_in_skipped_v1';

  final SharedPreferences _prefs;
  final _changes = StreamController<void>.broadcast();

  /// Fires after every write made through this repository.
  Stream<void> get changes => _changes.stream;

  SleepCheckIn? forDate(String dateIso) {
    final raw = _prefs.getString('$keyPrefix$dateIso');
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return SleepCheckIn.fromJson(dateIso, decoded);
    } on FormatException {
      return null;
    }
  }

  Future<void> save(SleepCheckIn checkIn) async {
    await _prefs.setString(
      '$keyPrefix${checkIn.dateIso}',
      jsonEncode(checkIn.toJson()),
    );
    _notify();
  }

  /// Saves a rating on its own, keeping any reasons and note already there.
  Future<void> saveMood(String dateIso, SleepMood mood, DateTime at) => save(
    forDate(dateIso)?.rated(mood, at) ??
        SleepCheckIn(dateIso: dateIso, mood: mood, savedAt: at),
  );

  /// The rated nights on or after [fromIso], by their `dateIso`.
  Map<String, SleepCheckIn> allSince(String fromIso) {
    final byNight = <String, SleepCheckIn>{};
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith(keyPrefix)) continue;
      final dateIso = key.substring(keyPrefix.length);
      if (dateIso.compareTo(fromIso) < 0) continue;
      final checkIn = forDate(dateIso);
      if (checkIn != null) byNight[dateIso] = checkIn;
    }
    return byNight;
  }

  Future<void> delete(String dateIso) async {
    await _prefs.remove('$keyPrefix$dateIso');
    _notify();
  }

  Future<void> skip(String dateIso) async {
    await _prefs.setString(skippedKey, dateIso);
    _notify();
  }

  bool isSkipped(String dateIso) => _prefs.getString(skippedKey) == dateIso;

  /// Rated or skipped: nothing left to ask about this night.
  bool isSettled(String dateIso) =>
      forDate(dateIso) != null || isSkipped(dateIso);

  /// Reads what the notification isolate wrote: it saves straight to disk,
  /// behind this isolate's cache.
  Future<void> reloadFromDisk() async {
    await _prefs.reload();
    _notify();
  }

  void dispose() => _changes.close();

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }
}
