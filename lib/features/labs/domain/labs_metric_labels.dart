/// Screen names for the metric keys Labs reads.
library;

import 'package:herculex/features/supplements/domain/supplement_presets.dart';
import 'package:herculex/features/workouts/domain/equipment_variants.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';

const labsMetricLabels = {
  'exercise_load': 'Progression through load',
  'exercise_reps': 'Progression through repetitions',
  'exercise_sets': 'Progression through working sets',
  'supplement_dose': 'Recorded supplement dose',
  'muscle_sets': 'Primary-muscle working sets',
  'set_type': 'Working sets by technique',
  'rep_band_1_5': 'Low-rep working sets (1–5)',
  'rep_band_6_12': 'Moderate-rep working sets (6–12)',
  'rep_band_13_30': 'High-rep working sets (13–30)',
  'e1rm': 'Estimated 1RM',
  'bodyweight': 'Bodyweight',
  'body_fat': 'Body fat',
  'neck': 'Neck',
  'chest': 'Chest',
  'arms_l': 'Arm (left)',
  'arms_r': 'Arm (right)',
  'waist': 'Waist',
  'hips': 'Hips',
  'thigh_l': 'Thigh (left)',
  'thigh_r': 'Thigh (right)',
  'calf_l': 'Calf (left)',
  'calf_r': 'Calf (right)',
  'back': 'Back',
  'sleep_hours': 'Sleep duration',
  'training_minutes': 'Training duration',
  'working_sets': 'Working sets',
  'reps': 'Repetitions',
  'rpe': 'Recorded effort',
  'density': 'Working sets per minute',
  'advanced_fraction': 'Advanced-set share',
  'superset_fraction': 'Superset share',
  'kcal': 'Recorded energy intake',
  'protein': 'Recorded protein',
  'protein_g_kg': 'Protein per kg',
  'carbs': 'Recorded carbohydrates',
  'fat': 'Recorded fat',
  'fiber': 'Recorded fibre',
  'fasting_hours': 'Fasting duration',
  'steps': 'Steps',
  'active_kcal': 'Active calories',
  'water_ml': 'Water',
  'resting_hr': 'Resting heart rate',
  'energy': 'Energy',
  'stress': 'Stress',
  'pain': 'Soreness',
  'hunger': 'Hunger',
  'digestion': 'Digestive discomfort',
  'physique_checkin': 'Physique check-in',
  'training_hour': 'Training start time',
  'rep_mean': 'Mean reps per working set',
  'sleep_quality': 'Sleep quality',
  'caffeine_mg': 'Caffeine',
  'alcohol_units': 'Alcohol',
};

/// What a metric key is called on screen. Some keys carry a name the user
/// typed: 'supplement:Creatine [creatine]', 'custom:Wrist'.
String labsMetricLabel(String metric) {
  final known = labsMetricLabels[metric];
  if (known != null) return known;
  if (metric.startsWith('supplement:')) {
    return _productName(metric.substring('supplement:'.length));
  }
  if (metric.startsWith('custom:')) return metric.substring('custom:'.length);
  return metric;
}

/// What a finding's stratum reads as on screen. The stored value is left as it
/// is: it groups the observations and is part of the finding's id.
String labsStratumLabel(String metric, String stratum) {
  final parts = stratum.split(' · ');
  switch (metric) {
    case 'set_type':
      return _setTypeLabel(stratum);
    case 'supplement_dose':
      // 'Creatine [preset_creatine] · g'
      parts.first = _productName(parts.first);
    case 'exercise_load' || 'exercise_reps' || 'exercise_sets' || 'e1rm':
      // 'Bench press · machine_plate · Raw · RPE 8'. Counted from the end,
      // because the exercise name is the user's to choose.
      if (parts.length >= 4) {
        final at = parts.length - 3;
        parts[at] = equipmentVariantLabel(parts[at]).replaceAll('_', ' ');
      }
  }
  return parts.join(' · ');
}

String _setTypeLabel(String id) {
  for (final type in SetType.values) {
    if (type.id == id) return type.label;
  }
  return id.replaceAll('_', ' ');
}

/// 'Creatine [preset_creatine]' reads 'Creatine'. A product no longer in the
/// tracker has only its id for a name, so a preset's name is looked up from it.
String _productName(String named) {
  final match = RegExp(r'^(.*) \[([^\]]*)\]$').firstMatch(named);
  if (match == null) return named;
  final name = match.group(1)!, id = match.group(2)!;
  if (name != id) return name;
  final preset = SupplementPreset.byKey(id.replaceFirst('preset_', ''));
  return preset?.name ?? 'Removed supplement';
}
