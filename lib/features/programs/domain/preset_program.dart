/// Metadata for one bundled preset program in the marketplace catalog
/// (`assets/programs/catalog.json`). The full prescription lives in the
/// sibling CSV named by [file]; this is just enough to render a browse card
/// and drive search/filtering without parsing every program on the list.
class PresetProgramMeta {
  final String id;
  final String name;
  final String file;
  final String description;
  final int weeks;
  final int daysPerWeek;
  final String level; // beginner | intermediate | advanced
  final String goal; // strength | hypertrophy | general
  final String periodization;
  final String icon;

  const PresetProgramMeta({
    required this.id,
    required this.name,
    required this.file,
    required this.description,
    required this.weeks,
    required this.daysPerWeek,
    required this.level,
    required this.goal,
    required this.periodization,
    this.icon = '🏋️',
  });

  factory PresetProgramMeta.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final name = json['name'] as String;
    final rawIcon = (json['icon'] as String?)?.trim();
    return PresetProgramMeta(
      id: id,
      name: name,
      file: json['file'] as String,
      description: json['description'] as String,
      weeks: json['weeks'] as int,
      daysPerWeek: json['daysPerWeek'] as int,
      level: json['level'] as String,
      goal: json['goal'] as String,
      periodization: json['periodization'] as String,
      icon: (rawIcon != null && rawIcon.isNotEmpty)
          ? rawIcon
          : _fallbackIconForPreset(id, name),
    );
  }

  static String _fallbackIconForPreset(String id, String name) {
    switch (id) {
      case 'bear_mode_conjugate':
        return '🐻';
      case 'upper_lower_4day':
        return '⚡';
      case 'ppl_6day':
        return '🔥';
      case 'powerbuilding_aba':
        return '⚖️';
      case 'hybrid_fatloss':
        return '⏱️';
      case 'upper_lower_upper_3day':
        return '💪';
      case 'superman_aesthetics':
        return '🦸';
      case 'v_taper_3stage':
        return '🔺';
      default:
        return '🏋️';
    }
  }
}
