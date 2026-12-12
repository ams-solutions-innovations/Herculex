import 'package:herculex/data/local/database.dart';

/// Enough of what is on the phone for a person to recognise whose it is, and
/// to know what deleting it costs.
class LocalDataSummary {
  const LocalDataSummary({
    required this.workouts,
    required this.meals,
    required this.weighIns,
    required this.unsynced,
  });

  final int workouts;
  final int meals;
  final int weighIns;

  /// Changes queued for upload that no account has received.
  final int unsynced;
}

Future<LocalDataSummary> readLocalDataSummary(AppDatabase db) async {
  Future<int> count(String sql) async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS n FROM $sql')
        .getSingle();
    return row.read<int>('n');
  }

  return LocalDataSummary(
    workouts: await count(
      'workout_sessions WHERE deleted_at IS NULL AND ended_at IS NOT NULL',
    ),
    meals: await count('food_entries WHERE deleted_at IS NULL'),
    weighIns: await count(
      "body_measurements WHERE deleted_at IS NULL AND metric = 'bodyweight'",
    ),
    unsynced: await count('pending_sync_ops'),
  );
}
