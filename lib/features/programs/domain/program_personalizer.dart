import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/programs/domain/biomechanics_advisor.dart';
import 'package:herculex/features/programs/domain/program_csv.dart';
import 'package:herculex/features/programs/domain/programming_models.dart';

/// Pure-Dart projection of [ExerciseCatalogData] so [ProgramPersonalizer] stays
/// unit-testable without a database.
class PersonalizableExercise {
  final int id;
  final String name;
  final String? aka;
  final String primaryMuscle;
  final String equipment;
  final String mechanics;
  final String force;
  final String plane;
  final String? movementPattern;
  final String? movementSlug;
  final String modality;
  final String? programmingCommonness;

  const PersonalizableExercise({
    required this.id,
    required this.name,
    this.aka,
    required this.primaryMuscle,
    required this.equipment,
    this.mechanics = 'compound',
    this.force = 'push',
    this.plane = 'horizontal',
    this.movementPattern,
    this.movementSlug,
    this.modality = 'barbell',
    this.programmingCommonness,
  });

  factory PersonalizableExercise.fromCatalog(ExerciseCatalogData e) {
    return PersonalizableExercise(
      id: e.id,
      name: e.name,
      aka: e.aka,
      primaryMuscle: e.primaryMuscle,
      equipment: e.equipment,
      mechanics: e.mechanics,
      force: e.force,
      plane: e.plane,
      movementPattern: e.movementPattern,
      movementSlug: e.movementSlug,
      modality: e.modality,
      programmingCommonness: e.programmingCommonness,
    );
  }
}

/// Why a program exercise was substituted.
enum PersonalizationReason {
  disliked('Disliked'),
  biomechanics('Biomechanics'),
  coreLift('Core lift'),
  liked('Liked');

  const PersonalizationReason(this.label);
  final String label;
}

/// User-controlled personalization toggles for preset program import.
class ProgramPersonalizationOptions {
  final bool adaptBiomechanics;
  final bool replaceDisliked;
  final bool preferLiked;

  /// Lowercase original exercise names whose proposed swap the user toggled off.
  final Set<String> disabledOriginals;

  const ProgramPersonalizationOptions({
    this.adaptBiomechanics = true,
    this.replaceDisliked = true,
    this.preferLiked = true,
    this.disabledOriginals = const {},
  });

  bool get isAnyEnabled => adaptBiomechanics || replaceDisliked || preferLiked;

  ProgramPersonalizationOptions copyWith({
    bool? adaptBiomechanics,
    bool? replaceDisliked,
    bool? preferLiked,
    Set<String>? disabledOriginals,
  }) {
    return ProgramPersonalizationOptions(
      adaptBiomechanics: adaptBiomechanics ?? this.adaptBiomechanics,
      replaceDisliked: replaceDisliked ?? this.replaceDisliked,
      preferLiked: preferLiked ?? this.preferLiked,
      disabledOriginals: disabledOriginals ?? this.disabledOriginals,
    );
  }
}

/// One deduplicated exercise substitution proposed for the program.
class ProgramExerciseSwap {
  final String originalName;
  final String replacementName;
  final PersonalizationReason reason;
  final String explanation;
  final int occurrences;
  final bool enabled;

  const ProgramExerciseSwap({
    required this.originalName,
    required this.replacementName,
    required this.reason,
    required this.explanation,
    required this.occurrences,
    required this.enabled,
  });

  String get key => originalName.toLowerCase();
}

/// Result of running [ProgramPersonalizer.personalize] on a preset program.
class PersonalizedProgramResult {
  final ProgramCsvDocument document;
  final List<ProgramExerciseSwap> swaps;
  final BiomechanicsProfile biomechanics;

  const PersonalizedProgramResult({
    required this.document,
    required this.swaps,
    required this.biomechanics,
  });

  int get activeSwapCount => swaps.where((s) => s.enabled).length;
}

