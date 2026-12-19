import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:herculex/features/sleep/domain/wake_alarm.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the alarm that is set, so the page can show it after a restart
/// and take it back. The phone keeps the alarm itself; this keeps what the
/// person chose.
///
/// On this device only, like the evening tags: the keys are not in
/// `SyncedPreferenceKeys`.
class WakeAlarmStore {
  WakeAlarmStore(this._prefs);

  static const key = 'wake_alarm_v1';
  static const ownMinuteKey = 'wake_alarm_own_minute_v1';

  final SharedPreferences _prefs;

  /// The alarm that is still to come at [now], or null.
  WakeAlarmSetting? read(DateTime now) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final mode = WakeAlarmMode.values.asNameMap()[json['mode']];
      final alarm = json['alarm'];
      if (mode == null || alarm is! int) return null;
      final windDown = json['windDown'];
      final setting = WakeAlarmSetting(
        alarm: DateTime.fromMillisecondsSinceEpoch(alarm),
        mode: mode,
        windDownAt: windDown is int
            ? DateTime.fromMillisecondsSinceEpoch(windDown)
            : null,
      );
      return setting.alarm.isAfter(now) ? setting : null;
    } on FormatException catch (e) {
      debugPrint('WakeAlarmStore: unreadable setting ($e)');
      return null;
    } on TypeError catch (e) {
      debugPrint('WakeAlarmStore: unreadable setting ($e)');
      return null;
    }
  }

  Future<void> save(WakeAlarmSetting setting) => _prefs.setString(
    key,
    jsonEncode({
      'alarm': setting.alarm.millisecondsSinceEpoch,
      'mode': setting.mode.name,
      'windDown': setting.windDownAt?.millisecondsSinceEpoch,
    }),
  );

  Future<void> clear() => _prefs.remove(key);

  /// The wake time the person picked last, as minutes after midnight, so the
  /// picker opens where they left it.
  int? get ownMinuteOfDay => _prefs.getInt(ownMinuteKey);

  Future<void> saveOwnMinuteOfDay(int minute) =>
      _prefs.setInt(ownMinuteKey, minute);
}
