import 'package:herculex/features/profile/domain/anthropometry.dart';
import 'package:herculex/features/profile/domain/profile.dart';

/// Biomechanical profile derived from a user's [Profile] measurements.
///
/// Uses explicit limb/torso ratios from [AnthropometryRatios] when available,
/// falling back to height thresholds (`>= 188 cm` tall, `<= 170 cm` short)
/// matching the ergonomics rules in `assets/data/hercul_rules.json` and
/// `assets/data/exercise_ergonomics.json`.
class BiomechanicsProfile {
  static const double tallThresholdCm = 188.0;
  static const double shortThresholdCm = 170.0;

  final double? heightCm;
  final LegProportion? legProportion;
  final TorsoProportion? torsoProportion;
  final ArmProportion? armProportion;

  const BiomechanicsProfile({
    this.heightCm,
    this.legProportion,
    this.torsoProportion,
    this.armProportion,
  });

  factory BiomechanicsProfile.fromProfile(Profile? profile) {
    if (profile == null) return const BiomechanicsProfile();
    final ratios = AnthropometryRatios(profile);
    return BiomechanicsProfile(
      heightCm: profile.heightCm,
      legProportion: ratios.legProportion,
      torsoProportion: ratios.torsoProportion,
      armProportion: ratios.armProportion,
    );
  }

  bool get isTall => heightCm != null && heightCm! >= tallThresholdCm;
  bool get isShort => heightCm != null && heightCm! <= shortThresholdCm;

  /// True when the lifter has measurable anthropometry or height outside the
  /// average range that triggers biomechanical adaptations.
  bool get hasActionableTraits =>
      favorsLowBarSquat ||
      favorsHighBarSquat ||
      hasLongArmLeverage ||
      hasShortArmLeverage;

  /// True when any height or proportion measurement exists on the profile.
  bool get hasAnyMeasurement =>
      heightCm != null ||
      legProportion != null ||
      torsoProportion != null ||
      armProportion != null;

  /// Long femurs / short torso (or tall height when limb ratios aren't
  /// explicitly short-legged / long-torsoed).
  bool get favorsLowBarSquat {
    if (legProportion == LegProportion.long ||
        torsoProportion == TorsoProportion.short) {
      return true;
    }
    if (legProportion == LegProportion.short ||
        torsoProportion == TorsoProportion.long) {
      return false;
    }
    return isTall;
  }

  /// Long torso / short femurs (or short height when limb ratios aren't
  /// explicitly long-legged / short-torsoed).
  bool get favorsHighBarSquat {
    if (legProportion == LegProportion.short ||
        torsoProportion == TorsoProportion.long) {
      return true;
    }
    if (legProportion == LegProportion.long ||
        torsoProportion == TorsoProportion.short) {
      return false;
    }
    return isShort;
  }

  /// Long arm span (ape index > 1.02) or tall build without measured short arms.
  bool get hasLongArmLeverage {
    if (armProportion == ArmProportion.long) return true;
    if (armProportion == ArmProportion.short ||
        armProportion == ArmProportion.average) {
      return false;
    }
    return isTall;
  }

  /// Short arm span (ape index < 0.98).
  bool get hasShortArmLeverage => armProportion == ArmProportion.short;

  /// Human-readable trait tags for UI display (e.g. "192 cm", "Long legs").
  List<String> get traitSummary {
    final traits = <String>[];
    if (heightCm != null) {
      traits.add('${heightCm!.round()} cm');
    }
    if (legProportion == LegProportion.long) {
      traits.add('Long femurs');
    } else if (legProportion == LegProportion.short) {
      traits.add('Short femurs');
    }
    if (torsoProportion == TorsoProportion.short) {
      traits.add('Short torso');
    } else if (torsoProportion == TorsoProportion.long) {
      traits.add('Long torso');
    }
    if (armProportion == ArmProportion.long) {
      traits.add('Long arms');
    } else if (armProportion == ArmProportion.short) {
      traits.add('Short arms');
    }
    return traits;
  }
}

/// A biomechanical substitution suggestion for a prescribed exercise.
class BiomechanicalRecommendation {
  /// Ordered list of preferred replacement exercise names (canonical catalog
  /// names). The personalizer picks the first available, non-disliked match.
  final List<String> preferredTargets;

  /// Short human-readable explanation for why this adaptation helps.
  final String reason;

  const BiomechanicalRecommendation({
    required this.preferredTargets,
    required this.reason,
  });
}

