import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';

DateTime _at(int day, int hour, [int minute = 0]) =>
    DateTime(2026, 12, day, hour, minute);

String _hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';

void main() {
  group('chooseWakeBy', () {
    test('is an hour before the first event', () {
      final by = chooseWakeBy(firstEvent: _at(21, 7, 30));
      expect(by?.time, _at(21, 6, 30));
      expect(by?.kind, WakeAnchorKind.firstEvent);
    });

    test('is the usual wake when that comes first', () {
      final by = chooseWakeBy(
        firstEvent: _at(21, 7, 30),
        usualWake: _at(21, 6),
      );
      expect(by?.time, _at(21, 6));
      expect(by?.kind, WakeAnchorKind.usualWake);
    });

    test('is the first event when that comes first', () {
      final by = chooseWakeBy(
        firstEvent: _at(21, 7, 30),
        usualWake: _at(21, 8),
      );
      expect(by?.time, _at(21, 6, 30));
      expect(by?.kind, WakeAnchorKind.firstEvent);
    });

    test('is the usual wake alone, or nothing', () {
      expect(chooseWakeBy(usualWake: _at(21, 6, 45))?.time, _at(21, 6, 45));
      expect(chooseWakeBy(), isNull);
    });
  });

  group('recommendWake', () {
    WakeRecommendation rec({
      double need = 7,
      double debt = 0,
      int latency = 15,
      DateTime? wakeBy,
    }) => recommendWake(
      wakeBy: wakeBy ?? _at(21, 6, 30),
      kind: WakeAnchorKind.firstEvent,
      needHours: need,
      debtHours: debt,
      latencyMin: latency,
    );

    test('puts a 7 h need into five cycles and the alarm on the wake time', () {
      final r = rec();
      expect(r.cycleCount, 5);
      expect(r.sleepMinutes, 450);
      expect(_hm(r.bedtime), '22:45');
      expect(_hm(r.fallAsleepAt), '23:00');
      expect(_hm(r.alarm), '06:30');
    });

    test('a short need takes fewer cycles', () {
      final r = rec(need: 6);
      expect(r.cycleCount, 4);
      expect(_hm(r.bedtime), '00:15');
      expect(_hm(r.alarm), '06:30');
    });

    test('8 h still fits in five cycles: 30 minutes short is allowed', () {
      expect(rec(need: 8).cycleCount, 5);
    });

    test('debt is repaid by at most one hour', () {
      final r = rec(need: 8, debt: 2);
      expect(r.cycleCount, 6);
      expect(_hm(r.bedtime), '21:15');
      // More debt does not make the night longer.
      expect(rec(need: 8, debt: 5).cycleCount, 6);
    });

    test('a negative debt repays nothing', () {
      expect(rec(debt: -1).cycleCount, rec().cycleCount);
    });

    test('a slower fall-asleep time moves bedtime, not the alarm', () {
      final r = rec(latency: 25);
      expect(_hm(r.bedtime), '22:35');
      expect(_hm(r.fallAsleepAt), '23:00');
      expect(_hm(r.alarm), '06:30');
      expect(r.latencyMinutes, 25);
    });

    test('bedtime rounds down to 5 minutes and the alarm stays on a cycle', () {
      final r = rec(wakeBy: _at(21, 6, 32));
      expect(_hm(r.bedtime), '22:45');
      expect(_hm(r.alarm), '06:30');
      expect(r.alarm.isAfter(_at(21, 6, 32)), isFalse);
    });

    test('lists the cycles back to back from falling asleep to the alarm', () {
      final r = rec();
      expect(r.cycles, hasLength(5));
      expect(r.cycles.first.start, r.fallAsleepAt);
      expect(r.cycles.last.end, r.alarm);
      for (var i = 1; i < r.cycles.length; i++) {
        expect(r.cycles[i].start, r.cycles[i - 1].end);
        expect(r.cycles[i].end.difference(r.cycles[i].start).inMinutes, 90);
      }
    });

    test('never plans fewer than three cycles', () {
      expect(rec(need: 2).cycleCount, 3);
    });

    test('never plans more than seven cycles', () {
      expect(rec(need: 14, debt: 4).cycleCount, 7);
    });
  });

  group('wakeFeedback', () {
    // In bed 22:45, asleep 23:00.
    WakeFeedback fb(
      DateTime alarm, {
      double need = 7,
      DateTime? wakeBy,
      DateTime? bedtime,
    }) => wakeFeedback(
      alarm: alarm,
      bedtime: bedtime ?? _at(20, 22, 45),
      latencyMin: 15,
      needHours: need,
      wakeBy: wakeBy,
    );

    test('a cycle end fits', () {
      final f = fb(_at(21, 6, 30));
      expect(f.fit, WakeFit.fits);
      expect(f.sleepMinutes, 450);
      expect(f.earlier, isNull);
      expect(f.later, isNull);
      expect(f.belowNeed, isFalse);
    });

    test('within ten minutes of a cycle end still fits', () {
      expect(fb(_at(21, 6, 40)).fit, WakeFit.fits);
      expect(fb(_at(21, 6, 20)).fit, WakeFit.fits);
    });

    test('mid-cycle cuts the last cycle and names the neighbours', () {
      final f = fb(_at(21, 7));
      expect(f.fit, WakeFit.cutsCycle);
      expect(_hm(f.earlier!), '06:30');
      expect(_hm(f.later!), '08:00');
    });

    test('neighbours are rounded to 5 minutes', () {
      final f = fb(_at(21, 7), bedtime: _at(20, 22, 52));
      expect(_hm(f.earlier!), '06:35');
      expect(_hm(f.later!), '08:05');
    });

    test('a later neighbour past the first event is not offered', () {
      final f = fb(_at(21, 7), wakeBy: _at(21, 6, 30));
      expect(f.lateForFirstEvent, isTrue);
      expect(f.later, isNull);
      expect(_hm(f.earlier!), '06:30');
    });

    test('an alarm by the wake-by time is not late', () {
      expect(
        fb(_at(21, 6, 30), wakeBy: _at(21, 6, 30)).lateForFirstEvent,
        isFalse,
      );
    });

    test('an earlier neighbour that is too short is not offered', () {
      // 6h 40m of sleep, need 7 h: the cycle end before it is 6 h.
      final f = fb(_at(21, 5, 40), need: 8);
      expect(f.belowNeed, isTrue);
      expect(f.earlier, isNull);
    });

    test(
      'below the need, the later neighbour is the first end that meets it',
      () {
        final f = fb(_at(21, 5), need: 8);
        expect(f.sleepMinutes, 360);
        expect(f.belowNeed, isTrue);
        expect(f.fit, WakeFit.fits);
        expect(_hm(f.later!), '06:30');
      },
    );

    test('an alarm before falling asleep is below the need and mid-cycle', () {
      final f = fb(_at(20, 22));
      expect(f.belowNeed, isTrue);
      expect(f.fit, WakeFit.cutsCycle);
      expect(f.earlier, isNull);
      expect(_hm(f.later!), '06:30');
    });
  });

  group('snapWakeMinutes', () {
    ({int minutes, int? cycleEnd}) snap(int raw) =>
        snapWakeMinutes(raw, minMinutes: 270, maxMinutes: 630);

    test('lands on a cycle end within ten minutes of it', () {
      expect(snap(445), (minutes: 450, cycleEnd: 5));
      expect(snap(458), (minutes: 450, cycleEnd: 5));
      expect(snap(440), (minutes: 450, cycleEnd: 5));
    });

    test('rounds to five minutes anywhere else', () {
      expect(snap(473), (minutes: 475, cycleEnd: null));
      expect(snap(481), (minutes: 480, cycleEnd: null));
    });

    test('stays inside the range', () {
      expect(snap(100), (minutes: 270, cycleEnd: 3));
      expect(snap(900), (minutes: 630, cycleEnd: 7));
    });

    test('a range that cuts a cycle end off does not snap to it', () {
      final r = snapWakeMinutes(275, minMinutes: 275, maxMinutes: 630);
      expect(r, (minutes: 275, cycleEnd: null));
    });
  });
}
