import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workouts/domain/calisthenics_progression.dart';

void main() {
  final now = DateTime(2026, 10, 14, 12);
  final pull = calisthenicsPathFor('pull-up')!;
  CalisthenicsPerformance performance(
    int id, {
    String key = 'pull-up:bodyweight',
    int value = 8,
    int count = 3,
    int? rpe,
    double load = 0,
    String band = '',
    bool standard = true,
    int daysAgo = 0,
  }) => CalisthenicsPerformance(
    sessionId: id,
    at: now.subtract(Duration(days: daysAgo)),
    levelKey: key,
    sets: List.generate(
      count,
      (_) => CalisthenicsSet(
        value: value,
        rpe: rpe,
        load: load,
        assistance: band,
        standard: standard,
      ),
    ),
  );
  CalisthenicsRecommendation recommend(
    List<CalisthenicsPerformance> history, [
    CalisthenicsPath? path,
  ]) => CalisthenicsProgression.recommend(path ?? pull, history, now);

  test('all authored slugs exist and weighted levels support added load', () {
    final catalog =
        (jsonDecode(File('assets/data/exercises.json').readAsStringSync())
                as List)
            .cast<Map<String, dynamic>>();
    final bySlug = {for (final row in catalog) row['slug']: row};
    for (final path in calisthenicsPaths) {
      for (final slug in path.slugs) {
        expect(bySlug.containsKey(slug), true, reason: slug);
      }
      for (final level in path.levels) {
        if (level.variant == 'weighted') {
          expect(
            bySlug[level.slug]!['supportsWeightedBodyweight'],
            true,
            reason: level.key,
          );
        }
        expect(
          bySlug[level.slug]!['loggingMetric'],
          level.seconds
              ? 'time'
              : level.variant == 'machine_selectorized'
              ? 'weight_reps'
              : 'reps',
        );
      }
    }
  });
  test('fresh users start at minimum with no inferred readiness', () {
    final result = recommend([]);
    expect(result.value, 5);
    expect(result.target.variant, 'band');
    expect(result.ready, false);
  });
  test('all three sets twice unlock weighted pull-ups with 5 kg', () {
    final result = recommend([performance(1, daysAgo: 2), performance(2)]);
    expect(result.ready, true);
    expect(result.target.variant, 'weighted');
    expect(result.load, 5);
    expect(result.value, 5);
  });
  test('one good set, warmups, partials and high RPE cannot unlock', () {
    for (final bad in [
      performance(2, count: 1),
      performance(2, standard: false),
      performance(2, rpe: 90),
      performance(2, value: 7),
    ]) {
      expect(recommend([performance(1, daysAgo: 2), bad]).ready, false);
    }
  });

  test('rep thresholds retain achieved reps until the variation changes', () {
    final first = performance(1, value: 12, count: 4, daysAgo: 2);
    final one = recommend([first]);
    expect(one.value, 12);
    expect(one.currentValue, 12);
    final ready = recommend([first, performance(2, value: 12, count: 4)]);
    expect(ready.ready, true);
    expect(ready.currentValue, 12);
    expect(
      ready.value,
      5,
      reason: 'Lower reps belong to the weighted variation',
    );
    expect(ready.load, 5);
    final weighted = recommend([
      performance(1, key: 'pull-up:weighted', load: 10, value: 12, daysAgo: 2),
      performance(2, key: 'pull-up:weighted', load: 10, value: 12),
    ]);
    expect(weighted.currentValue, 5);
    expect(weighted.load, 12.5);
  });
  test('same session or less than 24 hours is not repeat success', () {
    expect(
      recommend([performance(1, daysAgo: 2), performance(1)]).ready,
      false,
    );
    final first = performance(1);
    final earlier = CalisthenicsPerformance(
      sessionId: 2,
      at: now.subtract(const Duration(hours: 23)),
      levelKey: first.levelKey,
      sets: first.sets,
    );
    expect(recommend([first, earlier]).ready, false);
  });
  test('failed most recent session blocks older successes', () {
    expect(
      recommend([
        performance(1, daysAgo: 4),
        performance(2, daysAgo: 2),
        performance(3, value: 4),
      ]).ready,
      false,
    );
  });
  test('stale and future sessions cannot qualify', () {
    expect(
      recommend([performance(1, daysAgo: 43), performance(2)]).ready,
      false,
    );
    expect(
      recommend([performance(1, daysAgo: -2), performance(2)]).ready,
      false,
    );
  });
  test(
    'assistance must be explicitly logged, matching, and assistance mode',
    () {
      final first = performance(
        1,
        key: 'pull-up:band',
        band: '1:1:assistance',
        daysAgo: 2,
      );
      for (final band in ['', '2:1:assistance', '1:1:resistance']) {
        expect(
          recommend([
            first,
            performance(2, key: 'pull-up:band', band: band),
          ]).ready,
          false,
        );
      }
      expect(
        recommend([
          first,
          performance(2, key: 'pull-up:band', band: '1:1:assistance'),
        ]).ready,
        true,
      );
      expect(
        recommend([
          performance(1, band: '1:1:assistance', daysAgo: 2),
          performance(2, band: '1:1:assistance'),
        ]).ready,
        false,
      );
    },
  );
  test('weighted double progression advances load after one full session', () {
    final first = performance(1, key: 'pull-up:weighted', load: 10, daysAgo: 2);
    // One full 3×8 session at 10 kg immediately progresses to 12.5 kg × 5.
    final progressed = recommend([first]);
    expect(progressed.load, 12.5);
    expect(progressed.value, 5);
    expect(progressed.ready, false);
    expect(progressed.planFor(pull.levels[2])!.progressedLoad, true);

    // Incomplete reps at 12 kg hold the load and push reps upward.
    final building = recommend([
      first,
      performance(2, key: 'pull-up:weighted', load: 12, value: 6),
    ]);
    expect(building.load, 12);
    expect(building.value, 7);
    expect(building.planFor(pull.levels[2])!.progressedLoad, false);
  });

  test('all pull-up paths start at 5 kg and progress by 2.5 kg', () {
    for (final path in calisthenicsPaths.where(
      (p) => p.id.startsWith('pull-up'),
    )) {
      final strict = path.levels.firstWhere((l) => l.variant == 'bodyweight');
      final weighted = path.levels.firstWhere((l) => l.variant == 'weighted');
      final ready = recommend([
        performance(1, key: strict.key, daysAgo: 2),
        performance(2, key: strict.key),
      ], path);
      expect(ready.ready, true, reason: path.id);
      expect(ready.load, 5, reason: path.id);
      for (final load in [5.0, 7.5]) {
        final next = recommend([
          performance(1, key: weighted.key, load: load),
        ], path);
        expect(next.load, load + 2.5, reason: path.id);
        expect(next.value, weighted.min);
        expect(next.reason, contains('add 2.5 kg'));
        final building = recommend([
          performance(1, key: weighted.key, load: load, value: 7),
        ], path);
        expect(
          building.load,
          load,
          reason: 'Sub-top-range reps hold load and push reps',
        );
        expect(building.value, 8);
      }
    }
  });

  test('bodyweight rep levels are AMRAP while weighted and holds are not', () {
    for (final path in calisthenicsPaths) {
      for (final level in path.levels) {
        if (level.variant == 'bodyweight' && !level.seconds) {
          expect(level.isAmrap, true, reason: level.key);
          expect(level.prescription, '3 × AMRAP', reason: level.key);
        } else {
          expect(level.isAmrap, false, reason: level.key);
        }
      }
    }
  });

  test('weighted and bodyweight history stay strictly isolated', () {
    final strict = pull.levels.firstWhere((l) => l.variant == 'bodyweight');
    final weighted = pull.levels.firstWhere((l) => l.variant == 'weighted');

    // User trained Weighted (+15 kg × 8, 8, 8) and then did Bodyweight AMRAP (14, 12, 10).
    final bwSession = CalisthenicsPerformance(
      sessionId: 2,
      at: now.subtract(const Duration(days: 1)),
      levelKey: strict.key,
      sets: const [
        CalisthenicsSet(value: 14),
        CalisthenicsSet(value: 12),
        CalisthenicsSet(value: 10),
      ],
    );
    final result = recommend([
      performance(1, key: weighted.key, load: 15, value: 8, daysAgo: 4),
      bwSession,
    ]);

    // Weighted plan remembers +15 kg × 3×8 and advances to +17.5 kg × 5.
    final weightedPlan = result.planFor(weighted)!;
    expect(weightedPlan.isAmrap, false);
    expect(weightedPlan.hasHistory, true);
    expect(weightedPlan.load, 17.5);
    expect(weightedPlan.targetReps, 5);
    expect(weightedPlan.progressedLoad, true);

    // Bodyweight plan stays AMRAP with its own per-set history.
    final bwPlan = result.planFor(strict)!;
    expect(bwPlan.isAmrap, true);
    expect(bwPlan.targetReps, isNull);
    expect(bwPlan.lastReps, [14, 12, 10]);

    // Already training weighted must not re-trigger weighted unlock readiness.
    expect(result.ready, false);

    // Only weighted history: bodyweight plan stays clean AMRAP without weighted reps.
    final onlyWeighted = recommend([
      performance(1, key: weighted.key, load: 20, value: 6, daysAgo: 2),
    ]);
    final bwWithoutHistory = onlyWeighted.planFor(strict)!;
    expect(bwWithoutHistory.isAmrap, true);
    expect(bwWithoutHistory.hasHistory, false);
    expect(bwWithoutHistory.targetReps, isNull);
    expect(bwWithoutHistory.lastReps, isEmpty);
  });

  test('weightedConfig customizes weighted double progression only', () {
    final strict = pull.levels.firstWhere((l) => l.variant == 'bodyweight');
    final weighted = pull.levels.firstWhere((l) => l.variant == 'weighted');
    final result = CalisthenicsProgression.recommend(
      pull,
      [
        performance(
          1,
          key: weighted.key,
          load: 15,
          value: 10,
          count: 4,
          daysAgo: 2,
        ),
      ],
      now,
      weightedConfig: const CalisthenicsWeightedConfig(
        targetSets: 4,
        repsMin: 6,
        repsMax: 10,
        loadStepKg: 1.25,
      ),
    );
    final wPlan = result.planFor(weighted)!;
    expect(wPlan.load, 16.25);
    expect(wPlan.targetReps, 6);
    expect(wPlan.repsMin, 6);
    expect(wPlan.repsMax, 10);
    expect(wPlan.targetSets, 4);

    final bwPlan = result.planFor(strict)!;
    expect(bwPlan.isAmrap, true);
    expect(bwPlan.targetReps, isNull);
    expect(bwPlan.repsMin, isNull);
  });
  test('kipping and rings never unlock bar strict levels', () {
    final path = calisthenicsPathFor('strict-muscle-up')!;
    expect(calisthenicsPathFor('kipping-muscle-up')!.id, path.id);
    expect(calisthenicsPathFor('ring-muscle-up')!.id, isNot(path.id));
    for (final key in [
      'kipping-muscle-up:bodyweight',
      'ring-muscle-up:bodyweight',
    ]) {
      expect(
        recommend([
          performance(1, key: key, daysAgo: 2),
          performance(2, key: key),
        ], path).ready,
        false,
      );
    }
  });
  test('muscle-up needs strict foundations as well as assisted success', () {
    final path = calisthenicsPathFor('strict-muscle-up')!;
    final history = [
      performance(
        1,
        key: 'strict-muscle-up:band',
        band: '1:1:assistance',
        daysAgo: 2,
      ),
      performance(2, key: 'strict-muscle-up:band', band: '1:1:assistance'),
    ];
    expect(recommend(history, path).ready, false);
    history.addAll([
      performance(3, daysAgo: 3, value: 5),
      performance(4, key: 'chest-dips:bodyweight', value: 5, daysAgo: 3),
    ]);
    expect(recommend(history, path).ready, true);
  });
  test('holds progress seconds and cap duration rather than adding reps', () {
    final path = calisthenicsPathFor('l-sit-floor')!;
    final result = recommend([
      performance(1, key: 'l-sit-floor:bodyweight', value: 10),
    ], path);
    expect(result.target.seconds, true);
    expect(result.value, 12);
    expect(
      recommend([
        performance(1, key: 'l-sit-floor:bodyweight', value: 50),
      ], path).value,
      20,
    );
  });
}
