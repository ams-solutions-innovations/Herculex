import 'package:drift/drift.dart';

/// Indexes behind the "what did I lift last time" reads, which run during a
/// workout. Created on every open, not in a migration: a new install never
/// runs the old step that indexed the foreign keys, and that step never
/// covered sets.
Future<void> ensureHistoryIndexes(DatabaseConnectionUser db) async {
  const columns = [
    ('set_entries', 'workout_exercise_id'),
    ('workout_exercises', 'exercise_id'),
    ('workout_exercises', 'session_id'),
  ];
  for (final (table, column) in columns) {
    // Old test fixtures carry only the tables their migration touches.
    final present = await db
        .customSelect(
          'SELECT 1 FROM pragma_table_info(?) WHERE name = ?',
          variables: [Variable(table), Variable(column)],
        )
        .get();
    if (present.isEmpty) continue;
    await db.customStatement(
      'CREATE INDEX IF NOT EXISTS idx_fk_${table}_$column ON $table ($column)',
    );
  }
}
