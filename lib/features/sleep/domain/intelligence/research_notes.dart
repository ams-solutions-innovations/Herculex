import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';

/// One published finding shown next to what the user's own data says, or in
/// its place until there is enough of it. The wording stays within what the
/// source supports.
class ResearchNote {
  const ResearchNote({
    required this.id,
    required this.exposures,
    required this.text,
    required this.source,
  });

  final String id;

  /// The exposures the note speaks to. Empty for notes about something other
  /// than the day before (debt, regularity, strain).
  final Set<DayExposure> exposures;
  final String text;
  final String source;
}

const researchNotes = <ResearchNote>[
  ResearchNote(
    id: 'alcohol',
    exposures: {DayExposure.alcohol},
    text:
        'In studies, alcohol before bed reduced REM sleep even at low doses, '
        'and each extra drink came with about 2.5 bpm higher sleeping heart '
        'rate and lower HRV.',
    source:
        'Gardiner et al. 2025 meta-analysis; 2026 real-world wearable study',
  ),
  ResearchNote(
    id: 'lateCaffeine',
    exposures: {DayExposure.lateCaffeine},
    text:
        'Across 24 studies, caffeine cut total sleep by about 45 minutes. A '
        'regular coffee needed about 9 hours before bed to leave sleep '
        'untouched; a strong pre-workout about 13 hours.',
    source: 'Gardiner et al. 2023, Sleep Medicine Reviews',
  ),
  ResearchNote(
    id: 'lateTraining',
    exposures: {
      DayExposure.lateSession,
      DayExposure.hardSession,
      DayExposure.heavyLowerBody,
    },
    text:
        'In almost 15,000 people, hard sessions that ended less than 4 hours '
        'before sleep went with later sleep, a higher sleeping heart rate and '
        'lower HRV. Sessions that ended 4 or more hours before bed showed no '
        'link.',
    source: '2025 wearable cohort, 4 million nights',
  ),
  ResearchNote(
    id: 'lateEating',
    exposures: {
      DayExposure.heavyDinner,
      DayExposure.highCarbDinner,
      DayExposure.highFatDinner,
      DayExposure.lateMeal,
    },
    text:
        'Eating within 3 hours of bed went with more night-time awakenings in '
        'one survey (28% vs 19%). The evidence is weaker than for caffeine or '
        'alcohol.',
    source: 'Chung et al. 2020; 2024 scoping review',
  ),
  ResearchNote(
    id: 'luteal',
    exposures: {DayExposure.lutealPhase},
    text:
        'Temperature, resting heart rate and breathing rate usually run '
        'higher and HRV lower in the luteal phase, so these nights are '
        'compared with that in mind.',
    source: 'Cycle studies with wearables, >42,000 cycles',
  ),
  ResearchNote(
    id: 'debt',
    exposures: {},
    text:
        "After a week of short sleep, one long night doesn't fully restore "
        'you; in lab studies recovery took several nights.',
    source: 'Van Dongen et al. 2003; Kitamura et al. 2016',
  ),
  ResearchNote(
    id: 'regularity',
    exposures: {},
    text:
        'In UK Biobank, people with more regular sleep timing had lower '
        'mortality, independent of how long they slept.',
    source: 'Windred et al. 2024, 60,977 people',
  ),
  ResearchNote(
    id: 'strain',
    exposures: {},
    text:
        'A higher sleeping heart rate together with lower HRV, faster '
        'breathing or warmer skin shows up with heavy training, alcohol, '
        'stress, late meals and the start of an illness alike.',
    source: 'Wearable illness studies; prospective validation',
  ),
];

/// The note with [id].
ResearchNote researchNoteById(String id) =>
    researchNotes.firstWhere((n) => n.id == id);
