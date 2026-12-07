import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_back_button.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/programming_models.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/presentation/views/exercise_library_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleExercises = [
    const ExerciseCatalogData(
      id: 1,
      name: 'Barbell Bench Press',
      primaryMuscle: 'Chest',
      equipment: 'Barbell',
      mechanics: 'compound',
      force: 'push',
      plane: 'horizontal',
      defaultRestSeconds: 180,
      isCustom: false,
      category: 'strength',
      modality: 'barbell',
      cnsScore: 4,
      recoveryImpact: 4,
      loggingMetric: 'weight_reps',
      supportsWeightedBodyweight: false,
      isReviewed: true,
    ),
    const ExerciseCatalogData(
      id: 2,
      name: 'Incline Dumbbell Curl',
      primaryMuscle: 'Biceps',
      equipment: 'Dumbbell',
      mechanics: 'isolation',
      force: 'pull',
      plane: 'vertical',
      defaultRestSeconds: 90,
      isCustom: false,
      category: 'hypertrophy',
      modality: 'dumbbell',
      cnsScore: 2,
      recoveryImpact: 2,
      loggingMetric: 'weight_reps',
      supportsWeightedBodyweight: false,
      isReviewed: true,
    ),
    const ExerciseCatalogData(
      id: 3,
      name: 'Custom Cable Fly',
      primaryMuscle: 'Chest',
      equipment: 'Cable',
      mechanics: 'isolation',
      force: 'push',
      plane: 'horizontal',
      defaultRestSeconds: 60,
      isCustom: true,
      category: 'hypertrophy',
      modality: 'cable',
      cnsScore: 2,
      recoveryImpact: 2,
      loggingMetric: 'weight_reps',
      supportsWeightedBodyweight: false,
      isReviewed: true,
    ),
  ];

  testWidgets(
    'ExerciseLibraryView renders search bar, filter trigger and exercise list without training techniques or horizontal filter pills',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            exerciseSearchProvider.overrideWith((ref, filter) {
              var list = sampleExercises;
              if (filter.query != null && filter.query!.isNotEmpty) {
                list = list
                    .where(
                      (e) => e.name.toLowerCase().contains(
                        filter.query!.toLowerCase(),
                      ),
                    )
                    .toList();
              }
              if (filter.category != null) {
                list = list
                    .where(
                      (e) =>
                          e.primaryMuscle.toLowerCase() ==
                          filter.category!.toLowerCase(),
                    )
                    .toList();
              }
              return AsyncValue.data(list);
            }),
            exerciseAffinityProvider.overrideWith(
              (ref, exerciseId) => Stream.value(ExerciseAffinity.okay),
            ),
          ],
          child: const MaterialApp(home: ExerciseLibraryView()),
        ),
      );

      await tester.pumpAndSettle();

      // Verify title and full-width search bar without Training techniques link
      expect(find.text('Exercise Library'), findsOneWidget);
      expect(find.text('Training techniques'), findsNothing);
      expect(
        find.widgetWithText(
          TextField,
          'Search exercises by name, muscle, equipment…',
        ),
        findsOneWidget,
      );

      // Horizontal filter chips should not be rendered inline
      expect(find.byType(FilterChip), findsNothing);
      expect(find.text('Filters'), findsOneWidget);

      // Verify exercise items
      expect(find.text('Barbell Bench Press'), findsOneWidget);
      expect(find.text('Incline Dumbbell Curl'), findsOneWidget);
      expect(find.text('Custom Cable Fly'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget); // item 3 badge only
      expect(find.text('3 exercises'), findsOneWidget);
      expect(find.text('Okay'), findsNWidgets(3));
    },
  );

  testWidgets(
    'ExerciseLibraryView opens bottom filter sheet and filters custom exercises',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            exerciseSearchProvider.overrideWith((ref, filter) {
              return AsyncValue.data(sampleExercises);
            }),
            exerciseAffinityProvider.overrideWith(
              (ref, exerciseId) => Stream.value(ExerciseAffinity.okay),
            ),
          ],
          child: const MaterialApp(home: ExerciseLibraryView()),
        ),
      );

      await tester.pumpAndSettle();

      // Open the bottom filter sheet
      await tester.tap(find.text('Filters'));
      await tester.pumpAndSettle();

      expect(find.text('Filter Exercises'), findsOneWidget);
      expect(find.text('Most Frequent'), findsOneWidget);

      // Select "Custom" inside the bottom sheet and apply
      await tester.tap(find.text('Custom').last);
      await tester.pumpAndSettle();

      expect(find.text('Show 1 exercise'), findsOneWidget);
      await tester.tap(find.text('Show 1 exercise'));
      await tester.pumpAndSettle();

      // Now only custom exercise should appear in the list
      expect(find.text('Custom Cable Fly'), findsOneWidget);
      expect(find.text('Barbell Bench Press'), findsNothing);
      expect(find.text('Incline Dumbbell Curl'), findsNothing);
      expect(find.text('1 exercise'), findsOneWidget);
    },
  );

  testWidgets(
    'Most Frequent filter shows only logged exercises sorted by usage count descending',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            exerciseSearchProvider.overrideWith((ref, filter) {
              var list = sampleExercises;
              if (filter.category != null) {
                list = list
                    .where(
                      (e) =>
                          e.primaryMuscle.toLowerCase() ==
                          filter.category!.toLowerCase(),
                    )
                    .toList();
              }
              return AsyncValue.data(list);
            }),
            exerciseUsageCountsProvider.overrideWith(
              (ref) async => const {
                2: 12, // Incline Dumbbell Curl: 12 workouts
                1: 5, // Barbell Bench Press: 5 workouts
                // id 3 has 0 workouts
              },
            ),
            exerciseAffinityProvider.overrideWith(
              (ref, exerciseId) => Stream.value(ExerciseAffinity.okay),
            ),
          ],
          child: const MaterialApp(home: ExerciseLibraryView()),
        ),
      );

      await tester.pumpAndSettle();

      // Open the bottom filter sheet and tap Most Frequent
      await tester.tap(find.text('Filters'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Most Frequent'));
      await tester.pumpAndSettle();

      expect(find.text('Show 2 exercises'), findsOneWidget);
      await tester.tap(find.text('Show 2 exercises'));
      await tester.pumpAndSettle();

      // Only exercises with > 0 workouts appear, sorted by frequency desc
      expect(find.text('Incline Dumbbell Curl'), findsOneWidget);
      expect(find.text('Barbell Bench Press'), findsOneWidget);
      expect(find.text('Custom Cable Fly'), findsNothing);
      expect(find.text('12 workouts'), findsOneWidget);
      expect(find.text('5 workouts'), findsOneWidget);
      expect(find.text('2 exercises'), findsOneWidget);

      final curlTop = tester.getTopLeft(find.text('Incline Dumbbell Curl')).dy;
      final benchTop = tester.getTopLeft(find.text('Barbell Bench Press')).dy;
      expect(curlTop, lessThan(benchTop));

      // Combine Most Frequent with Chest inside the bottom sheet
      await tester.tap(find.text('Most Frequent'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chest'));
      await tester.pumpAndSettle();
      expect(find.text('Show 1 exercise'), findsOneWidget);
      await tester.tap(find.text('Show 1 exercise'));
      await tester.pumpAndSettle();

      expect(find.text('Barbell Bench Press'), findsOneWidget);
      expect(find.text('Incline Dumbbell Curl'), findsNothing);
      expect(find.text('Most Frequent · Chest'), findsOneWidget);

      // Clear filters via the inline close icon
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('3 exercises'), findsOneWidget);
      expect(find.text('Custom Cable Fly'), findsOneWidget);
    },
  );

  testWidgets(
    'Tapping affinity badge in ExerciseLibraryView opens ExerciseAffinitySheet',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            exerciseSearchProvider.overrideWith((ref, filter) {
              return AsyncValue.data(sampleExercises);
            }),
            exerciseAffinityProvider.overrideWith(
              (ref, exerciseId) => Stream.value(ExerciseAffinity.okay),
            ),
          ],
          child: const MaterialApp(home: ExerciseLibraryView()),
        ),
      );

      await tester.pumpAndSettle();

      // Find the first "Okay" badge and tap it
      final okayBadge = find.text('Okay').first;
      await tester.tap(okayBadge);
      await tester.pumpAndSettle();

      // Verify that the bottom sheet menu opens with the 4 affinity choices
      expect(find.text('Programming Preference'), findsOneWidget);
      expect(find.text('Core lift'), findsOneWidget);
      expect(find.text('Like'), findsOneWidget);
      expect(find.text('Never'), findsOneWidget);
    },
  );

  group('back button', () {
    Future<void> pumpLibrary(
      WidgetTester tester, {
      required bool pushed,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            exerciseSearchProvider.overrideWith(
              (ref, filter) => AsyncValue.data(sampleExercises),
            ),
            exerciseAffinityProvider.overrideWith(
              (ref, exerciseId) => Stream.value(ExerciseAffinity.okay),
            ),
          ],
          child: MaterialApp(
            home: pushed
                ? Builder(
                    builder: (context) => TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ExerciseLibraryView(),
                        ),
                      ),
                      child: const Text('open library'),
                    ),
                  )
                : const ExerciseLibraryView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (pushed) {
        await tester.tap(find.text('open library'));
        await tester.pumpAndSettle();
      }
    }

    testWidgets('a pushed library has one, and it goes back', (tester) async {
      await pumpLibrary(tester, pushed: true);

      expect(find.byType(HxBackButton), findsOneWidget);
      await tester.tap(find.byType(HxBackButton));
      await tester.pumpAndSettle();
      expect(find.text('Exercise Library'), findsNothing);
      expect(find.text('open library'), findsOneWidget);
    });

    testWidgets('the first screen of the stack has none', (tester) async {
      // The web rail opens the library in place: there is nothing to go
      // back to.
      await pumpLibrary(tester, pushed: false);

      expect(find.byType(HxBackButton), findsNothing);
    });
  });
}
