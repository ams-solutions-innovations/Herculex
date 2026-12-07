import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workouts/domain/workout_name_generator.dart';

/// A selectable preset workout/program emoji option with an accessible label.
class WorkoutIconChoice {
  final String emoji;
  final String label;

  const WorkoutIconChoice(this.emoji, this.label);
}

/// Resolves and generates fitting emoji icons for workouts, templates, and
/// training programs based on trained exercises, split names, or catalog IDs.
class WorkoutIconGenerator {
  const WorkoutIconGenerator._();

  static const String defaultWorkoutIcon = '🏋️';
  static const String defaultProgramIcon = '🗓️';

  static const List<WorkoutIconChoice> choices = [
    WorkoutIconChoice('🏋️', 'Full Body / Strength'),
    WorkoutIconChoice('💪', 'Upper / Chest'),
    WorkoutIconChoice('🦾', 'Arms'),
    WorkoutIconChoice('🦵', 'Legs / Lower'),
    WorkoutIconChoice('🍑', 'Glutes'),
    WorkoutIconChoice('🔥', 'Push / Intensity'),
    WorkoutIconChoice('🧲', 'Pull / Back'),
    WorkoutIconChoice('⚡', 'Power / Quick'),
    WorkoutIconChoice('🪨', 'Core / Abs'),
    WorkoutIconChoice('🏃', 'Cardio'),
    WorkoutIconChoice('⏱️', 'HIIT / GPP'),
    WorkoutIconChoice('🧘', 'Mobility / Recovery'),
    WorkoutIconChoice('🐻', 'Bear Mode'),
    WorkoutIconChoice('⚖️', 'Powerbuilding'),
    WorkoutIconChoice('🏆', 'PR / Peak'),
    WorkoutIconChoice('🚀', 'Progression'),
    WorkoutIconChoice('🎯', 'Skill / Focus'),
    WorkoutIconChoice('🔱', 'Shoulders'),
    WorkoutIconChoice('🥊', 'Conditioning'),
    WorkoutIconChoice('🚴', 'Cycling'),
    WorkoutIconChoice('🧱', 'Foundation'),
    WorkoutIconChoice('🔋', 'Deload / Recharge'),
    WorkoutIconChoice('💎', 'Bench / Heavy'),
    WorkoutIconChoice('🏔️', 'Endurance'),
  ];

  static const Map<String, String> presetProgramIcons = {
    'upper_lower_4day': '⚡',
    'ppl_6day': '🔥',
    'bear_mode_conjugate': '🐻',
    'powerbuilding_aba': '⚖️',
    'hybrid_fatloss': '⏱️',
    'upper_lower_upper_3day': '💪',
    'superman_aesthetics': '🦸',
    'v_taper_3stage': '🔺',
  };

  /// Trims a user-supplied icon string and returns `null` when blank.
  static String? normalizeIcon(String? icon) {
    if (icon == null) return null;
    final trimmed = icon.trim();
    if (trimmed.isEmpty) return null;
    return trimmed;
  }

  /// Picks an appropriate emoji icon for a workout based on its exercises,
  /// falling back to [fallbackName] when empty or unclassified.
  static String fromExercises(
    List<ExerciseCatalogData> exercises, {
    String? fallbackName,
  }) {
    if (exercises.isEmpty) {
      if (fallbackName != null && fallbackName.trim().isNotEmpty) {
        return fromName(fallbackName);
      }
      return '⚡';
    }

    final counts = <MuscleTargetGroup, int>{};
    for (final ex in exercises) {
      final group = WorkoutNameGenerator.classifyMuscle(
        ex.primaryMuscle,
        force: ex.force,
        movementPattern: ex.movementPattern,
        exerciseName: ex.name,
        category: ex.category,
      );
      if (group != MuscleTargetGroup.other) {
        counts[group] = (counts[group] ?? 0) + 1;
      }
    }

    int countOf(MuscleTargetGroup group) => counts[group] ?? 0;
    final total = counts.values.fold(0, (a, b) => a + b);
    if (total == 0) {
      return fallbackName != null ? fromName(fallbackName) : defaultWorkoutIcon;
    }

    final cardio = countOf(MuscleTargetGroup.cardio);
    final mobility = countOf(MuscleTargetGroup.mobility);
    final core = countOf(MuscleTargetGroup.core);
    final neck = countOf(MuscleTargetGroup.neck);
    final chest = countOf(MuscleTargetGroup.chest);
    final back = countOf(MuscleTargetGroup.back);
    final frontDelts = countOf(MuscleTargetGroup.frontSideDelts);
    final rearDelts = countOf(MuscleTargetGroup.rearDelts);
    final biceps = countOf(MuscleTargetGroup.biceps);
    final triceps = countOf(MuscleTargetGroup.triceps);
    final forearms = countOf(MuscleTargetGroup.forearms);
    final quads = countOf(MuscleTargetGroup.quads);
    final hamstrings = countOf(MuscleTargetGroup.hamstrings);
    final glutes = countOf(MuscleTargetGroup.glutes);
    final calves = countOf(MuscleTargetGroup.calves);

    final lower = quads + hamstrings + glutes + calves;
    final arms = biceps + triceps + forearms;
    final push = chest + frontDelts + triceps;
    final pull = back + biceps + rearDelts + forearms;
    final upper =
        chest + back + frontDelts + rearDelts + biceps + triceps + forearms;

    if (cardio > 0 && cardio * 2 >= total) return '🏃';
    if (mobility > 0 && mobility * 2 >= total) return '🧘';
    if (core + neck > 0 && core + neck == total) return '🪨';

    if (lower > 0 && upper == 0) {
      if (glutes > 0 && glutes >= quads + hamstrings) return '🍑';
      return '🦵';
    }

    if (upper > 0 && lower == 0) {
      final onlyArms =
          arms > 0 &&
          chest == 0 &&
          back == 0 &&
          frontDelts == 0 &&
          rearDelts == 0;
      if (onlyArms) return '🦾';

      final shouldersOnly =
          frontDelts + rearDelts > 0 &&
          chest == 0 &&
          back == 0 &&
          biceps == 0 &&
          triceps == 0;
      if (shouldersOnly) return '🔱';

      if (push > 0 && pull == 0) {
        if (chest > 0 && frontDelts == 0 && triceps == 0) return '💪';
        return '🔥';
      }
      if (pull > 0 && push == 0) {
        return '🧲';
      }
      return '💪';
    }

    if (upper > 0 && lower > 0) {
      return defaultWorkoutIcon;
    }

    if (fallbackName != null && fallbackName.trim().isNotEmpty) {
      return fromName(fallbackName);
    }
    return defaultWorkoutIcon;
  }

