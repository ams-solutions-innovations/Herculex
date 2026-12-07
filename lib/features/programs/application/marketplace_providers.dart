import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/data/preset_catalog_repository.dart';
import 'package:herculex/features/programs/data/program_csv_io.dart';
import 'package:herculex/features/programs/domain/preset_program.dart';
import 'package:herculex/features/programs/domain/program_csv.dart';
import 'package:herculex/features/programs/domain/program_muscle_volume.dart';
import 'package:herculex/features/programs/domain/program_personalizer.dart';

final presetCatalogRepositoryProvider = Provider<PresetCatalogRepository>(
  (ref) => const PresetCatalogRepository(),
);

final presetCatalogProvider = FutureProvider<List<PresetProgramMeta>>((ref) {
  return ref.watch(presetCatalogRepositoryProvider).loadCatalog();
});

final presetProgramDocumentProvider =
    FutureProvider.family<ProgramCsvDocument, PresetProgramMeta>((ref, meta) {
      return ref.watch(presetCatalogRepositoryProvider).loadDocument(meta);
    });

final programCsvIoProvider = Provider<ProgramCsvIo>((ref) {
  return ProgramCsvIo(ref.watch(appDatabaseProvider));
});

/// Cached catalog rows used by marketplace preview personalization and volume
/// calculation.
final marketplaceExerciseCatalogProvider =
    FutureProvider<List<ExerciseCatalogData>>((ref) {
      final db = ref.watch(appDatabaseProvider);
      return db.select(db.exerciseCatalog).get();
    });

/// Exercise name/alias → primary muscle lookup map derived from the catalog.
final marketplaceExerciseToMuscleProvider =
    FutureProvider<Map<String, String>>((ref) async {
      final catalog = await ref.watch(
        marketplaceExerciseCatalogProvider.future,
      );
      final exerciseToMuscle = <String, String>{
        for (final e in catalog) e.name.toLowerCase(): e.primaryMuscle,
      };
      for (final e in catalog) {
        if (e.aka != null) {
          for (final alias in e.aka!.split(',')) {
            if (alias.trim().isNotEmpty) {
              exerciseToMuscle[alias.trim().toLowerCase()] = e.primaryMuscle;
            }
          }
        }
      }
      return exerciseToMuscle;
    });

/// Pure-Dart exercise catalog projection for [ProgramPersonalizer].
final personalizableExerciseCatalogProvider =
    FutureProvider<List<PersonalizableExercise>>((ref) async {
      final catalog = await ref.watch(
        marketplaceExerciseCatalogProvider.future,
      );
      return [
        for (final e in catalog)
          if (e.deletedAt == null) PersonalizableExercise.fromCatalog(e),
      ];
    });

final presetProgramVolumeProvider =
    FutureProvider.family<ProgramVolumeBreakdown, PresetProgramMeta>((
      ref,
      meta,
    ) async {
      final doc = await ref.watch(presetProgramDocumentProvider(meta).future);
      final exerciseToMuscle = await ref.watch(
        marketplaceExerciseToMuscleProvider.future,
      );
      return ProgramVolumeCalculator.computeFromCsv(
        doc,
        exerciseToMuscle: exerciseToMuscle,
      );
    });
