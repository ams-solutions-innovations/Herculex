import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/analytics/domain/insights/insight_note.dart';
import 'package:herculex/features/analytics/domain/insights/sleep_lift_link.dart';

final _first = DateTime(2026, 10, 1);
DateTime _day(int i, [int step = 3]) => DateTime(2026, 10, 1 + i * step);

/// Sessions every [step] days, each after a night of [hours] lifting [kg].
({List<BriefLift> lifts, List<DayValue> nights, DateTime now}) _data({
  required int sessions,
  required double Function(int i) kg,
  required double Function(int i) hours,
  int step = 3,
}) => (
  lifts: [
    BriefLift(
      exerciseId: 7,
      name: 'Squat',
      points: [
        for (var i = 0; i < sessions; i++) (date: _day(i, step), value: kg(i)),
      ],
    ),
  ],
  nights: [
    for (var i = 0; i < sessions; i++) (date: _day(i, step), value: hours(i)),
  ],
  now: _day(sessions - 1, step).add(const Duration(hours: 20)),
);

SleepLiftLink? _find(
  ({List<BriefLift> lifts, List<DayValue> nights, DateTime now}) d,
) => findSleepLiftLink(lifts: d.lifts, nights: d.nights, now: d.now);

/// Odd sessions follow a short night and are 5 kg lighter.
({List<BriefLift> lifts, List<DayValue> nights, DateTime now}) _alternating({
  int sessions = 16,
  int step = 3,
}) => _data(
  sessions: sessions,
  step: step,
  kg: (i) => i.isOdd ? 100 : 105,
  hours: (i) => i.isOdd ? 6 : 8,
);

