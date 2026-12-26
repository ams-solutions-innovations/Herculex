import 'package:herculex/data/local/database.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 1RMs the member typed in themselves, in kg, one preference per exercise.
///
/// The key holds the slug (or the sync id of a custom exercise), never the
/// local row id, so the value follows the account to every device.
class OwnOneRepMaxes {
  const OwnOneRepMaxes(this._byExercise);

  factory OwnOneRepMaxes.read(SharedPreferences prefs) => OwnOneRepMaxes({
    for (final key in prefs.getKeys())
      if (key.startsWith(prefix))
        if (prefs.get(key) case final num kg when kg > 0)
          key.substring(prefix.length): kg.toDouble(),
  });

  static const prefix = 'own_1rm_';

  final Map<String, double> _byExercise;

  bool get isEmpty => _byExercise.isEmpty;

  /// Slugs and sync ids, as stored.
  Iterable<String> get exerciseKeys => _byExercise.keys;

  double? of(ExerciseCatalogData exercise) => _byExercise[_idOf(exercise)];

  /// Null takes the member's number away; the estimate counts again.
  static Future<void> save(
    SharedPreferences prefs,
    ExerciseCatalogData exercise,
    double? kg,
  ) async {
    final key = '$prefix${_idOf(exercise)}';
    if (kg == null) {
      await prefs.remove(key);
    } else {
      await prefs.setDouble(key, kg);
    }
  }

  static String _idOf(ExerciseCatalogData exercise) =>
      exercise.slug ?? exercise.syncUuid ?? exercise.name;
}
