import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Sleep page's card order, kept on this device like the dashboard's.
class SleepLayoutRepository {
  SleepLayoutRepository(this._prefs);

  static const key = 'sleep_layout_v1';

  final SharedPreferences _prefs;

  SleepCardLayout load() => SleepCardLayout.decode(_prefs.getString(key));

  Future<void> save(SleepCardLayout layout) =>
      _prefs.setString(key, layout.encode());
}