void main() {
  test('finds a lift that is higher after longer nights', () {
    final link = _find(_alternating())!;

    expect(link.exerciseId, 7);
    expect(link.lift, 'Squat');
    expect(link.deltaKg, closeTo(5, 0.5));
    expect(link.nLong, 8);
    expect(link.nShort, 8);
    expect(link.first, _first);
    expect(link.last, _day(15));
    expect(link.confidence, Confidence.solid);
  });

  test('it is early until six weeks and six nights of each', () {
    expect(_find(_alternating(sessions: 10))!.confidence, Confidence.early);
  });

  test('progress alone is not a sleep link', () {
    final link = _find(
      _data(sessions: 16, kg: (i) => 100.0 + i, hours: (i) => i < 8 ? 6 : 8),
    );

    expect(link, isNull);
  });

  test('needs four short nights', () {
    final link = _find(
      _data(
        sessions: 16,
        kg: (i) => i < 3 ? 100 : 105,
        hours: (i) => i < 3 ? 6 : 8,
      ),
    );

    expect(link, isNull);
  });

  test('needs two weeks', () {
    expect(_find(_alternating(sessions: 13, step: 1)), isNull);
  });

  test('a small or scattered difference is not shown', () {
    expect(
      _find(
        _data(
          sessions: 16,
          kg: (i) => i.isOdd ? 100 : 101,
          hours: (i) => i.isOdd ? 6 : 8,
        ),
      ),
      isNull,
    );
  });

  test('one old session and a burst is not solid', () {
    // One session in September, then twelve a few days apart.
    DateTime on(int i) => i == 0
        ? DateTime(2026, 9, 1)
        : DateTime(2026, 11, 1).add(Duration(hours: 24 * 2 * i));
    final link = findSleepLiftLink(
      lifts: [
        BriefLift(
          exerciseId: 7,
          name: 'Squat',
          points: [
            for (var i = 0; i < 15; i++)
              (date: on(i), value: i.isOdd ? 100.0 : 105.0),
          ],
        ),
      ],
      nights: [
        for (var i = 0; i < 15; i++) (date: on(i), value: i.isOdd ? 6.0 : 8.0),
      ],
      now: on(14),
    )!;

    expect(link.confidence, Confidence.early);
  });

  group('progress that came in steps is not a sleep link', () {
    // 24 sessions over three months; sleep goes from 6 h to 8 h once.
    final shapes = <String, (double Function(int), int)>{
      'one step halfway': ((i) => i < 12 ? 100 : 115, 12),
      'a bigger step halfway': ((i) => i < 12 ? 100 : 120, 12),
      'flat, then rising': ((i) => i < 16 ? 100 : 100 + (i - 15) * 2.5, 16),
      'fast, then a plateau': ((i) => i < 8 ? 100 + i * 2.5 : 120, 16),
    };
    for (final MapEntry(key: name, value: (kg, change)) in shapes.entries) {
      test(name, () {
        final link = _find(
          _data(
            sessions: 24,
            step: 4,
            kg: kg,
            hours: (i) => i < change ? 6 : 8,
          ),
        );

        expect(link, isNull);
      });
    }
  });

  group('chance', () {
    /// How many of 200 made-up histories give a card, when long nights add
    /// [effect] kg to a lift that varies by [spread] kg.
    int cards({required double effect, required double spread}) {
      var shown = 0;
      for (var seed = 0; seed < 200; seed++) {
        final random = Random(seed);
        final long = [for (var i = 0; i < 24; i++) random.nextBool()];
        final noise = [
          for (var i = 0; i < 24; i++)
            spread *
                sqrt(-2 * log(1 - random.nextDouble())) *
                cos(2 * pi * random.nextDouble()),
        ];
        final link = _find(
          _data(
            sessions: 24,
            kg: (i) => 100 + noise[i] + (long[i] ? effect : 0),
            hours: (i) => long[i] ? 8 : 6,
          ),
        );
        if (link != null) shown++;
      }
      return shown;
    }

    test('noise alone rarely gives a card', () {
      expect(cards(effect: 0, spread: 4), lessThanOrEqualTo(12));
      expect(cards(effect: 0, spread: 6), lessThanOrEqualTo(12));
    });

    test('a real difference still shows through the noise', () {
      expect(cards(effect: 6, spread: 2), greaterThanOrEqualTo(180));
    });
  });

  test('only the most trained lift is tried', () {
    final d = _alternating();
    final flat = BriefLift(
      exerciseId: 1,
      name: 'Bench',
      points: [for (var i = 0; i < 16; i++) (date: _day(i), value: 80)],
    );

    expect(
      findSleepLiftLink(
        lifts: [flat, ...d.lifts],
        nights: d.nights,
        now: d.now,
      ),
      isNull,
    );
  });

  test('sessions older than 120 days are left out', () {
    final d = _alternating();

    expect(
      findSleepLiftLink(
        lifts: d.lifts,
        nights: d.nights,
        now: _day(15).add(const Duration(days: 200)),
      ),
      isNull,
    );
  });

  test('the note says it in the user\'s unit', () {
    final link = _find(_alternating())!;
    final note = liftNote(link, const BriefWeightUnit());

    expect(note.area, InsightArea.training);
    expect(note.title, 'Sleep → Squat');
    expect(
      note.sentence,
      'After 7h or more of sleep, your Squat estimated max was '
      '${link.deltaKg.toStringAsFixed(1)} kg higher than after shorter '
      'nights.',
    );
    expect(note.rows.map((r) => r.label), ['After 7h or more', 'After less']);
    expect(note.rows.first.value, endsWith(' kg vs your trend'));
    expect(note.rows.first.value, startsWith('+'));
    expect(note.evidence, '6 weeks, 8 long and 8 short nights');
    expect(note.bars, isEmpty);

    final pounds = liftNote(
      link,
      const BriefWeightUnit(label: 'lb', perKg: 2.2046),
    );
    expect(
      pounds.sentence,
      contains('${(link.deltaKg * 2.2046).toStringAsFixed(1)} lb higher'),
    );
    expect(pounds.rows.first.value, endsWith(' lb vs your trend'));
  });
}