/// Maps prescribed exercises to biomechanically better-fitting variations
/// given a user's [BiomechanicsProfile].
abstract final class BiomechanicsAdvisor {
  static BiomechanicalRecommendation? recommendForExercise(
    String exerciseName,
    BiomechanicsProfile bio,
  ) {
    if (!bio.hasActionableTraits) return null;
    final key = exerciseName.trim().toLowerCase();

    // ── Squat leverage ────────────────────────────────────────────────────
    if (bio.favorsLowBarSquat) {
      final squatTag = _squatReasonPrefix(bio);
      if (key == 'high-bar back squat' || key == 'barbell back squat') {
        return BiomechanicalRecommendation(
          preferredTargets: const [
            'Low-Bar Back Squat',
            'Safety Bar Squat',
            'Belt Squat',
          ],
          reason:
              '$squatTag — low-bar placement centers the bar over midfoot with less forward-lean strain',
        );
      }
      if (key == 'front squat') {
        return BiomechanicalRecommendation(
          preferredTargets: const [
            'Safety Bar Squat',
            'Low-Bar Back Squat',
            'Belt Squat',
          ],
          reason:
              '$squatTag — Safety Bar or low-bar squat is easier to keep balanced than a front rack',
        );
      }
    } else if (bio.favorsHighBarSquat) {
      final squatTag = _uprightSquatReasonPrefix(bio);
      if (key == 'low-bar back squat') {
        return BiomechanicalRecommendation(
          preferredTargets: const [
            'High-Bar Back Squat',
            'Front Squat',
            'Barbell Back Squat',
          ],
          reason:
              '$squatTag — high-bar squat lets you stay upright and hit deeper quad ROM',
        );
      }
    }

    // ── Deadlift leverage ─────────────────────────────────────────────────
    if (bio.hasShortArmLeverage) {
      if (key == 'conventional deadlift' || key == 'deficit deadlift') {
        return const BiomechanicalRecommendation(
          preferredTargets: [
            'Sumo Deadlift',
            'Trap Bar Deadlift (High Handles)',
          ],
          reason:
              'Short arm span — sumo or high-handle trap bar shortens the pull and protects the lower back',
        );
      }
    } else if (bio.hasLongArmLeverage || bio.favorsLowBarSquat) {
      final dlTag = bio.armProportion == ArmProportion.long
          ? 'Long arms'
          : (bio.heightCm != null
                ? 'Tall build (${bio.heightCm!.round()} cm)'
                : 'Long femurs');
      if (key == 'sumo deadlift') {
        return BiomechanicalRecommendation(
          preferredTargets: const [
            'Conventional Deadlift',
            'Trap Bar Deadlift (High Handles)',
          ],
          reason:
              '$dlTag — conventional stance avoids wide-stance femur crowding and leverages arm length',
        );
      }
      if (key == 'deficit deadlift') {
        return BiomechanicalRecommendation(
          preferredTargets: const [
            'Conventional Deadlift',
            'Romanian Deadlift',
          ],
          reason:
              '$dlTag — already pulls from a steep hip angle; standard conventional lowers lumbar shear',
        );
      }
    }

    // ── Pressing leverage ─────────────────────────────────────────────────
    if (bio.hasLongArmLeverage) {
      final armTag = bio.armProportion == ArmProportion.long
          ? 'Long arms'
          : 'Tall build (${bio.heightCm!.round()} cm)';
      if (key == 'barbell bench press') {
        return BiomechanicalRecommendation(
          preferredTargets: const [
            'Dumbbell Bench Press',
            'Spoto Press',
            'Floor Press',
          ],
          reason:
              '$armTag — dumbbells or Spoto press reduce bottom-end shoulder strain over a longer bar path',
        );
      }
      if (key == 'close grip bench press') {
        return BiomechanicalRecommendation(
          preferredTargets: const ['Floor Press', 'Spoto Press'],
          reason:
              '$armTag — floor press keeps heavy triceps overload while protecting shoulders at the bottom',
        );
      }
      if (key == 'larsen press') {
        return BiomechanicalRecommendation(
          preferredTargets: const ['Spoto Press', 'Floor Press'],
          reason:
              '$armTag — Spoto or floor press trims extreme end-range shoulder stress without leg drive',
        );
      }
      if (key == 'behind the neck ohp') {
        return BiomechanicalRecommendation(
          preferredTargets: const [
            'Dumbbell Overhead Press',
            'Seated Smith Machine Overhead Press',
          ],
          reason:
              '$armTag — dumbbell or guided overhead press gives a friendlier shoulder path',
        );
      }
    } else if (bio.hasShortArmLeverage) {
      if (key == 'floor press') {
        return const BiomechanicalRecommendation(
          preferredTargets: ['Barbell Bench Press', 'Dumbbell Bench Press'],
          reason:
              'Short arms — full-ROM bench press gives a deeper chest stretch with naturally compact leverage',
        );
      }
    }

    return null;
  }

  static String _squatReasonPrefix(BiomechanicsProfile bio) {
    if (bio.legProportion == LegProportion.long) return 'Long femurs';
    if (bio.torsoProportion == TorsoProportion.short) return 'Short torso';
    if (bio.heightCm != null) {
      return 'Tall build (${bio.heightCm!.round()} cm)';
    }
    return 'Squat biomechanics';
  }

  static String _uprightSquatReasonPrefix(BiomechanicsProfile bio) {
    if (bio.torsoProportion == TorsoProportion.long) return 'Long torso';
    if (bio.legProportion == LegProportion.short) return 'Short femurs';
    if (bio.heightCm != null) {
      return 'Compact build (${bio.heightCm!.round()} cm)';
    }
    return 'Squat biomechanics';
  }
}
