import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_claim_guard.dart';
import 'package:herculex/features/sleep/domain/wake_alarm_copy.dart';
import 'package:herculex/features/sleep/domain/wake_time_recommender.dart';

DateTime _at(int day, int hour, [int minute = 0]) =>
    DateTime(2026, 12, day, hour, minute);

WakeFeedback _fb(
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

/// The words the sleep screens may not use.
final _jargon = RegExp(
  r'\b(?:bands?|deviations?|baselines?|findings?|possibilit(?:y|ies))\b',
  caseSensitive: false,
);

void main() {
  group('wakeFeedbackLine', () {
    WakeLine line(WakeFeedback f, {bool use24h = true, WakeAnchorKind? kind}) =>
        wakeFeedbackLine(f, use24h: use24h, needHours: 7, kind: kind);

    test('a cycle end is said to be easy and is not a warning', () {
      final l = line(_fb(_at(21, 6, 30)));
      expect(l.text, 'That ends a full cycle. Waking then is usually easier.');
      expect(l.warn, isFalse);
    });

    test('mid-cycle names both neighbours', () {
      final l = line(_fb(_at(21, 7)));
      expect(l.text, 'That cuts your last cycle. 06:30 or 08:00 fits better.');
      expect(l.warn, isTrue);
    });

    test('names one neighbour when only one is allowed', () {
      final l = line(
        _fb(_at(21, 7), wakeBy: _at(21, 6, 30)),
        kind: WakeAnchorKind.firstEvent,
      );
      expect(
        l.text,
        startsWith('That cuts your last cycle. 06:30 fits better.'),
      );
    });

    test("late for the day's first session says so", () {
      final l = line(
        _fb(_at(21, 7), wakeBy: _at(21, 6, 30)),
        kind: WakeAnchorKind.firstEvent,
      );
      expect(
        l.text,
        endsWith("later than you need to be up for tomorrow's session."),
      );
    });

    test('late for a calendar event says that', () {
      final l = line(
        _fb(_at(21, 7), wakeBy: _at(21, 6, 30)),
        kind: WakeAnchorKind.calendarEvent,
      );
      expect(
        l.text,
        endsWith(
          "later than you need to be up for tomorrow's first calendar event.",
        ),
      );
    });

    test('late for the usual wake says that instead', () {
      final l = line(
        _fb(_at(21, 7), wakeBy: _at(21, 6, 30)),
        kind: WakeAnchorKind.usualWake,
      );
      expect(l.text, endsWith('It is later than you usually wake.'));
    });

    test('short of the goal says how much and what reaches it', () {
      final l = line(_fb(_at(21, 5), need: 8));
      expect(
        l.text,
        'That is 6h of sleep, under your 7h goal. 06:30 gets you there.',
      );
      expect(l.warn, isTrue);
    });

    test('follows the 12-hour clock', () {
      final l = line(_fb(_at(21, 7)), use24h: false);
      expect(l.text, contains('6:30 AM or 8:00 AM'));
    });
  });

  group('wakeRecommendationWhy', () {
    WakeRecommendation rec(WakeAnchorKind kind) => recommendWake(
      wakeBy: _at(21, 6, 30),
      kind: kind,
      needHours: 7,
      debtHours: 0,
      latencyMin: 20,
    );

    test('tied to a session', () {
      expect(
        wakeRecommendationWhy(rec(WakeAnchorKind.firstEvent)),
        '7h 30m of sleep in 5 cycles. You usually fall asleep in about 20 min. '
        "The alarm is an hour before tomorrow's session.",
      );
    });

    test('tied to a calendar event, without a time or a title', () {
      expect(
        wakeRecommendationWhy(rec(WakeAnchorKind.calendarEvent)),
        '7h 30m of sleep in 5 cycles. You usually fall asleep in about 20 min. '
        'The alarm is an hour before your first calendar event tomorrow.',
      );
    });

    test('tied to the usual wake', () {
      expect(
        wakeRecommendationWhy(rec(WakeAnchorKind.usualWake)),
        endsWith('The alarm is when you usually wake.'),
      );
    });
  });

  test('none of it uses engine words or a claim the guard bans', () {
    final texts = [
      for (final f in [
        _fb(_at(21, 6, 30)),
        _fb(_at(21, 7), wakeBy: _at(21, 6, 30)),
        _fb(_at(21, 5), need: 8),
        _fb(_at(20, 22)),
      ])
        for (final kind in [null, ...WakeAnchorKind.values])
          wakeFeedbackLine(f, use24h: true, needHours: 7, kind: kind).text,
      for (final kind in WakeAnchorKind.values)
        wakeRecommendationWhy(
          recommendWake(
            wakeBy: _at(21, 6, 30),
            kind: kind,
            needHours: 7,
            debtHours: 0,
            latencyMin: 15,
          ),
        ),
    ];
    for (final t in texts) {
      expect(_jargon.hasMatch(t), isFalse, reason: t);
    }
    expect(SleepClaimGuard.firstViolation(texts), isNull);
  });
}
