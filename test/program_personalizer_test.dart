import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/profile/domain/anthropometry.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/programs/domain/biomechanics_advisor.dart';
import 'package:herculex/features/programs/domain/program_csv.dart';
import 'package:herculex/features/programs/domain/program_personalizer.dart';
import 'package:herculex/features/programs/domain/programming_models.dart';

void main() {
  final sampleCatalog = <PersonalizableExercise>[
    const PersonalizableExercise(
      id: 1,
      name: 'High-Bar Back Squat',
      primaryMuscle: 'Quads',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'push',
      plane: 'vertical',
      movementPattern: 'squat',
      movementSlug: 'high-bar-back-squat-squat',
      modality: 'barbell',
      programmingCommonness: 'basic',
    ),
    const PersonalizableExercise(
      id: 2,
      name: 'Low-Bar Back Squat',
      primaryMuscle: 'Quads',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'push',
      plane: 'vertical',
      movementPattern: 'squat',
      movementSlug: 'low-bar-back-squat-squat',
      modality: 'barbell',
      programmingCommonness: 'basic',
    ),
    const PersonalizableExercise(
      id: 3,
      name: 'Safety Bar Squat',
      primaryMuscle: 'Quads',
      equipment: 'Safety Bar',
      mechanics: 'compound',
      force: 'push',
      plane: 'vertical',
      movementPattern: 'squat',
      movementSlug: 'squat-squat',
      modality: 'barbell',
      programmingCommonness: 'common',
    ),
    const PersonalizableExercise(
      id: 4,
      name: 'Conventional Deadlift',
      primaryMuscle: 'Hamstrings',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'pull',
      plane: 'vertical',
      movementPattern: 'hinge',
      movementSlug: 'deadlift-hinge',
      modality: 'barbell',
      programmingCommonness: 'basic',
    ),
    const PersonalizableExercise(
      id: 5,
      name: 'Sumo Deadlift',
      primaryMuscle: 'Hamstrings',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'pull',
      plane: 'vertical',
      movementPattern: 'hinge',
      modality: 'barbell',
      programmingCommonness: 'common',
    ),
    const PersonalizableExercise(
      id: 6,
      name: 'Barbell Bench Press',
      primaryMuscle: 'Chest',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'push',
      plane: 'horizontal',
      movementPattern: 'horizontal_push',
      movementSlug: 'press-horizontal-push',
      modality: 'barbell',
      programmingCommonness: 'basic',
    ),
    const PersonalizableExercise(
      id: 7,
      name: 'Dumbbell Bench Press',
      primaryMuscle: 'Chest',
      equipment: 'Dumbbell',
      mechanics: 'compound',
      force: 'push',
      plane: 'horizontal',
      movementPattern: 'horizontal_push',
      movementSlug: 'press-horizontal-push',
      modality: 'dumbbell',
      programmingCommonness: 'basic',
    ),
    const PersonalizableExercise(
      id: 8,
      name: 'Floor Press',
      primaryMuscle: 'Chest',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'push',
      plane: 'horizontal',
      movementPattern: 'horizontal_push',
      movementSlug: 'floor-press-horizontal-push',
      modality: 'barbell',
      programmingCommonness: 'common',
    ),
    const PersonalizableExercise(
      id: 9,
      name: 'Barbell Row',
      primaryMuscle: 'Back',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'pull',
      plane: 'horizontal',
      movementPattern: 'horizontal_pull',
      movementSlug: 'row-horizontal-pull',
      modality: 'barbell',
      programmingCommonness: 'basic',
    ),
    const PersonalizableExercise(
      id: 10,
      name: 'Seal Row',
      primaryMuscle: 'Back',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'pull',
      plane: 'horizontal',
      movementPattern: 'horizontal_pull',
      movementSlug: 'row-horizontal-pull',
      modality: 'barbell',
      programmingCommonness: 'common',
    ),
  ];

  Profile makeProfile({
    double? heightCm,
    double? inseamCm,
    double? armSpanCm,
    double? torsoCm,
  }) => Profile(
    goal: FitnessGoal.muscleGain,
    activityLevel: ActivityLevel.active,
    heightCm: heightCm,
    inseamCm: inseamCm,
    armSpanCm: armSpanCm,
    torsoCm: torsoCm,
  );

  ProgramCsvDocument makeDoc(List<String> exerciseNames) => ProgramCsvDocument(
    name: 'Test Program',
    weeks: 2,
    periodizationModel: 'linear',
    rows: [
      for (var w = 0; w < 2; w++)
        for (final name in exerciseNames)
          ProgramCsvRow(
            weekIndex: w,
            dayOfWeek: 1,
            dayName: 'Day 1',
            exerciseName: name,
            sets: 3,
            repsMin: 6,
            repsMax: 10,
          ),
    ],
  );

  test('tall lifter adapts High-Bar Back Squat to Low-Bar Back Squat', () {
    final result = ProgramPersonalizer.personalize(
      document: makeDoc(['High-Bar Back Squat', 'Sumo Deadlift']),
      catalog: sampleCatalog,
      affinities: const {},
      profile: makeProfile(heightCm: 193),
    );

    expect(result.swaps.length, 2);
    expect(result.swaps[0].originalName, 'High-Bar Back Squat');
    expect(result.swaps[0].replacementName, 'Low-Bar Back Squat');
    expect(result.swaps[0].reason, PersonalizationReason.biomechanics);
    expect(result.swaps[0].occurrences, 2);

    expect(result.swaps[1].originalName, 'Sumo Deadlift');
    expect(result.swaps[1].replacementName, 'Conventional Deadlift');
    expect(result.swaps[1].reason, PersonalizationReason.biomechanics);

    expect(result.document.rows[0].exerciseName, 'Low-Bar Back Squat');
    expect(result.document.rows[1].exerciseName, 'Conventional Deadlift');
  });

  test('short-armed lifter adapts Conventional Deadlift to Sumo Deadlift', () {
    // apeIndex = 168 / 178 = 0.944 -> ArmProportion.short
    final result = ProgramPersonalizer.personalize(
      document: makeDoc(['Conventional Deadlift', 'Floor Press']),
      catalog: sampleCatalog,
      affinities: const {},
      profile: makeProfile(heightCm: 178, armSpanCm: 168),
    );

    expect(
      result.document.rows.where((r) => r.weekIndex == 0).map((r) => r.exerciseName),
      ['Sumo Deadlift', 'Barbell Bench Press'],
    );
  });

  test('explicit short legs override tall height squat recommendation', () {
    // 190 cm tall, but short legs (inseam/height = 0.42 < 0.44)
    final bio = BiomechanicsProfile.fromProfile(
      makeProfile(heightCm: 190, inseamCm: 80),
    );
    expect(bio.legProportion, LegProportion.short);
    expect(bio.favorsLowBarSquat, isFalse);
    expect(bio.favorsHighBarSquat, isTrue);

    final result = ProgramPersonalizer.personalize(
      document: makeDoc(['High-Bar Back Squat']),
      catalog: sampleCatalog,
      affinities: const {},
      biomechanicsOverride: bio,
    );
    expect(result.swaps, isEmpty);
    expect(result.document.rows.first.exerciseName, 'High-Bar Back Squat');
  });

  test('disliked exercise is replaced and never picked by biomechanics', () {
    // Tall lifter hates Low-Bar Back Squat -> falls back to Safety Bar Squat.
    final result = ProgramPersonalizer.personalize(
      document: makeDoc(['High-Bar Back Squat']),
      catalog: sampleCatalog,
      affinities: const {
        1: ExerciseAffinity.never,
        2: ExerciseAffinity.never,
      },
      profile: makeProfile(heightCm: 192),
    );

    expect(result.swaps.length, 1);
    expect(result.swaps.first.reason, PersonalizationReason.disliked);
    expect(result.document.rows.first.exerciseName, 'Safety Bar Squat');
  });

  test('liked and core exercises replace neutral equivalents', () {
    final result = ProgramPersonalizer.personalize(
      document: makeDoc(['Barbell Row', 'Barbell Bench Press']),
      catalog: sampleCatalog,
      affinities: const {
        10: ExerciseAffinity.core, // Seal Row
        7: ExerciseAffinity.liked, // Dumbbell Bench Press
      },
      profile: makeProfile(heightCm: 178),
    );

    expect(result.swaps.length, 2);
    expect(result.swaps[0].replacementName, 'Seal Row');
    expect(result.swaps[0].reason, PersonalizationReason.coreLift);
    expect(result.swaps[1].replacementName, 'Dumbbell Bench Press');
    expect(result.swaps[1].reason, PersonalizationReason.liked);
  });

  test('does not override an exercise the user already liked', () {
    final result = ProgramPersonalizer.personalize(
      document: makeDoc(['High-Bar Back Squat']),
      catalog: sampleCatalog,
      affinities: const {1: ExerciseAffinity.liked},
      profile: makeProfile(heightCm: 195),
    );

    expect(result.swaps, isEmpty);
    expect(result.document.rows.first.exerciseName, 'High-Bar Back Squat');
  });

  test('does not create duplicate exercises on the same workout day', () {
    final result = ProgramPersonalizer.personalize(
      document: makeDoc(['Barbell Bench Press', 'Dumbbell Bench Press']),
      catalog: sampleCatalog,
      affinities: const {7: ExerciseAffinity.core},
      profile: makeProfile(heightCm: 178),
    );

    expect(result.swaps, isEmpty);
    expect(
      result.document.rows
          .where((r) => r.weekIndex == 0)
          .map((r) => r.exerciseName),
      ['Barbell Bench Press', 'Dumbbell Bench Press'],
    );
  });

  test('does not swap conditioning or bodyweight circuits when preferLiked is on', () {
    final catalogWithPushUp = [
      ...sampleCatalog,
      const PersonalizableExercise(
        id: 11,
        name: 'Diamond Push-Up',
        primaryMuscle: 'Chest',
        equipment: 'Bodyweight',
        mechanics: 'compound',
        force: 'push',
        plane: 'horizontal',
        movementPattern: 'horizontal_push',
        movementSlug: 'push-up-horizontal-push',
        modality: 'bodyweight',
        programmingCommonness: 'common',
      ),
    ];
    final doc = ProgramCsvDocument(
      name: 'Circuit Test',
      weeks: 1,
      periodizationModel: 'linear',
      rows: const [
        ProgramCsvRow(
          weekIndex: 0,
          dayOfWeek: 2,
          dayName: 'GPP',
          exerciseName: 'Diamond Push-Up',
          sets: 3,
          repsMin: 20,
          repsMax: 20,
          slotRole: 'conditioning',
        ),
      ],
    );
    final result = ProgramPersonalizer.personalize(
      document: doc,
      catalog: catalogWithPushUp,
      affinities: const {7: ExerciseAffinity.core},
      profile: makeProfile(heightCm: 178),
    );
    expect(result.swaps, isEmpty);
    expect(result.document.rows.first.exerciseName, 'Diamond Push-Up');
  });

  test('disabling an individual swap restores original exercise', () {
    final result = ProgramPersonalizer.personalize(
      document: makeDoc(['High-Bar Back Squat', 'Sumo Deadlift']),
      catalog: sampleCatalog,
      affinities: const {},
      profile: makeProfile(heightCm: 193),
      options: const ProgramPersonalizationOptions(
        disabledOriginals: {'high-bar back squat'},
      ),
    );

    expect(result.activeSwapCount, 1);
    expect(result.swaps[0].enabled, isFalse);
    expect(result.swaps[1].enabled, isTrue);
    expect(result.document.rows[0].exerciseName, 'High-Bar Back Squat');
    expect(result.document.rows[1].exerciseName, 'Conventional Deadlift');
  });

  test('every BiomechanicsAdvisor target exists in shipped exercises.json', () {
    final raw = File('assets/data/exercises.json').readAsStringSync();
    final exercises = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    final knownNames = {
      for (final e in exercises) (e['name'] as String).toLowerCase(),
    };

    final profiles = [
      const BiomechanicsProfile(heightCm: 195),
      const BiomechanicsProfile(heightCm: 165),
      const BiomechanicsProfile(
        heightCm: 180,
        armProportion: ArmProportion.short,
      ),
      const BiomechanicsProfile(
        heightCm: 180,
        armProportion: ArmProportion.long,
      ),
    ];
    const probes = [
      'High-Bar Back Squat',
      'Barbell Back Squat',
      'Low-Bar Back Squat',
      'Front Squat',
      'Conventional Deadlift',
      'Sumo Deadlift',
      'Deficit Deadlift',
      'Barbell Bench Press',
      'Close Grip Bench Press',
      'Larsen Press',
      'Floor Press',
      'Behind the Neck OHP',
    ];

    for (final bio in profiles) {
      for (final probe in probes) {
        final rec = BiomechanicsAdvisor.recommendForExercise(probe, bio);
        if (rec == null) continue;
        for (final target in rec.preferredTargets) {
          expect(
            knownNames.contains(target.toLowerCase()),
            isTrue,
            reason: 'Missing biomechanics target "$target" in exercises.json',
          );
        }
      }
    }
  });
}
