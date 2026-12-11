import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/outlook_suggestions.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/research_notes.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';

PersonalPattern _pattern(
  DayExposure exposure, {
  PatternOutcome outcome = PatternOutcome.totalSleep,
  double delta = -40,
  double effectMads = 1.0,
}) => PersonalPattern(
  exposure: exposure,
  outcome: outcome,
  nWith: 9,
  nWithout: 40,
  medianWith: 400,
  medianWithout: 440,
  delta: delta,
  effectMads: effectMads,
  consistency: 0.8,
  nOnEffectSide: 7,
  pValue: 0.01,
  strength: PatternStrength.consistent,
);

SleepDebtResult _debt(double hours) => SleepDebtResult(
  debtHours: hours,
  debtHoursWeekAgo: 0,
  series: const [],
  missingNights: 0,
);

TonightOutlook _outlook({
  Set<DayExposure> today = const {},
  List<PersonalPattern> patterns = const [],
  double debt = 0,
  double need = 8,
  DateTime? wake,
  DateTime? usualBedtime,
  bool use24h = true,
}) => buildTonightOutlook(
  exposuresToday: today,
  patterns: patterns,
  debt: _debt(debt),
  needHours: need,
  usualWakeTomorrow: wake,
  usualBedtime: usualBedtime,
  use24h: use24h,
);

