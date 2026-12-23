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
