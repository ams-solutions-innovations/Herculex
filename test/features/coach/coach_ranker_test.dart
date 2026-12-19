import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/coach/domain/coach_day.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/domain/coach_ranker.dart';

final _now = DateTime(2026, 12, 15, 9);

CoachItem _item(
  String id, {
  CoachDomain domain = CoachDomain.sleep,
  CoachKind kind = CoachKind.tip,
  int priority = 60,
  CoachCertainty certainty = CoachCertainty.measured,
  int cooldownDays = 3,
  String? key,
}) => CoachItem(
  id: id,
  domain: domain,
  kind: kind,
  priority: priority,
  certainty: certainty,
  headline: id,
  body: '',
  cooldownKey: key ?? id,
  cooldownDays: cooldownDays,
);

List<String> _ids(List<CoachItem> items) => [for (final i in items) i.id];

void main() {
  group('CoachRanker', () {
    test('orders by priority times certainty', () {
      final ranked = CoachRanker.rank([
        _item(
          'early',
          domain: CoachDomain.sleep,
          priority: 80,
          certainty: CoachCertainty.early,
        ),
        _item('sure', domain: CoachDomain.food, priority: 50),
        _item(
          'pattern',
          domain: CoachDomain.training,
          priority: 70,
          certainty: CoachCertainty.pattern,
        ),
      ], now: _now);

      // 56 (pattern) > 50 (sure) > 40 (early)
      expect(_ids(ranked), ['pattern', 'sure', 'early']);
    });

    test('keeps one item per domain', () {
      final ranked = CoachRanker.rank([
        _item('a', priority: 90),
        _item('b', priority: 80),
        _item('c', domain: CoachDomain.food, priority: 10),
      ], now: _now);

      expect(_ids(ranked), ['a', 'c']);
    });

    test('shows at most three a day', () {
      final ranked = CoachRanker.rank([
        for (final d in CoachDomain.values)
          _item(d.name, domain: d, priority: 50 + d.index),
      ], now: _now);

      expect(ranked, hasLength(CoachRanker.dailyLimit));
      expect(CoachRanker.dailyLimit, 3);
    });

    test('breaks ties on id so the list does not reshuffle', () {
      final ranked = CoachRanker.rank([
        _item('b', domain: CoachDomain.food),
        _item('a', domain: CoachDomain.sleep),
      ], now: _now);

      expect(_ids(ranked), ['a', 'b']);
    });

    test('is quiet inside the cooldown of an earlier day', () {
      final yesterday = _now.subtract(const Duration(days: 1));
      final ranked = CoachRanker.rank(
        [_item('a', cooldownDays: 3)],
        now: _now,
        lastShown: {'a': yesterday},
      );

      expect(ranked, isEmpty);
    });

    test('speaks again once the cooldown has passed', () {
      final ranked = CoachRanker.rank(
        [_item('a', cooldownDays: 3)],
        now: _now,
        lastShown: {'a': DateTime(2026, 12, 12, 20)},
      );

      expect(_ids(ranked), ['a']);
    });

    test('keeps an item shown earlier today, so the day has one voice', () {
      final ranked = CoachRanker.rank(
        [_item('a', cooldownDays: 7)],
        now: _now,
        lastShown: {'a': DateTime(2026, 12, 15, 7)},
      );

      expect(_ids(ranked), ['a']);
    });

    test('a cooldown of one day or less never hides', () {
      final ranked = CoachRanker.rank(
        [_item('a', cooldownDays: 1)],
        now: _now,
        lastShown: {'a': DateTime(2026, 12, 14)},
      );

      expect(_ids(ranked), ['a']);
    });

    test('items sharing a cooldown key share the quiet', () {
      final ranked = CoachRanker.rank(
        [
          _item('x', key: 'rule'),
          _item('y', key: 'rule', domain: CoachDomain.food),
        ],
        now: _now,
        lastShown: {'rule': DateTime(2026, 12, 14)},
      );

      expect(ranked, isEmpty);
    });

    test('counts calendar days, not 24-hour steps, across a DST change', () {
      // Europe changes clocks on 2026-10-25: the 26th is one calendar day on.
      final ranked = CoachRanker.rank(
        [_item('a', cooldownDays: 2)],
        now: DateTime(2026, 10, 26, 0, 30),
        lastShown: {'a': DateTime(2026, 10, 25, 23, 45)},
      );

      expect(ranked, isEmpty);
    });

    test('drops items under the floor', () {
      final ranked = CoachRanker.rank(
        [_item('weak', priority: 20)],
        now: _now,
        floor: CoachRanker.subjectFloor,
      );

      expect(ranked, isEmpty);
    });

    test('lists one item once when two sources send the same id', () {
      final ranked = CoachRanker.rank([
        _item('a', priority: 40),
        _item('a', priority: 70),
      ], now: _now);

      expect(ranked.single.priority, 70);
    });
  });

  group('CoachDay', () {
    test('the top item is the subject and the rest are the calls', () {
      final day = CoachDay.rank([
        _item('subject', kind: CoachKind.subject, priority: 95),
        _item('sleep-call', priority: 70),
        _item('food-call', domain: CoachDomain.food, priority: 65),
        _item('train-call', domain: CoachDomain.training, priority: 60),
      ], now: _now);

      expect(day.subject?.id, 'subject');
      expect(_ids(day.calls), ['sleep-call', 'food-call', 'train-call']);
    });

    test('a subject is never also a call', () {
      final day = CoachDay.rank([
        _item('big', priority: 90, domain: CoachDomain.food),
        _item('small', priority: 50, domain: CoachDomain.food),
      ], now: _now);

      expect(day.subject?.id, 'big');
      expect(_ids(day.calls), ['small']);
    });

    test('wins and labs items are never calls', () {
      final day = CoachDay.rank([
        _item('win', kind: CoachKind.win, priority: 90),
        _item('labs', domain: CoachDomain.labs, priority: 50),
        _item('body', domain: CoachDomain.body, priority: 50),
      ], now: _now);

      expect(day.subject?.id, 'win');
      expect(day.calls, isEmpty);
    });

    test('an item too weak to lead the day is not the subject', () {
      final day = CoachDay.rank([_item('weak', priority: 25)], now: _now);

      expect(day.subject, isNull);
      expect(_ids(day.calls), ['weak']);
    });

    test('an empty list says nothing', () {
      final day = CoachDay.rank(const [], now: _now);

      expect(day.subject, isNull);
      expect(day.calls, isEmpty);
      expect(day.shown, isEmpty);
    });

    test('the subject rests on later days inside its cooldown', () {
      final items = [
        _item('debt', priority: 92, cooldownDays: 2),
        _item('protein', domain: CoachDomain.food, priority: 75),
      ];
      final lastShown = {'debt': DateTime(2026, 12, 14, 9)};

      final day = CoachDay.rank(items, now: _now, lastShown: lastShown);

      expect(day.subject?.id, 'protein');
    });
  });
}