void main() {
  group('expected effects', () {
    test("come from today's exposures only", () {
      final o = _outlook(
        today: {DayExposure.alcohol},
        patterns: [
          _pattern(DayExposure.alcohol),
          _pattern(DayExposure.lateCaffeine),
        ],
      );

      expect(o.expected.map((p) => p.exposure), [DayExposure.alcohol]);
    });

    test('better-direction patterns are not warnings', () {
      final o = _outlook(
        today: {DayExposure.hardSession},
        // Longer sleep after hard sessions is good news.
        patterns: [_pattern(DayExposure.hardSession, delta: 30)],
      );

      expect(o.expected, isEmpty);
    });

    test('a later bedtime is the worse direction', () {
      final o = _outlook(
        today: {DayExposure.lateSession},
        patterns: [
          _pattern(
            DayExposure.lateSession,
            outcome: PatternOutcome.bedtime,
            delta: 35,
          ),
        ],
      );

      expect(o.expected, hasLength(1));
    });

    test('the three biggest come first', () {
      final o = _outlook(
        today: {
          DayExposure.alcohol,
          DayExposure.lateCaffeine,
          DayExposure.lateMeal,
          DayExposure.highSodium,
        },
        patterns: [
          _pattern(DayExposure.alcohol, effectMads: 0.8),
          _pattern(DayExposure.lateCaffeine, effectMads: -2.0),
          _pattern(DayExposure.lateMeal, effectMads: 1.4),
          _pattern(DayExposure.highSodium, effectMads: 0.6),
        ],
      );

      expect(o.expected.map((p) => p.exposure), [
        DayExposure.lateCaffeine,
        DayExposure.lateMeal,
        DayExposure.alcohol,
      ]);
    });
  });

  group('research notes', () {
    test('stand in until a personal pattern exists', () {
      final o = _outlook(
        today: {DayExposure.alcohol, DayExposure.lateCaffeine},
        patterns: [_pattern(DayExposure.alcohol)],
      );

      expect(o.research.map((n) => n.id), ['lateCaffeine']);
    });

    test('a better-direction pattern also holds the note back', () {
      final o = _outlook(
        today: {DayExposure.alcohol},
        patterns: [_pattern(DayExposure.alcohol, delta: 25)],
      );

      expect(o.research, isEmpty);
    });

    test('one note covers every exposure it names', () {
      final o = _outlook(
        today: {DayExposure.lateSession, DayExposure.hardSession},
      );

      expect(o.research.map((n) => n.id), ['lateTraining']);
    });

    test('the notes carry the published wording and a source', () {
      expect(researchNoteById('debt').source, contains('Van Dongen'));
      expect(researchNoteById('regularity').text, contains('UK Biobank'));
      expect(
        researchNotes.every((n) => n.text.isNotEmpty && n.source.isNotEmpty),
        isTrue,
      );
      expect({
        for (final n in researchNotes) n.id,
      }, hasLength(researchNotes.length));
    });
  });

  group('suggested bedtime', () {
    test('covers need plus at most one hour of debt', () {
      final o = _outlook(wake: DateTime(2026, 12, 10, 7), need: 8, debt: 3);

      expect(o.suggestedBedtime, DateTime(2026, 12, 9, 21, 45));
    });

    test('repays only the debt there is', () {
      final o = _outlook(wake: DateTime(2026, 12, 10, 7), need: 8, debt: 0.5);

      // 07:00 − 8 h − 30 min − 15 min = 22:15.
      expect(o.suggestedBedtime, DateTime(2026, 12, 9, 22, 15));
    });

    test('rounds to five minutes', () {
      final o = _outlook(wake: DateTime(2026, 12, 10, 6, 52), need: 7.5);

      // 06:52 − 7 h 30 min − 15 min = 23:07 → 23:05.
      expect(o.suggestedBedtime, DateTime(2026, 12, 9, 23, 5));
    });

    test('is unknown when the usual wake is unknown', () {
      expect(_outlook(debt: 2).suggestedBedtime, isNull);
    });

    test('the debt is carried along', () {
      expect(_outlook(debt: 2.5).debtHours, 2.5);
    });
  });

  group('suggestions', () {
    test('caffeine cut-off is nine hours before the usual bedtime', () {
      final s = suggestionsFor(
        {DayExposure.lateCaffeine},
        usualBedtime: DateTime(2026, 12, 8, 23),
        use24h: true,
      ).single;

      expect(s.tonight, 'No more caffeine today.');
      expect(s.nextTime, 'Set your caffeine cut-off at 14:00.');
      expect(s.addresses, DayExposure.lateCaffeine);
    });

    test('the cut-off follows the 12-hour clock setting', () {
      final s = suggestionsFor(
        {DayExposure.lateCaffeine},
        usualBedtime: DateTime(2026, 12, 8, 23),
        use24h: false,
      ).single;

      expect(s.nextTime, 'Set your caffeine cut-off at 2:00 PM.');
    });

    test('without a usual bedtime the cut-off is a rule of thumb', () {
      final s = suggestionsFor(
        {DayExposure.lateCaffeine},
        usualBedtime: null,
        use24h: true,
      ).single;

      expect(s.nextTime, 'Set your caffeine cut-off about 9 hours before bed.');
    });

    test('related exposures give one suggestion', () {
      final s = suggestionsFor(
        {
          DayExposure.lateSession,
          DayExposure.hardSession,
          DayExposure.heavyLowerBody,
          DayExposure.highVolume,
          DayExposure.heavyDinner,
          DayExposure.lateMeal,
        },
        usualBedtime: null,
        use24h: true,
      );

      expect(s.map((x) => x.id), ['windDown', 'lightEvening']);
      expect(
        s.first.tonight,
        'Give yourself a longer wind-down: dim lights, a warm shower and 20 '
        'calm minutes before bed.',
      );
      expect(
        s.first.nextTime,
        'Finish hard or heavy leg sessions at least 4 hours before bed.',
      );
    });

    test('every exposure with advice has it, the rest have none', () {
      for (final e in DayExposure.values) {
        final next = nextTimeSuggestionFor(e, usualBedtime: null, use24h: true);
        final expectsAdvice = !{
          DayExposure.trainingDay,
          DayExposure.restDay,
          DayExposure.fastingOvernight,
          DayExposure.highSteps,
          DayExposure.lutealPhase,
        }.contains(e);
        expect(next != null, expectsAdvice, reason: e.name);
      }
    });

    test('the outlook carries them', () {
      final o = _outlook(
        today: {DayExposure.alcohol, DayExposure.stress},
        usualBedtime: DateTime(2026, 12, 8, 23),
      );

      expect(o.suggestions.map((s) => s.id), ['alcohol', 'stress']);
    });
  });

  test('a quiet day gives an empty outlook', () {
    final o = _outlook(
      today: {DayExposure.restDay, DayExposure.highSteps},
      patterns: [_pattern(DayExposure.alcohol)],
      wake: DateTime(2026, 12, 10, 7),
    );

    expect(o.isEmpty, isTrue);
    expect(o.expected, isEmpty);
    expect(o.research, isEmpty);
    expect(o.suggestions, isEmpty);
  });

  test('a day with a warning is not empty', () {
    expect(_outlook(today: {DayExposure.alcohol}).isEmpty, isFalse);
  });
}
