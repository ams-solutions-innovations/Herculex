import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/labs/data/labs_data_source.dart';
import 'package:herculex/features/labs/data/labs_repository.dart';
import 'package:herculex/features/labs/domain/labs_engine.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/supplements/domain/supplement.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

/// Twelve weeks, so trends and associations both come out, with the raw keys a
/// title could pick up: an equipment variant, two set types and two preset
/// supplements (one of them since removed from the tracker).
final _start = DateTime(2026, 1, 5);
final _end = DateTime(2026, 3, 30);

DateTime _week(int week) => DateTime(2026, 1, 5 + week * 7);

Future<void> _seed(AppDatabase db, LabsRepository repo) async {
  await repo.prefs.setString(
    'supplements_config_v1',
    Supplement.listToJson([
      const Supplement(
        id: 'preset_creatine',
        name: 'Creatine',
        presetKey: 'creatine',
        doseAmount: 5,
        doseUnit: 'g',
      ),
    ]),
  );
  final exercise = await db
      .into(db.exerciseCatalog)
      .insert(
        ExerciseCatalogCompanion.insert(
          name: 'Test press',
          slug: const Value('labs-title-press'),
          primaryMuscle: 'Chest',
          equipment: 'Machine',
          mechanics: 'compound',
          force: 'push',
          plane: 'horizontal',
          modality: const Value('machine_plate'),
        ),
      );
  await db
      .into(db.exerciseMuscles)
      .insert(
        ExerciseMusclesCompanion.insert(
          exerciseId: exercise,
          muscle: 'Front Delts',
          role: 'primary',
        ),
      );
  for (var week = 0; week < 12; week++) {
    final day = _week(week);
    await db
        .into(db.healthSamples)
        .insert(
          HealthSamplesCompanion.insert(
            dateIso: labsDate(day),
            kind: 'sleep_hours',
            value: 6 + (week % 3) * 0.7,
          ),
        );
    await db
        .into(db.bodyMeasurements)
        .insert(
          BodyMeasurementsCompanion.insert(
            dateIso: labsDate(day),
            metric: 'bodyweight',
            value: 80 + (week % 4) * 0.3,
          ),
        );
    final session = await db
        .into(db.workoutSessions)
        .insert(
          WorkoutSessionsCompanion.insert(
            startedAt: day.add(const Duration(hours: 18)),
            endedAt: Value(day.add(const Duration(hours: 19))),
          ),
        );
    final entry = await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            sessionId: session,
            exerciseId: exercise,
            orderIndex: 0,
          ),
        );
    var index = 0;
    for (final type in ['standard', 'standard', 'rest_pause', 'myo_reps']) {
      await db
          .into(db.setEntries)
          .insert(
            SetEntriesCompanion.insert(
              workoutExerciseId: entry,
              setIndex: index++,
              weightKg: 60.0 + (week % 5),
              reps: 8,
              rpeX10: const Value(80),
              setType: Value(type),
              isCompleted: const Value(true),
            ),
          );
    }
    final morning = day.add(const Duration(hours: 8));
    await LabsRepository.recordIntake(
      repo.prefs,
      'preset_creatine',
      week % 3 != 0,
      morning,
      recordedAt: morning,
    );
    // A tick from before intakes were recorded, for a product no longer
    // in the tracker: only its id is known.
    await repo.prefs.setString(
      'supplements_taken_${labsDate(DateTime(2026, 1, 6 + week * 7))}',
      jsonEncode(['preset_omega3']),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('no title shows a stored key or a bracketed id', () async {
    final db = await openTestDatabase();
    SharedPreferences.setMockInitialValues({});
    final repo = LabsRepository(await SharedPreferences.getInstance());
    final off = OpenFoodFactsClient();
    addTearDown(() async {
      off.dispose();
      await repo.changes.close();
      await db.close();
    });
    await repo.saveConsent(
      LabsConsent(
        enabled: true,
        history: true,
        categories: LabsCategory.values.toSet(),
        since: DateTime(2025, 12),
      ),
    );
    await _seed(db, repo);

    final source = LabsDataSource(
      db,
      NutritionRepository(db, off, const SystemClock()),
      repo,
    );
    final titles = LabsEngine.analyze(
      await source.load(_end),
      LabsPeriod(_start, _end),
      LabsCategory.values.toSet(),
    ).map((f) => f.title).toList();

    // The fixture reaches every branch, so an empty run cannot pass.
    for (final expected in [
      'Working sets by technique · Rest-Pause',
      'Working sets by technique · Myo Reps',
      'Machine (Plate-Loaded)',
      'Recorded supplement dose · Creatine · g',
      'Sleep & comparable strength · Test press',
      'Creatine & comparable strength',
      'Omega',
    ]) {
      expect(titles, contains(contains(expected)));
    }
    expect(titles.where(RegExp(r'[_\[\]]').hasMatch).toList(), isEmpty);
  });
}
