import 'package:drift/drift.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_import/domain/hevy_routine.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';

/// Templates made from imported Hevy workouts.
class HevyRoutinesRepository {
  final AppDatabase _db;
  final TemplatesRepository _templates;

  HevyRoutinesRepository(this._db, this._templates);

  /// [read], again whenever sessions or templates change.
  Stream<HevyRoutines> watch() async* {
    yield await read();
    yield* _db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            _db.workoutSessions,
            _db.workoutTemplates,
          ]),
        )
        .asyncMap((_) => read());
  }

  Future<HevyRoutines> read() async {
    final sessions =
        await (_db.select(_db.workoutSessions)
              ..where((t) => t.deletedAt.isNull() & t.endedAt.isNotNull())
              ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
            .get();
    final templates = await (_db.select(
      _db.workoutTemplates,
    )..where((t) => t.deletedAt.isNull())).get();
    final saved = {for (final t in templates) _key(t.name)};

    final newest = <String, WorkoutSessionData>{};
    final times = <String, int>{};
    for (final session in sessions) {
      if (importSourceOf(session.notes) != ImportSource.hevy) continue;
      final key = _key(session.name ?? '');
      if (key.isEmpty) continue;
      newest.putIfAbsent(key, () => session);
      times[key] = (times[key] ?? 0) + 1;
    }

    final offered = <HevyRoutine>[];
    var alreadyTemplates = 0;
    for (final MapEntry(:key, value: session) in newest.entries) {
      if (saved.contains(key)) {
        alreadyTemplates++;
        continue;
      }
      final exercises = await (_db.select(
        _db.workoutExercises,
      )..where((t) => t.sessionId.equals(session.id))).get();
      if (exercises.isEmpty) continue;
      offered.add(
        HevyRoutine(
          title: session.name!.trim(),
          sessionId: session.id,
          lastDone: session.startedAt,
          times: times[key]!,
          exercises: exercises.length,
        ),
      );
    }
    return HevyRoutines(
      offered: List.unmodifiable(offered),
      alreadyTemplates: alreadyTemplates,
    );
  }

  Future<void> saveAsTemplates(List<HevyRoutine> routines) async {
    for (final routine in routines) {
      final id = await _templates.saveSessionAsTemplate(
        routine.sessionId,
        routine.title,
      );
      // The import marker describes a session, not a routine.
      final template = await (_db.select(
        _db.workoutTemplates,
      )..where((t) => t.id.equals(id))).getSingle();
      final notes = template.notes?.split('\n').skip(1).join('\n').trim();
      await (_db.update(
        _db.workoutTemplates,
      )..where((t) => t.id.equals(id))).write(
        WorkoutTemplatesCompanion(
          notes: Value(notes == null || notes.isEmpty ? null : notes),
        ),
      );
    }
  }

  static String _key(String title) => title.trim().toLowerCase();
}
