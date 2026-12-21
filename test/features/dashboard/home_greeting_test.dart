import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_doodle_id.dart';
import 'package:herculex/design_system/components/hx_doodle/hx_readiness_pose.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';

// 2026-12-19 is a Saturday.
DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 19, h, m);

// A figure is a number with its unit; a clock time counts as one figure.
final _figure = RegExp(
  r'\d{1,2}:\d{2}|\d[\d,.]*(?:h \d+|h| min| g| kcal| kg|%)?',
);
final _banned = RegExp(
  r'\b(missed|failed|poor|bad|behind|lazy|again|should have|only|still|must|never)\b',
  caseSensitive: false,
);

void main() {
  test('band edges', () {
    expect(homeBandAt(at(3, 59)), HomeBand.night);
    expect(homeBandAt(at(4)), HomeBand.morning);
    expect(homeBandAt(at(11, 59)), HomeBand.morning);
    expect(homeBandAt(at(12)), HomeBand.midday);
    expect(homeBandAt(at(16, 59)), HomeBand.midday);
    expect(homeBandAt(at(17)), HomeBand.evening);
    expect(homeBandAt(at(21, 29)), HomeBand.evening);
    expect(homeBandAt(at(21, 30)), HomeBand.night);
  });

  test('good morning with a planned workout', () {
    final g = composeHomeGreeting(
      HomeGreetingInput(
        now: at(7, 24),
        firstName: 'Aleks',
        sleepMinutes: 450,
        readiness: 86,
        plannedWorkout: 'Legs',
      ),
    );
    expect(g.band, HomeBand.morning);
    expect(g.kicker, 'Saturday · 07:24');
    expect(g.headline, 'Good morning, Aleks.');
    expect(g.sentence, 'Slept 7h 30, and Legs is on.');
    expect(g.chip, 'Readiness 86');
    expect(g.doodle, HxDoodleId.wakeUp);
    expect(g.pose, HxReadinessPose.good);
    expect(g.actionLabel, 'Start Legs');
    expect(g.target, HomeGreetingTarget.workouts);
  });

  test('okay and rough mornings use their own figure and target', () {
    final okay = composeHomeGreeting(
      HomeGreetingInput(
        now: at(7),
        sleepMinutes: 400,
        readiness: 64,
        plannedWorkout: 'Legs',
      ),
    );
    expect(okay.doodle, HxDoodleId.coffee);
    expect(okay.pose, HxReadinessPose.okay);
    expect(okay.headline, 'Morning. Take it easy.');
    expect(okay.actionLabel, 'See plan');
    expect(okay.target, HomeGreetingTarget.workouts);

    final rough = composeHomeGreeting(
      HomeGreetingInput(
        now: at(7),
        sleepMinutes: 300,
        readiness: 38,
        plannedWorkout: 'Legs',
      ),
    );
    expect(rough.doodle, HxDoodleId.roughNight);
    expect(rough.pose, HxReadinessPose.rough);
    expect(rough.headline, "Rough night. That's fine.");
    expect(rough.actionLabel, 'Swap to walk');
    expect(rough.target, HomeGreetingTarget.recovery);
  });

  test('rest day only when nothing is planned', () {
    final rest = composeHomeGreeting(
      HomeGreetingInput(now: at(8), readiness: 80, sleepMinutes: 450),
    );
    expect(rest.headline, 'Rest day, well earned.');
    expect(rest.doodle, HxDoodleId.coffee);
    expect(rest.sentence, 'Walk, eat, sleep.');
    expect(rest.chip, 'Recovery 80');
    expect(rest.actionLabel, 'See recovery');
    expect(rest.target, HomeGreetingTarget.recovery);

    final planned = composeHomeGreeting(
      HomeGreetingInput(now: at(8), readiness: 80, plannedWorkout: 'Legs'),
    );
    expect(planned.headline, isNot('Rest day, well earned.'));

    final done = composeHomeGreeting(
      HomeGreetingInput(now: at(8), workoutDone: true),
    );
    expect(done.headline, 'Rest day, well earned.');
  });

  test('midday asks for lunch and names the kcal and protein left', () {
    final g = composeHomeGreeting(
      HomeGreetingInput(
        now: at(12, 30),
        plannedWorkout: 'Legs',
        kcalLeft: 1160,
        proteinLeftG: 50,
      ),
    );
    expect(g.doodle, HxDoodleId.meals);
    expect(g.headline, 'Lunch time.');
    expect(g.sentence, '1,160 kcal left, and protein is the one to chase.');
    expect(g.chip, '50 g protein to go');
    expect(g.actionLabel, 'Log lunch');
    expect(g.target, HomeGreetingTarget.nutrition);

    final over = composeHomeGreeting(
      HomeGreetingInput(now: at(13), plannedWorkout: 'Legs', kcalLeft: -50),
    );
    expect(over.sentence, 'You have eaten what the day asked for.');
    final none = composeHomeGreeting(
      HomeGreetingInput(now: at(13), plannedWorkout: 'Legs'),
    );
    expect(none.sentence, 'Log what you eat and the day fills in.');
    expect(none.chip, isNull);
  });

  test('evening starts the workout or closes the day with a walk', () {
    final on = composeHomeGreeting(
      HomeGreetingInput(
        now: at(18),
        firstName: 'Aleks',
        plannedWorkout: 'Legs',
      ),
    );
    expect(on.doodle, HxDoodleId.squatDay);
    expect(on.headline, 'Evening, Aleks.');
    expect(on.sentence, 'Legs is on for tonight.');
    expect(on.actionLabel, 'Start Legs');
    expect(on.target, HomeGreetingTarget.workouts);

    final off = composeHomeGreeting(
      HomeGreetingInput(now: at(18), plannedWorkout: 'Legs', workoutDone: true),
    );
    expect(off.doodle, HxDoodleId.steps);
    expect(off.sentence, 'A short walk closes the day well.');
    expect(off.actionLabel, 'Log food');
    expect(off.target, HomeGreetingTarget.nutrition);
  });

  test('night winds down', () {
    final good = composeHomeGreeting(
      HomeGreetingInput(now: at(22), sleepMinutes: 450),
    );
    expect(good.doodle, HxDoodleId.breathe);
    expect(good.headline, 'Time to slow down.');
    expect(good.sentence, 'Bed by 23:30 keeps your run of good nights going.');
    expect(good.chip, isNull);
    expect(good.actionLabel, 'Wind down');
    expect(good.target, HomeGreetingTarget.sleep);

    final short = composeHomeGreeting(
      HomeGreetingInput(now: at(22), sleepMinutes: 300),
    );
    expect(short.sentence, 'An early night is the best thing you can add.');
  });

  test('no data gives a calm line and no figure', () {
    for (final h in [8, 13, 18, 23]) {
      final g = composeHomeGreeting(HomeGreetingInput(now: at(h)));
      expect(_figure.hasMatch(g.sentence), isFalse, reason: '$h ${g.sentence}');
      for (final bad in ['0', 'NaN', 'null', '--']) {
        expect(g.sentence, isNot(contains(bad)), reason: '$h');
        expect(g.headline, isNot(contains(bad)), reason: '$h');
        expect(g.chip ?? '', isNot(contains(bad)), reason: '$h');
      }
      expect(g.actionLabel, isNotEmpty);
    }
  });

  test('copy rule on a grid', () {
    for (var h = 0; h < 24; h++) {
      for (final r in <num?>[null, 20, 50, 74, 75, 100]) {
        for (final s in <int?>[null, 240, 450]) {
          for (final p in <String?>[null, 'Legs']) {
            for (final d in [false, true]) {
              for (final k in <num?>[null, -50, 1160]) {
                final g = composeHomeGreeting(
                  HomeGreetingInput(
                    now: at(h, 30),
                    firstName: 'Aleks',
                    readiness: r,
                    sleepMinutes: s,
                    plannedWorkout: p,
                    workoutDone: d,
                    kcalLeft: k,
                    proteinLeftG: k == null ? null : 40,
                  ),
                );
                final why = '$h r=$r s=$s p=$p d=$d k=$k: ${g.sentence}';
                final t = g.sentence;
                expect(t.endsWith('.'), isTrue, reason: why);
                expect('.'.allMatches(t).length, 1, reason: why);
                expect(t.length, lessThanOrEqualTo(90), reason: why);
                expect(
                  _figure.allMatches(t).length,
                  lessThanOrEqualTo(1),
                  reason: why,
                );
                expect(_banned.hasMatch(t), isFalse, reason: why);
                expect(t.contains('!'), isFalse, reason: why);
                expect(g.actionLabel, isNotEmpty, reason: why);
              }
            }
          }
        }
      }
    }
  });

  test('figures in range', () {
    final hi = composeHomeGreeting(
      HomeGreetingInput(now: at(7), readiness: 120, plannedWorkout: 'Legs'),
    );
    expect(hi.chip, 'Readiness 100');
    expect(hi.pose, HxReadinessPose.good);
    final lo = composeHomeGreeting(
      HomeGreetingInput(now: at(7), readiness: -5, plannedWorkout: 'Legs'),
    );
    expect(lo.chip, 'Readiness 0');
    expect(lo.pose, HxReadinessPose.rough);
  });
}
