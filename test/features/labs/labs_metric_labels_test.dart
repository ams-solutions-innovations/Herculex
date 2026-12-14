import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/labs/data/labs_data_source.dart';
import 'package:herculex/features/labs/data/labs_repository.dart';
import 'package:herculex/features/labs/domain/labs_engine.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

/// Keys that carry a name the user typed: they are labelled by that name.
bool _isNamedByUser(String metric) =>
    metric.startsWith('supplement:') || metric.startsWith('custom:');

final _day = DateTime(2026, 1, 10);
final _iso = labsDate(_day);

Future<void> _seedEverything(AppDatabase db, LabsRepository repo) async {
  for (final metric in [
    ...MeasurementsRepository.builtInMetrics,
    'custom:Wrist',
  ]) {
    await db
        .into(db.bodyMeasurements)
        .insert(
          BodyMeasurementsCompanion.insert(
            dateIso: _iso,
            metric: metric,
            value: 80,
          ),
        );
  }
  for (final kind in ['sleep_hours', 'resting_hr', 'steps', 'active_kcal']) {
    await db
        .into(db.healthSamples)
        .insert(
          HealthSamplesCompanion.insert(dateIso: _iso, kind: kind, value: 7),
        );
  }
  await db
      .into(db.dailySummaries)
      .insert(
        DailySummariesCompanion.insert(
          dateIso: _iso,
          waterMl: const Value(2000),
        ),
      );
  await repo.checkIn(_day, {
    'energy': 3,
    'stress': 2,
    'pain': 1,
    'hunger': 2,
    'sleep_quality': 4,
    'digestion': 1,
    'caffeine_mg': 100,
    'alcohol_units': 1,
  });
  await db
      .into(db.fastingSessions)
      .insert(
        FastingSessionsCompanion.insert(
          startedAt: _day,
          endedAt: Value(_day.add(const Duration(hours: 16))),
          targetSeconds: 57600,
        ),
      );
  await repo.prefs.setString(
    'supplements_config_v1',
    jsonEncode([
      {'id': 'creatine', 'name': 'Creatine'},
    ]),
  );
  await repo.prefs.setString(
    'supplements_taken_$_iso',
    jsonEncode(['creatine']),
  );
  await LabsRepository.recordIntake(
    repo.prefs,
    'creatine',
    true,
    DateTime(2026, 1, 11, 8),
    recordedAt: DateTime(2026, 1, 11, 8),
  );
  final exercise = await db
      .into(db.exerciseCatalog)
      .insert(
        ExerciseCatalogCompanion.insert(
          name: 'Test press',
          slug: const Value('labs-test-press'),
          primaryMuscle: 'Chest',
          equipment: 'Barbell',
          mechanics: 'compound',
          force: 'push',
          plane: 'horizontal',
          modality: const Value('barbell'),
        ),
      );
  await db
      .into(db.exerciseMuscles)
      .insert(
        ExerciseMusclesCompanion.insert(
          exerciseId: exercise,
          muscle: 'Chest',
          role: 'primary',
        ),
      );
  final session = await db
      .into(db.workoutSessions)
      .insert(
        WorkoutSessionsCompanion.insert(
          startedAt: _day.add(const Duration(hours: 18)),
          endedAt: Value(_day.add(const Duration(hours: 19))),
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
  await db
      .into(db.setEntries)
      .insert(
        SetEntriesCompanion.insert(
          workoutExerciseId: entry,
          setIndex: 1,
          weightKg: 60,
          reps: 8,
          rpeX10: const Value(80),
          isCompleted: const Value(true),
        ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every metric the data source emits has a readable label', () async {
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
        since: DateTime(2026),
      ),
    );
    await _seedEverything(db, repo);

    final source = LabsDataSource(
      db,
      NutritionRepository(db, off, const SystemClock()),
      repo,
    );
    final emitted = {
      for (final o in await source.load(DateTime(2026, 2))) o.metric,
    };

    // The fixture reaches the branches, so an empty run cannot pass.
    expect(
      emitted,
      containsAll([
        'waist',
        'active_kcal',
        'water_ml',
        'caffeine_mg',
        'fasting_hours',
        'working_sets',
        'e1rm',
        'custom:Wrist',
        'supplement:Creatine [creatine]',
      ]),
    );
    final unlabelled = emitted
        .where((m) => !_isNamedByUser(m) && !labsMetricLabels.containsKey(m))
        .toList();
    expect(unlabelled, isEmpty);
  });

  test('keys that carry a typed name show the name', () {
    expect(labsMetricLabel('supplement:Creatine [creatine]'), 'Creatine');
    expect(labsMetricLabel('custom:Wrist'), 'Wrist');
    expect(labsMetricLabel('active_kcal'), 'Active calories');
  });
}