  /// Picks an appropriate emoji icon from a workout, day, or program title.
  static String fromName(String? name) {
    final normalized = name?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) return defaultWorkoutIcon;

    bool hasAny(List<String> keywords) => keywords.any(normalized.contains);

    if (normalized.contains('bear')) return '🐻';
    if (normalized.contains('powerbuild')) return '⚖️';
    if (hasAny(['5/3/1', '531'])) return '🏆';
    if (normalized.contains('gzclp')) return '🧱';
    if (hasAny([
      'gpp',
      'hiit',
      'circuit',
      'metcon',
      'tabata',
      'emom',
      'amrap',
      'hybrid',
      'fat loss',
    ])) {
      return '⏱️';
    }
    if (hasAny(['glute', 'booty', 'hip thrust'])) return '🍑';
    if (hasAny(['deload', 'recover', 'recharge'])) return '🔋';
    if (hasAny(['mobil', 'stretch', 'yoga', 'prehab'])) return '🧘';
    if (hasAny(['box', 'mma', 'kickbox', 'combat'])) return '🥊';
    if (hasAny(['cycl', 'bike', 'spin'])) return '🚴';
    if (hasAny(['cardio', 'run', 'jog', 'sprint', 'swim', 'erg', 'rowing'])) {
      return '🏃';
    }
    if (hasAny([
      'leg',
      'squat',
      'lower',
      'quad',
      'hamstring',
      'calf',
      'calves',
    ])) {
      return '🦵';
    }
    if (hasAny(['arm', 'bicep', 'tricep', 'forearm'])) return '🦾';
    if (hasAny([
      'deadlift',
      'hinge',
      'conjugate',
      'power',
      'explosive',
      'dynamic',
      'quick',
    ])) {
      return '⚡';
    }
    if (normalized.contains('push')) return '🔥';
    if (hasAny(['pull', 'back', 'lat', 'trap', 'row'])) return '🧲';
    if (hasAny(['shoulder', 'delt', 'ohp'])) return '🔱';
    if (hasAny(['upper', 'chest', 'bench', 'pec', 'press', 'hypertrophy'])) {
      return '💪';
    }
    if (hasAny(['core', 'abs', 'plank', 'neck'])) return '🪨';
    if (hasAny([
      'full body',
      'fullbody',
      'total body',
      'workout a',
      'workout b',
      'day a',
      'day b',
      'day c',
      'day d',
      'strength',
    ])) {
      return '🏋️';
    }
    return defaultWorkoutIcon;
  }

  /// Resolves the icon to display for a workout session, preferring [storedIcon],
  /// then exercise classification, then [sessionName].
  static String resolveSessionIcon({
    String? storedIcon,
    String? sessionName,
    List<ExerciseCatalogData> exercises = const [],
  }) {
    final explicit = normalizeIcon(storedIcon);
    if (explicit != null) return explicit;
    if (exercises.isNotEmpty) {
      return fromExercises(exercises, fallbackName: sessionName);
    }
    return fromName(sessionName);
  }

  /// Resolves the icon to display for a workout template.
  static String resolveTemplateIcon({
    String? storedIcon,
    String? templateName,
    List<ExerciseCatalogData> exercises = const [],
  }) {
    return resolveSessionIcon(
      storedIcon: storedIcon,
      sessionName: templateName,
      exercises: exercises,
    );
  }

  /// Resolves the icon to display for a training program / block.
  static String resolveProgramIcon({
    String? storedIcon,
    String? presetId,
    String? programName,
    String? goal,
  }) {
    final explicit = normalizeIcon(storedIcon);
    if (explicit != null) return explicit;
    if (presetId != null) {
      final preset = presetProgramIcons[presetId];
      if (preset != null) return preset;
    }
    final byName = fromName(programName);
    if (byName != defaultWorkoutIcon) return byName;
    if (goal == 'hypertrophy') return '💪';
    if (goal == 'general') return '⚡';
    return defaultWorkoutIcon;
  }

  /// Resolves the icon to display for a program day inside a training block.
  static String resolveProgramDayIcon({
    String? storedIcon,
    String? dayName,
    List<ExerciseCatalogData> exercises = const [],
  }) {
    final explicit = normalizeIcon(storedIcon);
    if (explicit != null) return explicit;
    final trimmed = dayName?.trim().toLowerCase() ?? '';
    if (trimmed.contains('gpp') ||
        trimmed.contains('conditioning') ||
        trimmed.contains('hiit')) {
      return '⏱️';
    }
    if (trimmed.contains('deadlift')) return '⚡';
    if (trimmed.contains('squat')) return '🦵';
    if (trimmed.contains('bench')) return '💪';
    if (trimmed.contains('arm')) return '🦾';
    if (exercises.isNotEmpty) {
      return fromExercises(exercises, fallbackName: dayName);
    }
    return fromName(dayName);
  }
}
