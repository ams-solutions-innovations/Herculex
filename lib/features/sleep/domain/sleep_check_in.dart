/// How the night felt, worst to best.
enum SleepMood {
  awful(1, 'Awful'),
  poor(2, 'Poor'),
  okay(3, 'Okay'),
  good(4, 'Good'),
  great(5, 'Great');

  const SleepMood(this.value, this.label);

  /// What is stored, so a value never changes once released.
  final int value;

  final String label;

  /// The face on the night score's 0 to 100 scale.
  int get feltScore => (value - 1) * 25;

  static SleepMood? fromValue(Object? value) {
    for (final mood in SleepMood.values) {
      if (mood.value == value) return mood;
    }
    return null;
  }
}

/// What only the morning knows. The evening's causes are `SleepTag`s.
enum MorningFeeling {
  wokeOften('woke_often', 'Woke up a lot'),
  vividDreams('vivid_dreams', 'Vivid dreams'),
  tooHot('too_hot', 'Too hot'),
  groggy('groggy', 'Groggy'),
  headache('headache', 'Headache');

  const MorningFeeling(this.id, this.label);

  /// What is stored, so an id never changes once released.
  final String id;

  final String label;
}

/// The user's own rating of one night, filed under that night's `dateIso`.
class SleepCheckIn {
  const SleepCheckIn({
    required this.dateIso,
    required this.mood,
    required this.savedAt,
    this.feelings = const {},
    this.note,
  });

  final String dateIso;
  final SleepMood mood;
  final Set<MorningFeeling> feelings;
  final String? note;
  final DateTime savedAt;

  /// The same check-in with a new rating: reasons and note stay.
  SleepCheckIn rated(SleepMood mood, DateTime at) => SleepCheckIn(
    dateIso: dateIso,
    mood: mood,
    feelings: feelings,
    note: note,
    savedAt: at,
  );

  Map<String, Object?> toJson() => {
    'mood': mood.value,
    'feelings': [
      for (final feeling in MorningFeeling.values)
        if (feelings.contains(feeling)) feeling.id,
    ],
    if (note != null) 'note': note,
    'savedAt': savedAt.toIso8601String(),
  };

  /// Null when [json] holds no rating this build knows. An unknown feeling,
  /// written by a newer build, is skipped.
  static SleepCheckIn? fromJson(String dateIso, Map<String, dynamic> json) {
    final mood = SleepMood.fromValue(json['mood']);
    if (mood == null) return null;
    final ids = json['feelings'] is List ? json['feelings'] as List : const [];
    final note = json['note'];
    return SleepCheckIn(
      dateIso: dateIso,
      mood: mood,
      feelings: {
        for (final feeling in MorningFeeling.values)
          if (ids.contains(feeling.id)) feeling,
      },
      note: note is String ? note : null,
      savedAt:
          DateTime.tryParse('${json['savedAt']}') ?? DateTime.parse(dateIso),
    );
  }
}

/// The rating next to what the watch measured.
enum FeltVsMeasured { worse, better, agrees }

/// How far apart the rating and the night score may be and still agree.
const feltAgreementPoints = 20;

/// Compares the two numbers shown side by side: the face and the night score.
FeltVsMeasured compareFeltToMeasured(SleepMood mood, int score) {
  final gap = mood.feltScore - score;
  if (gap < -feltAgreementPoints) return FeltVsMeasured.worse;
  if (gap > feltAgreementPoints) return FeltVsMeasured.better;
  return FeltVsMeasured.agrees;
}
