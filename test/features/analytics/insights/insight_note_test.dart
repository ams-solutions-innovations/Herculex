import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trend_text.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_trends.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';

final _now = DateTime(2026, 12, 9, 12);

PersonalPattern _pattern({
  DayExposure exposure = DayExposure.alcohol,
  PatternOutcome outcome = PatternOutcome.deep,
  double delta = -18,
  String first = '2026-11-17',
  String last = '2026-12-08',
}) => PersonalPattern(
  exposure: exposure,
  outcome: outcome,
  nWith: 4,
  nWithout: 17,
  medianWith: 70 + delta,
  medianWithout: 70,
  delta: delta,
  effectMads: delta / 10,
  consistency: 0.75,
  nOnEffectSide: 3,
  pValue: 0.01,
  strength: PatternStrength.emerging,
  firstNightIso: first,
  lastNightIso: last,
  solidStretch: false,
);

/// A weight trend read over [range] from weigh-ins [daysAgo].
TrendRead _weight(List<int> daysAgo, {TrendRange range = TrendRange.months3}) {
  final source = TrendSource(
    kind: TrendKind.weight,
    label: 'Weight',
    points: [
      for (final d in daysAgo)
        (date: DateTime(2026, 12, 9 - d), value: 80 + d / 10),
    ],
    format: (v) => '${v.toStringAsFixed(1)} kg',
    formatChange: (v) => signed(v, 'kg'),
  );
  return readTrend(source, range, _now)!;
}

void main() {
  group('a sleep pattern note', () {
    test('says what was measured and how sure it is', () {
      final note = patternNote(_pattern())!;

      expect(note.area, InsightArea.sleep);
      expect(note.title, 'Alcohol → deep sleep');
      expect(
        note.sentence,
        'Your deep sleep was 18 min shorter on nights after alcohol.',
      );
      expect(note.confidence, Confidence.early);
      expect(note.badge, 'Early pattern');
      expect(
        note.howSure,
        'How sure: early pattern · 3 weeks, 4 nights after alcohol',
      );
      expect(note.rows, [
        (label: 'After alcohol', value: '52 min'),
        (label: 'Other nights', value: '1h 10m'),
      ]);
      expect(note.bars.map((b) => b.value), [52, 70]);
      expect(note.trendKey, isNull);
    });

    test('picks the word that fits what was compared', () {
      String sentence(PatternOutcome outcome, double delta) =>
          patternNote(_pattern(outcome: outcome, delta: delta))!.sentence;

      expect(
        sentence(PatternOutcome.totalSleep, 30),
        'Your total sleep was 30 min longer on nights after alcohol.',
      );
      expect(
        sentence(PatternOutcome.awake, 12),
        'Your time awake was 12 min longer on nights after alcohol.',
      );
      expect(
        sentence(PatternOutcome.bedtime, -25),
        'Your bedtime was 25 min earlier on nights after alcohol.',
      );
      expect(
        sentence(PatternOutcome.sleepingHr, 4),
        'Your sleeping heart rate was 4 bpm higher on nights after alcohol.',
      );
      expect(
        sentence(PatternOutcome.hrv, -7),
        'Your HRV was 7 ms lower on nights after alcohol.',
      );
    });

    test('there is none under two weeks', () {
      expect(patternNote(_pattern(first: '2026-11-26')), isNull);
    });
  });

  group('a stage pattern', () {
    test('says its numbers are estimates', () {
      expect(patternNote(_pattern())!.caveat, 'Stage numbers are estimates.');
    });
  });

  group('a trend note', () {
    test('one old weigh-in and a recent burst is not solid', () {
      final note = trendNote(_weight([80, 14, 10, 6, 1]), _now);

      expect(note.confidence, Confidence.early);
      expect(note.badge, 'Early pattern');
    });

    test('one old weigh-in and three weeks of daily ones is not solid', () {
      final note = trendNote(
        _weight([80, for (var i = 20; i >= 0; i--) i]),
        _now,
      );

      expect(note.confidence, Confidence.early);
    });

    test('eight weekly weigh-ins are solid', () {
      final read = _weight([for (var i = 0; i < 8; i++) 7 * i]);
      final note = trendNote(read, _now);

      expect(note.confidence, Confidence.solid);
      expect(note.badge, isNull);
      expect(note.howSure, 'How sure: solid · 7 weeks, 8 entries');
      expect(note.area, InsightArea.body);
      expect(note.title, 'Weight');
      expect(note.sentence, trendMeaning(read));
      expect(note.trendKey, 'weight');
      expect(note.rows.map((r) => r.label), [
        'Now',
        'Change over 3 months',
        'Per week',
      ]);
      expect(note.rows.first.value, read.source.format(read.latest));
    });

    test('only the last 91 days count as evidence', () {
      final read = _weight([
        200,
        150,
        for (var i = 0; i < 5; i++) 4 * i,
      ], range: TrendRange.year);
      expect(
        trendNote(read, _now).howSure,
        'How sure: early pattern · 2 weeks, 5 entries',
      );
    });

    test('each measure sits in its own area', () {
      InsightArea area(TrendKind kind) {
        final source = TrendSource(
          kind: kind,
          label: 'x',
          points: [
            for (var i = 0; i < 4; i++)
              (date: DateTime(2026, 12, 9 - 7 * i), value: 100.0 - i),
          ],
          format: (v) => '$v',
          formatChange: (v) => '$v',
        );
        return trendNote(
          readTrend(source, TrendRange.months3, _now)!,
          _now,
        ).area;
      }

      expect(area(TrendKind.restingHr), InsightArea.body);
      expect(area(TrendKind.lift), InsightArea.training);
      expect(area(TrendKind.sleep), InsightArea.sleep);
      expect(area(TrendKind.protein), InsightArea.food);
    });
  });
}
