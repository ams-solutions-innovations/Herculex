import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// What the member decided about one of their own exercises that looks like one
/// in the catalogue.
class MergedExercise {
  const MergedExercise({
    required this.ownId,
    required this.name,
    this.slug,
    this.transfer,
    this.moved = const {},
  });

  /// Sync id of the member's exercise. It stays in the catalogue, hidden, so
  /// the merge can be undone.
  final String ownId;

  /// Its name, which imports keep using.
  final String name;

  /// The catalogue exercise it went into. Null when the member said the two
  /// are different.
  final String? slug;

  /// Sync id of the history transfer, for undo.
  final String? transfer;

  /// Rows that pointed at the member's exercise, as sync ids per table.
  final Map<String, List<String>> moved;

  bool get isMerged => slug != null;
}

/// All of those decisions, one synced preference per exercise.
class MergedExercises {
  const MergedExercises(this._byOwnId);

  factory MergedExercises.read(SharedPreferences prefs) => MergedExercises({
    for (final key in prefs.getKeys())
      if (key.startsWith(prefix))
        if (_decode(key.substring(prefix.length), prefs.get(key))
            case final merged?)
          merged.ownId: merged,
  });

  static const prefix = 'merged_exercise_';

  final Map<String, MergedExercise> _byOwnId;

  Iterable<MergedExercise> get merged =>
      _byOwnId.values.where((m) => m.isMerged);

  bool isDecided(String? ownId) => _byOwnId.containsKey(ownId);

  bool isHidden(String? ownId) => _byOwnId[ownId]?.isMerged ?? false;

  static Future<void> save(SharedPreferences prefs, MergedExercise merged) =>
      prefs.setString(
        '$prefix${merged.ownId}',
        jsonEncode({
          'name': merged.name,
          'slug': ?merged.slug,
          'transfer': ?merged.transfer,
          if (merged.moved.isNotEmpty) 'moved': merged.moved,
        }),
      );

  static Future<void> remove(SharedPreferences prefs, String ownId) =>
      prefs.remove('$prefix$ownId');

  static MergedExercise? _decode(String ownId, Object? raw) {
    if (raw is! String) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return MergedExercise(
        ownId: ownId,
        name: json['name'] as String,
        slug: json['slug'] as String?,
        transfer: json['transfer'] as String?,
        moved: {
          for (final MapEntry(:key, :value)
              in ((json['moved'] as Map<String, dynamic>?) ?? const {}).entries)
            key: (value as List).cast<String>(),
        },
      );
    } on Object {
      // Written by a newer version, or broken: the exercise simply shows.
      return null;
    }
  }
}
