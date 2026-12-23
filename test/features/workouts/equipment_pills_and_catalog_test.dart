import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/data/local/exercise_importer.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/presentation/sheets/equipment_variant_sheet.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_style_chooser_sheet.dart';

import '../../support/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUpAll(() async {
    db = await openTestDatabase();
    await ExerciseImporter.runFromJson(
      db,
      File('assets/data/exercises.json').readAsStringSync(),
      movementsJson: File('assets/data/movements.json').readAsStringSync(),
      programmingMetadataJson: File(
        'assets/data/exercise_programming_metadata.json',
      ).readAsStringSync(),
    );
  });

  tearDownAll(() async => db.close());

  Future<ExerciseCatalogData> bySlug(String slug) => (db.select(
    db.exerciseCatalog,
  )..where((t) => t.slug.equals(slug))).getSingle();

  group('catalog additions & squat organization', () {
    test(
      'bodyweight squat, hanging knee raise, and core staples exist',
      () async {
        for (final slug in const [
          'bodyweight-squat',
          'hanging-knee-raise',
          'crunch',
          'sit-up',
          'lying-leg-raise',
          'bicycle-crunch',
          'mountain-climber',
          'flutter-kicks',
          'russian-twist',
          'bird-dog',
          'superman',
          'bodyweight-lunge',
          'bodyweight-reverse-lunge',
          'bodyweight-walking-lunge',
          'bodyweight-split-squat',
          'bodyweight-step-up',
          'wall-sit',
          'single-leg-glute-bridge',
          'knee-push-up',
          'wide-push-up',
          'handstand-hold',
          'jumping-jacks',
          'high-knees',
        ]) {
          final ex = await bySlug(slug);
          expect(ex.modality, 'bodyweight', reason: slug);
        }

        final bwSquat = await bySlug('bodyweight-squat');
        expect(bwSquat.movementSlug, 'squat-squat');
        expect(
          isBodyweightAmrapVariant(
            exercise: bwSquat,
            equipmentVariant: 'bodyweight',
          ),
          isTrue,
        );
        expect(
          isBodyweightAmrapVariant(
            exercise: bwSquat,
            equipmentVariant: 'weighted',
          ),
          isFalse,
        );
      },
    );

    test('kettlebell exercises and logical movement variants exist', () async {
      for (final slug in const [
        'turkish-get-up',
        'kettlebell-clean',
        'kettlebell-clean-and-press',
        'kettlebell-snatch',
        'kettlebell-halo',
        'kettlebell-windmill',
        'kettlebell-gorilla-row',
        'kettlebell-high-pull',
        'kettlebell-front-squat',
        'kettlebell-deadlift',
        'kettlebell-romanian-deadlift',
        'single-leg-kettlebell-rdl',
        'kettlebell-overhead-press',
        'kettlebell-push-press',
        'kettlebell-floor-press',
        'kettlebell-row',
        'kettlebell-bulgarian-split-squat',
        'kettlebell-reverse-lunge',
        'kettlebell-walking-lunge',
        'kettlebell-farmers-walk',
        'kettlebell-suitcase-carry',
        'kettlebell-thruster',
        'kettlebell-russian-twist',
      ]) {
        final ex = await bySlug(slug);
        expect(ex.modality, 'kettlebell', reason: slug);
      }

      // Kettlebell is offered as an equipment option on logical shared movements.
      for (final slug in const [
        'front-squat',
        'conventional-deadlift',
        'romanian-deadlift',
        'overhead-press',
        'floor-press',
        'barbell-row',
        'bulgarian-split-squat',
        'goblet-squat',
      ]) {
        final ex = await bySlug(slug);
        expect(
          EquipmentVariantSheet.optionsFor(ex),
          contains('kettlebell'),
          reason: '${ex.name} should offer Kettlebell',
        );
      }

      // Goblet Squat now supports both Kettlebell and Dumbbell.
      final goblet = await bySlug('goblet-squat');
      expect(
        EquipmentVariantSheet.optionsFor(goblet),
        containsAll(['kettlebell', 'dumbbell']),
      );

      // Equipment anomalies fixed.
      expect((await bySlug('arnold-press')).modality, 'dumbbell');
      expect((await bySlug('tate-press')).modality, 'dumbbell');
      expect((await bySlug('svend-press')).modality, 'other');
    });
  });

  group('pill-shaped equipment and style sheets', () {
    testWidgets(
      'EquipmentVariantSheet renders stadium pills and highlights currentVariant',
      (tester) async {
        final bwSquat = await tester.runAsync(() => bySlug('bodyweight-squat'));
        String? picked;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    picked = await EquipmentVariantSheet.show(
                      context,
                      bwSquat!,
                      currentVariant: 'weighted',
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        final pills = tester
            .widgetList<EquipmentPill>(find.byType(EquipmentPill))
            .toList();
        expect(
          pills.map((p) => p.label),
          containsAll(['Bodyweight', 'Weighted', 'Band']),
        );
        expect(
          pills.singleWhere((p) => p.label == 'Weighted').selected,
          isTrue,
        );
        expect(
          pills.singleWhere((p) => p.label == 'Bodyweight').selected,
          isFalse,
        );

        await tester.tap(find.widgetWithText(EquipmentPill, 'Band'));
        await tester.pumpAndSettle();
        expect(picked, 'band');
      },
    );

    testWidgets(
      'ExerciseStyleChooserSheet keeps High-Bar / Low-Bar under Barbell and picks Bodyweight Squat in 1 tap',
      (tester) async {
        final squatVariants = await tester.runAsync(
          () => (db.select(
            db.exerciseCatalog,
          )..where((t) => t.movementSlug.equals('squat-squat'))).get(),
        );

        ({ExerciseCatalogData exercise, String? variant})? picked;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    picked = await ExerciseStyleChooserSheet.show(
                      context,
                      'Squat',
                      squatVariants!,
                    );
                  },
                  child: const Text('Open Squat'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Squat'));
        await tester.pumpAndSettle();

        // Barbell is expanded showing Standard / High-Bar / Low-Bar strictly
        // under "Barbell style".
        expect(find.text('Barbell style'), findsOneWidget);
        expect(find.widgetWithText(EquipmentPill, 'High-Bar'), findsOneWidget);
        expect(find.widgetWithText(EquipmentPill, 'Low-Bar'), findsOneWidget);
        expect(
          find.widgetWithText(EquipmentPill, 'Bodyweight'),
          findsOneWidget,
        );
        expect(find.widgetWithText(EquipmentPill, 'Weighted'), findsOneWidget);

        // Tapping Bodyweight immediately picks Bodyweight Squat without any
        // High-Bar / Low-Bar prompt.
        await tester.tap(find.widgetWithText(EquipmentPill, 'Bodyweight'));
        await tester.pumpAndSettle();
        expect(picked?.exercise.slug, 'bodyweight-squat');
        expect(picked?.variant, 'bodyweight');

        // Re-open and pick Low-Bar under Barbell.
        await tester.tap(find.text('Open Squat'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(EquipmentPill, 'Low-Bar'));
        await tester.pumpAndSettle();
        expect(picked?.exercise.slug, 'low-bar-back-squat');
        expect(picked?.variant, 'barbell');
      },
    );
  });
}