/// Adapts a preset [ProgramCsvDocument] to a user's exercise preferences
/// ([ExerciseAffinity.never], [ExerciseAffinity.liked], [ExerciseAffinity.core])
/// and personal biomechanics ([BiomechanicsProfile]).
abstract final class ProgramPersonalizer {
  static PersonalizedProgramResult personalize({
    required ProgramCsvDocument document,
    required List<PersonalizableExercise> catalog,
    required Map<int, ExerciseAffinity> affinities,
    Profile? profile,
    BiomechanicsProfile? biomechanicsOverride,
    ProgramPersonalizationOptions options =
        const ProgramPersonalizationOptions(),
  }) {
    final bio =
        biomechanicsOverride ?? BiomechanicsProfile.fromProfile(profile);

    if (!options.isAnyEnabled || catalog.isEmpty) {
      return PersonalizedProgramResult(
        document: document,
        swaps: const [],
        biomechanics: bio,
      );
    }

    final byName = <String, PersonalizableExercise>{
      for (final e in catalog) e.name.toLowerCase(): e,
    };
    final byAlias = <String, PersonalizableExercise>{};
    for (final e in catalog) {
      if (e.aka == null) continue;
      for (final alias in e.aka!.split(',')) {
        final trimmed = alias.trim().toLowerCase();
        if (trimmed.isNotEmpty) byAlias.putIfAbsent(trimmed, () => e);
      }
    }

    PersonalizableExercise? resolve(String name) {
      final k = name.trim().toLowerCase();
      return byName[k] ?? byAlias[k];
    }

    // Group row indices by workout day so we know what else is on each day.
    final dayExerciseNames = <(int, int, String), Set<String>>{};
    for (final row in document.rows) {
      final dayKey = (row.weekIndex, row.dayOfWeek, row.dayName);
      dayExerciseNames
          .putIfAbsent(dayKey, () => <String>{})
          .add(row.exerciseName.toLowerCase());
    }

    // Decide one consistent proposal per original exercise name so the same
    // exercise maps cleanly across weeks.
    final proposals = <String, _SwapProposal>{};
    final occurrenceCounts = <String, int>{};

    // Collect every day key where each original exercise appears.
    final daysByOriginal = <String, List<(int, int, String)>>{};
    final conditioningOriginals = <String>{};
    for (final row in document.rows) {
      final origKey = row.exerciseName.toLowerCase();
      occurrenceCounts[origKey] = (occurrenceCounts[origKey] ?? 0) + 1;
      daysByOriginal.putIfAbsent(origKey, () => []).add((
        row.weekIndex,
        row.dayOfWeek,
        row.dayName,
      ));
      if (row.slotRole == 'conditioning') {
        conditioningOriginals.add(origKey);
      }
    }

    final uniqueOriginals = <String>[];
    final seenOriginals = <String>{};
    for (final row in document.rows) {
      final origKey = row.exerciseName.toLowerCase();
      if (seenOriginals.add(origKey)) {
        uniqueOriginals.add(row.exerciseName);
      }
    }

    // Track chosen replacements on each day to avoid two different exercises
    // collapsing onto the same replacement on the same day.
    final effectiveDayNames = <(int, int, String), Set<String>>{
      for (final entry in dayExerciseNames.entries)
        entry.key: {...entry.value},
    };

    for (final originalName in uniqueOriginals) {
      final origKey = originalName.toLowerCase();
      final origEx = resolve(originalName);
      if (origEx == null) continue;

      final origAffinity = affinities[origEx.id] ?? ExerciseAffinity.okay;
      final days = daysByOriginal[origKey] ?? const [];

      bool isConflictOnAnyDay(String candidateName) {
        final candKey = candidateName.toLowerCase();
        if (candKey == origKey) return false;
        for (final d in days) {
          if (effectiveDayNames[d]?.contains(candKey) == true) return true;
        }
        return false;
      }

      _SwapProposal? proposal;

      // 1. Disliked ("never") replacement — highest priority.
      if (options.replaceDisliked && origAffinity == ExerciseAffinity.never) {
        final bioRec = options.adaptBiomechanics
            ? BiomechanicsAdvisor.recommendForExercise(origEx.name, bio)
            : null;
        final best = _findBestSubstitute(
          original: origEx,
          catalog: catalog,
          affinities: affinities,
          bioPreferred: bioRec?.preferredTargets ?? const [],
          isConflict: isConflictOnAnyDay,
          requireLiked: false,
        );
        if (best != null) {
          final isBioHit =
              bioRec != null &&
              bioRec.preferredTargets.any(
                (t) => t.toLowerCase() == best.name.toLowerCase(),
              );
          final bestAff = affinities[best.id] ?? ExerciseAffinity.okay;
          final detail = isBioHit
              ? 'Replaced disliked exercise (${bioRec.reason})'
              : bestAff == ExerciseAffinity.core
              ? 'Replaced disliked exercise with your Core lift'
              : bestAff == ExerciseAffinity.liked
              ? 'Replaced disliked exercise with your Liked alternative'
              : 'Replaced exercise marked Never with a matching movement';
          proposal = _SwapProposal(
            originalName: originalName,
            replacement: best,
            reason: PersonalizationReason.disliked,
            explanation: detail,
          );
        }
      }

      // 2. Biomechanics adaptation (when original is neutral).
      if (proposal == null &&
          options.adaptBiomechanics &&
          origAffinity == ExerciseAffinity.okay) {
        final rec = BiomechanicsAdvisor.recommendForExercise(origEx.name, bio);
        if (rec != null) {
          final target = _pickBioTarget(
            preferredNames: rec.preferredTargets,
            resolve: resolve,
            affinities: affinities,
            respectDisliked: options.replaceDisliked,
            preferLiked: options.preferLiked,
            isConflict: isConflictOnAnyDay,
          );
          if (target != null &&
              target.name.toLowerCase() != origEx.name.toLowerCase()) {
            proposal = _SwapProposal(
              originalName: originalName,
              replacement: target,
              reason: PersonalizationReason.biomechanics,
              explanation: rec.reason,
            );
          }
        }
      }

      // 3. Liked / Core lift substitution (when original is neutral).
      // Skip conditioning circuits so bodyweight/GPP circuits keep their flow.
      if (proposal == null &&
          options.preferLiked &&
          origAffinity == ExerciseAffinity.okay &&
          !conditioningOriginals.contains(origKey)) {
        final bestLiked = _findBestSubstitute(
          original: origEx,
          catalog: catalog,
          affinities: affinities,
          bioPreferred: const [],
          isConflict: isConflictOnAnyDay,
          requireLiked: true,
        );
        if (bestLiked != null) {
          final aff = affinities[bestLiked.id] ?? ExerciseAffinity.okay;
          final isCore = aff == ExerciseAffinity.core;
          proposal = _SwapProposal(
            originalName: originalName,
            replacement: bestLiked,
            reason: isCore
                ? PersonalizationReason.coreLift
                : PersonalizationReason.liked,
            explanation: isCore
                ? 'Swapped to your Core lift in the same movement'
                : 'Swapped to your Liked exercise in the same movement',
          );
        }
      }

      if (proposal != null) {
        proposals[origKey] = proposal;
        if (!options.disabledOriginals.contains(origKey)) {
          final replKey = proposal.replacement.name.toLowerCase();
          for (final d in days) {
            effectiveDayNames[d]?.remove(origKey);
            effectiveDayNames[d]?.add(replKey);
          }
        }
      }
    }

    // Build adapted rows.
    final adaptedRows = <ProgramCsvRow>[];
    for (final row in document.rows) {
      final origKey = row.exerciseName.toLowerCase();
      final proposal = proposals[origKey];
      final active =
          proposal != null && !options.disabledOriginals.contains(origKey);
      if (!active) {
        adaptedRows.add(row);
        continue;
      }

      final repl = proposal.replacement;
      final adaptedNote =
          'Adapted from ${row.exerciseName} (${proposal.reason.label}: ${proposal.explanation}).';
      final mergedNotes = (row.notes == null || row.notes!.trim().isEmpty)
          ? adaptedNote
          : '${row.notes!.trim()} $adaptedNote';

      adaptedRows.add(
        ProgramCsvRow(
          weekIndex: row.weekIndex,
          dayOfWeek: row.dayOfWeek,
          dayName: row.dayName,
          exerciseName: repl.name,
          sets: row.sets,
          repsMin: row.repsMin,
          repsMax: row.repsMax,
          rpe: row.rpe,
          setType: row.setType,
          percentOf1Rm: row.percentOf1Rm,
          equipmentVariant: _equipmentVariantFor(repl, row.equipmentVariant),
          supersetGroup: row.supersetGroup,
          restSeconds: row.restSeconds,
          rir: row.rir,
          slotRole: row.slotRole,
          trainingMethod: row.trainingMethod,
          notes: mergedNotes,
          gear: row.gear,
          durationSeconds: row.durationSeconds,
          distanceM: row.distanceM,
          calories: row.calories,
          setMeta: row.setMeta,
          tempo: row.tempo,
          autoWarmups: row.autoWarmups,
        ),
      );
    }

    final swaps = <ProgramExerciseSwap>[
      for (final entry in proposals.entries)
        ProgramExerciseSwap(
          originalName: entry.value.originalName,
          replacementName: entry.value.replacement.name,
          reason: entry.value.reason,
          explanation: entry.value.explanation,
          occurrences: occurrenceCounts[entry.key] ?? 1,
          enabled: !options.disabledOriginals.contains(entry.key),
        ),
    ];

    return PersonalizedProgramResult(
      document: ProgramCsvDocument(
        name: document.name,
        weeks: document.weeks,
        periodizationModel: document.periodizationModel,
        rows: adaptedRows,
      ),
      swaps: swaps,
      biomechanics: bio,
    );
  }

