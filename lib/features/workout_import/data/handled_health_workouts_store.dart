import 'package:shared_preferences/shared_preferences.dart';

/// Health records the user has already added or dismissed, so the Home card
/// does not offer them again (after an undo or a delete, too). The import
/// screen still lists whatever is missing.
class HandledHealthWorkoutsStore {
  static const _key = 'handled_health_workouts_v1';

  /// Far more than the card's 7 days can hold; keeps the list from growing.
  static const _limit = 300;

  final SharedPreferences _prefs;
  const HandledHealthWorkoutsStore(this._prefs);

  Set<String> ids() => {...?_prefs.getStringList(_key)};

  Future<void> add(Iterable<String> handled) async {
    final all = {...ids(), ...handled}.toList();
    await _prefs.setStringList(
      _key,
      all.length <= _limit ? all : all.sublist(all.length - _limit),
    );
  }
}
