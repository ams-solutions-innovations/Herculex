import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/application/calisthenics_providers.dart';
import 'package:herculex/features/workouts/domain/calisthenics_progression.dart';
import 'package:herculex/features/workouts/presentation/sheets/calisthenics_level_sheet.dart';

ExerciseCatalogData _exercise(String slug) => ExerciseCatalogData(
  id: 1,
  name: slug,
  slug: slug,
  primaryMuscle: 'Back',
  equipment: 'Bodyweight',
  mechanics: 'compound',
  force: 'pull',
  plane: 'vertical',
  defaultRestSeconds: 120,
  isCustom: false,
  category: 'calisthenics',
  modality: 'bodyweight',
  cnsScore: 4,
  recoveryImpact: 2,
  loggingMetric: 'reps',
  supportsWeightedBodyweight: true,
  isReviewed: true,
);

void main() {
  testWidgets(
    'recommended next level requires technique confirmation and returns targets',
    (tester) async {
      final path = calisthenicsPathFor('pull-up')!;
      final recommendation = CalisthenicsRecommendation(
        path: path,
        current: path.levels[1],
        target: path.levels[2],
        ready: true,
        successes: 2,
        value: 5,
        load: 5,
        reason: 'Ready to try weighted.',
      );
      CalisthenicsPick? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            calisthenicsRecommendationsProvider.overrideWith(
              (ref) => Stream.value({'pull-up': recommendation}),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await CalisthenicsLevelSheet.show(context, path, [
                      _exercise('pull-up'),
                    ]);
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Level III · Weighted'));
      await tester.pumpAndSettle();
      expect(find.text('Try the next level?'), findsOneWidget);
      expect(result, null);
      await tester.tap(find.text('Keep current level'));
      await tester.pumpAndSettle();
      expect(result, null);
      await tester.tap(find.text('Level III · Weighted'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes, try it'));
      await tester.pumpAndSettle();
      expect(result!.level.variant, 'weighted');
      expect(result!.value, 5);
      expect(result!.load, 5);
    },
  );

  testWidgets('kipping is visible as a separate technique branch', (
    tester,
  ) async {
    final path = calisthenicsPathFor('strict-muscle-up')!;
    final recommendation = CalisthenicsProgression.recommend(
      path,
      [],
      DateTime(2026, 10, 14),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calisthenicsRecommendationsProvider.overrideWith(
            (ref) => Stream.value({path.id: recommendation}),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CalisthenicsLevelSheet(
              path: path,
              catalog: [
                _exercise('strict-muscle-up'),
                _exercise('kipping-muscle-up'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Technique branch · does not unlock strict strength levels'),
      findsOneWidget,
    );
    expect(find.textContaining('Recommended'), findsOneWidget);
    expect(tester.takeException(), null);
  });

  testWidgets(
    'selecting bodyweight returns AMRAP pick and weighted keeps its own double progression',
    (tester) async {
      final path = calisthenicsPathFor('pull-up')!;
      final now = DateTime(2026, 10, 14, 12);
      final recommendation = CalisthenicsProgression.recommend(path, [
        CalisthenicsPerformance(
          sessionId: 1,
          at: now.subtract(const Duration(days: 3)),
          levelKey: 'pull-up:weighted',
          sets: const [
            CalisthenicsSet(value: 7, load: 15),
            CalisthenicsSet(value: 6, load: 15),
            CalisthenicsSet(value: 6, load: 15),
          ],
        ),
        CalisthenicsPerformance(
          sessionId: 2,
          at: now.subtract(const Duration(days: 1)),
          levelKey: 'pull-up:bodyweight',
          sets: const [
            CalisthenicsSet(value: 14),
            CalisthenicsSet(value: 12),
            CalisthenicsSet(value: 10),
          ],
        ),
      ], now);
      CalisthenicsPick? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            calisthenicsRecommendationsProvider.overrideWith(
              (ref) => Stream.value({'pull-up': recommendation}),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await CalisthenicsLevelSheet.show(context, path, [
                      _exercise('pull-up'),
                    ]);
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      // Pick Bodyweight: shows AMRAP + bodyweight history, returns null reps + amrap intent.
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('3 × AMRAP · Last: 14, 12, 10'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Double progression · Next: +15 kg × 7'),
        findsOneWidget,
      );
      await tester.tap(find.text('Level II · Strict'));
      await tester.pumpAndSettle();
      expect(result!.level.variant, 'bodyweight');
      expect(result!.value, isNull);
      expect(result!.load, isNull);
      expect(result!.plannedIntent, 'amrap');

      // Pick Weighted: no re-unlock confirmation dialog, returns weighted load + rep range.
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Level III · Weighted'));
      await tester.pumpAndSettle();
      expect(find.text('Try the next level?'), findsNothing);
      expect(result!.level.variant, 'weighted');
      expect(result!.load, 15);
      expect(result!.value, 7);
      expect(result!.repsMin, 5);
      expect(result!.repsMax, 8);
      expect(result!.plannedIntent, isNull);
    },
  );
}
