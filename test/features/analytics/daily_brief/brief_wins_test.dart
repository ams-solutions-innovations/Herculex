import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_wins.dart';

import 'brief_fixtures.dart';

List<WinKind> _kinds(DailyBriefInputs inputs) => [
  for (final w in detectWins(inputs)) w.kind,
];

/// Protein on the given days ago.
DailyBriefInputs _protein(Map<int, double> days) => DailyBriefInputs(
  now: now,
  food: BriefFood(
    proteinTargetG: 160,
    days: [for (final e in days.entries) (date: ago(e.key), proteinG: e.value)],
  ),
);

DailyBriefInputs _sleep({
  List<DayValue> scores = const [],
  List<DateTime> bedtimes = const [],
}) => DailyBriefInputs(
  now: now,
  sleep: BriefSleep(needHours: 8, scores: scores, bedtimes: bedtimes),
);

DailyBriefInputs _lift(Map<int, double> points) => DailyBriefInputs(
  now: now,
  lifts: [
    BriefLift(
      exerciseId: 1,
      name: 'Bench Press',
      points: [for (final e in points.entries) day(e.key, e.value)],
    ),
  ],
);

void main() {
  group('protein streak', () {
    test('needs three days at the target', () {
      expect(_kinds(_protein({1: 160, 2: 165})), isEmpty);
      expect(_kinds(_protein({1: 160, 2: 165, 3: 155})), [
        WinKind.proteinStreak,
      ]);
    });

    test('a today still being eaten does not break it', () {
      final wins = detectWins(_protein({0: 20, 1: 160, 2: 160, 3: 160}));

      expect(wins.single.title, '3 days on protein');
    });

    test('a missed day ends it', () {
      expect(_kinds(_protein({1: 160, 2: 90, 3: 160, 4: 160})), isEmpty);
    });
  });

  test('a logging streak needs seven days', () {
    Map<int, double> days(int n) => {for (var i = 1; i <= n; i++) i: 20.0};

    expect(_kinds(_protein(days(6))), isEmpty);
    expect(_kinds(_protein(days(7))), [WinKind.loggingStreak]);
  });

  group('early nights', () {
    List<DateTime> at(int hour, int count) => [
      for (var i = 1; i <= count; i++) DateTime(2026, 12, 14 - i, hour, 30),
    ];

    test('needs five of the last seven before midnight', () {
      expect(_kinds(_sleep(bedtimes: at(23, 4))), isEmpty);
      expect(_kinds(_sleep(bedtimes: at(23, 5))), [WinKind.earlyNights]);
    });

    test('a bedtime past midnight does not count', () {
      expect(_kinds(_sleep(bedtimes: at(0, 7))), isEmpty);
    });
  });

  group('new best', () {
    test('beats everything before the last two weeks', () {
      final wins = detectWins(_lift({40: 95, 30: 98, 3: 102}));

      expect(
        wins.single.line,
        'Bench Press: 102 kg estimated max, your highest yet.',
      );
    });

    test('needs two earlier sessions and a real gain', () {
      expect(_kinds(_lift({30: 95, 3: 102})), isEmpty);
      expect(_kinds(_lift({40: 102, 30: 98, 3: 102})), isEmpty);
    });
  });

  group('best sleep week', () {
    List<DayValue> weeks(List<double> scores) => [
      for (var w = 0; w < scores.length; w++)
        for (var d = 0; d < 6; d++) day(w * 7 + d, scores[w]),
    ];

    test('beats three earlier scored weeks', () {
      expect(_kinds(_sleep(scores: weeks([84, 70, 72, 80]))), [
        WinKind.bestSleepWeek,
      ]);
    });

    test('is nothing with too little to compare or a better week before', () {
      expect(_kinds(_sleep(scores: weeks([84, 70, 72]))), isEmpty);
      expect(_kinds(_sleep(scores: weeks([84, 70, 90, 72]))), isEmpty);
    });
  });

  test('shows at most four', () {
    final wins = detectWins(
      DailyBriefInputs(
        now: now,
        food: BriefFood(
          proteinTargetG: 160,
          days: [for (var i = 1; i < 10; i++) (date: ago(i), proteinG: 170)],
        ),
        sleep: BriefSleep(
          needHours: 8,
          bedtimes: [
            for (var i = 1; i < 8; i++) DateTime(2026, 12, 14 - i, 22),
          ],
          scores: [for (var i = 0; i < 28; i++) day(i, i < 7 ? 90 : 70)],
        ),
        lifts: [
          BriefLift(
            exerciseId: 1,
            name: 'Bench Press',
            points: [day(40, 90), day(30, 92), day(2, 99)],
          ),
        ],
      ),
    );

    expect(wins, hasLength(4));
    expect(wins.first.kind, WinKind.newBest);
  });
}
