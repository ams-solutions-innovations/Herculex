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

  testWidgets('ExerciseLibraryView renders search, filters and exercise list', (
    tester,
  ) async {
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

    // Verify title and search bar
    expect(find.text('Exercise Library'), findsOneWidget);
    expect(
      find.widgetWithText(
        TextField,
        'Search exercises by name, muscle, equipment…',
      ),
      findsOneWidget,
    );

    // Verify filter chips exist
    expect(find.widgetWithText(FilterChip, 'All'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Custom'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Chest'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Biceps'), findsOneWidget);

    // Verify exercise items
    expect(find.text('Barbell Bench Press'), findsOneWidget);
    expect(find.text('Incline Dumbbell Curl'), findsOneWidget);
    expect(find.text('Custom Cable Fly'), findsOneWidget);
    expect(find.text('Custom'), findsNWidgets(2)); // Chip + item 3 badge
    expect(find.text('3 exercises'), findsOneWidget);
    expect(find.text('Okay'), findsNWidgets(3));
  });

  testWidgets(
    'ExerciseLibraryView filters custom exercises when chip selected',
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

      // Tap the "Custom" filter chip
      await tester.tap(find.widgetWithText(FilterChip, 'Custom'));
      await tester.pumpAndSettle();

      // Now only custom exercise should appear in the list
      expect(find.text('Custom Cable Fly'), findsOneWidget);
      expect(find.text('Barbell Bench Press'), findsNothing);
      expect(find.text('Incline Dumbbell Curl'), findsNothing);
      expect(find.text('1 exercise'), findsOneWidget);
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