  static PersonalizableExercise? _pickBioTarget({
    required List<String> preferredNames,
    required PersonalizableExercise? Function(String) resolve,
    required Map<int, ExerciseAffinity> affinities,
    required bool respectDisliked,
    required bool preferLiked,
    required bool Function(String) isConflict,
  }) {
    final valid = <PersonalizableExercise>[];
    for (final name in preferredNames) {
      final ex = resolve(name);
      if (ex == null) continue;
      if (isConflict(ex.name)) continue;
      final aff = affinities[ex.id] ?? ExerciseAffinity.okay;
      if (respectDisliked && aff == ExerciseAffinity.never) continue;
      valid.add(ex);
    }
    if (valid.isEmpty) return null;

    if (preferLiked) {
      // If one of the biomechanically recommended targets is also Core or
      // Liked, pick it first.
      PersonalizableExercise? bestFav;
      var bestScore = 0;
      for (final ex in valid) {
        final score = (affinities[ex.id] ?? ExerciseAffinity.okay).score;
        if (score > bestScore) {
          bestScore = score;
          bestFav = ex;
        }
      }
      if (bestFav != null) return bestFav;
    }

    return valid.first;
  }

  static PersonalizableExercise? _findBestSubstitute({
    required PersonalizableExercise original,
    required List<PersonalizableExercise> catalog,
    required Map<int, ExerciseAffinity> affinities,
    required List<String> bioPreferred,
    required bool Function(String) isConflict,
    required bool requireLiked,
  }) {
    final bioSet = {for (final n in bioPreferred) n.toLowerCase()};
    final origMuscle = original.primaryMuscle.toLowerCase();
    final origPattern = original.movementPattern?.toLowerCase();
    final origSlug = original.movementSlug?.toLowerCase();

    PersonalizableExercise? best;
    var bestScore = -1;

    for (final cand in catalog) {
      if (cand.id == original.id) continue;
      if (cand.name.toLowerCase() == original.name.toLowerCase()) continue;

      final aff = affinities[cand.id] ?? ExerciseAffinity.okay;
      if (aff == ExerciseAffinity.never) continue;
      if (requireLiked && aff.score <= 0) continue;
      if (isConflict(cand.name)) continue;

      final candMuscle = cand.primaryMuscle.toLowerCase();
      if (candMuscle != origMuscle) continue;

      final sameSlug =
          origSlug != null &&
          origSlug.isNotEmpty &&
          cand.movementSlug?.toLowerCase() == origSlug;
      final samePattern =
          origPattern != null &&
          origPattern.isNotEmpty &&
          origPattern != 'other' &&
          cand.movementPattern?.toLowerCase() == origPattern;
      final sameMechanics =
          cand.mechanics.toLowerCase() == original.mechanics.toLowerCase();
      final sameForce =
          cand.force.toLowerCase() == original.force.toLowerCase();
      final samePlane =
          cand.plane.toLowerCase() == original.plane.toLowerCase();

      if (requireLiked) {
        // For unsolicited liked/core swaps, require the exact same authored
        // movement family (`movementSlug`), and avoid replacing bodyweight
        // movements with weighted equipment.
        if (!sameSlug) continue;
        final origBodyweight =
            original.modality.toLowerCase() == 'bodyweight';
        final candBodyweight = cand.modality.toLowerCase() == 'bodyweight';
        if (origBodyweight != candBodyweight) continue;
      } else {
        // For disliked ("never") replacements, allow same slug, same pattern,
        // or fallback to same primary muscle + mechanics + force.
        if (!sameSlug && !samePattern && !(sameMechanics && sameForce)) {
          continue;
        }
      }

      var score = 0;
      if (aff == ExerciseAffinity.core) {
        score += 35;
      } else if (aff == ExerciseAffinity.liked) {
        score += 22;
      }
      if (bioSet.contains(cand.name.toLowerCase())) score += 25;
      if (sameSlug) score += 20;
      if (samePattern) score += 12;
      if (sameMechanics) score += 8;
      if (sameForce) score += 5;
      if (samePlane) score += 4;
      if (cand.programmingCommonness == 'basic') {
        score += 6;
      } else if (cand.programmingCommonness == 'common') {
        score += 4;
      }

      if (score > bestScore) {
        bestScore = score;
        best = cand;
      }
    }

    return best;
  }

  static String? _equipmentVariantFor(
    PersonalizableExercise ex,
    String? previousVariant,
  ) {
    if (previousVariant == null || previousVariant.isEmpty) return null;
    final mod = ex.modality.toLowerCase();
    if (mod.startsWith('machine')) return 'machine';
    if (mod == 'bodyweight') return null;
    return mod;
  }
}

class _SwapProposal {
  final String originalName;
  final PersonalizableExercise replacement;
  final PersonalizationReason reason;
  final String explanation;

  const _SwapProposal({
    required this.originalName,
    required this.replacement,
    required this.reason,
    required this.explanation,
  });
}
