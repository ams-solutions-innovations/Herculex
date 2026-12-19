// The day's brief for a full day, a day with no food logged, no watch, and a
// brand-new account.

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_calls.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_inputs.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/programs/domain/session_focus.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';

import 'brief_fixtures.dart';

DailyCall? _call(DailyBrief brief, CallDomain domain) =>
    brief.calls.where((c) => c.domain == domain).firstOrNull;

/// Every word the brief would put on screen.
String _words(DailyBrief b) => [
  b.subject?.summary,
  b.subject?.headline,
  for (final c in b.calls) ...[c.title, c.line, c.action.label],
  for (final e in b.expectations?.lines ?? const <Expectation>[]) ...[
    e.when,
    e.text,
  ],
  b.expectations?.basis,
  for (final w in b.wins) ...[w.title, w.line],
  for (final t in b.trends) ...[t.source.label, t.word],
  for (final s in b.story) ...[
    s.title,
    ...s.text,
    for (final r in s.rows) ...[r.label, r.value],
    s.note,
  ],
].nonNulls.join('\n');

final _jargon = RegExp(
  r'\b(band|deviation|baseline|finding|possibility)',
  caseSensitive: false,
);

void main() {
  group('a full day', () {
    final brief = composeDailyBrief(fullDay());

    test('has one call each for sleep, food and training', () {
      expect(
        [for (final c in brief.calls) c.domain],
        [CallDomain.sleep, CallDomain.food, CallDomain.workout],
      );
    });

    test('sleep names a bedtime and offers a reminder before it', () {
      final call = _call(brief, CallDomain.sleep)!;
      expect(call.title, 'Bed by 22:45');
      expect(call.line, startsWith("You're 1h 48m behind."));
      final action = call.action as RemindBedtime;
      expect(action.label, 'Remind me at 22:15');
      expect(action.at, DateTime(2026, 12, 14, 22, 15));
    });

    test('food says what is left to eat', () {
      final call = _call(brief, CallDomain.food)!;
      expect(call.title, 'Get to 160 g protein');
      expect(
        call.line,
        '38 g so far, 122 g to go. Your legs use it to repair tonight.',
      );
      expect((call.action as OpenFood).proteinToGoG, 122);
    });

    test('unready legs on leg day offers the upper day instead', () {
      final call = _call(brief, CallDomain.workout)!;
      expect(call.title, 'Upper body, not legs');
      expect(
        call.line,
        'Legs are 47% recovered. Your leg day moves to tomorrow.',
      );
      expect(call.action, isA<SwapToUpper>());
    });

    test('leads with recovery and tells it in four cards', () {
      expect(brief.subject!.kind, SubjectKind.recovery);
      expect(brief.subject!.summary, 'Legs 47% recovered · upper body ready');
      expect(
        [for (final s in brief.story) s.title],
        [
          "What's going on",
          "Why it's slower",
          'What it means',
          'Do this today',
        ],
      );
      // The plan as it would stand after the swap.
      expect(
        [for (final r in brief.story[2].rows) '${r.label} ${r.value}'],
        ['Today Upper', 'Tue Legs', 'Wed Pull'],
      );
    });

    test('expects tomorrow, four weeks and the goal date', () {
      final lines = brief.expectations!.lines;
      expect(lines[0], (
        when: 'Tomorrow',
        text: 'Legs ~72% recovered, ready to train.',
      ));
      expect(lines[1].when, 'In 4 weeks');
      expect(
        lines[1].text,
        matches(
          RegExp(
            r'^−\d\.\d kg on the scale and about \+\d\.\d kg on Bench Press$',
          ),
        ),
      );
      expect(lines[2].when, startsWith('By '));
      expect(lines[2].text, 'Your 78 kg goal, at this pace.');
      expect(brief.expectations!.basis, contains('last 4 weeks'));
    });
  });

  group('no food logged', () {
    test('today asks for it without claiming nothing was eaten', () {
      final brief = composeDailyBrief(
        fullDay(
          foodData: BriefFood(
            proteinTargetG: 160,
            days: [(date: ago(1), proteinG: 150)],
          ),
        ),
      );
      final call = _call(brief, CallDomain.food)!;

      expect(call.title, 'Aim for 160 g protein');
      expect(call.line, 'Nothing logged yet today.');
      expect(_words(brief), isNot(contains('0 g so far')));
    });

    test('for a week drops food altogether', () {
      final brief = composeDailyBrief(
        fullDay(
          foodData: BriefFood(
            proteinTargetG: 160,
            days: [(date: ago(9), proteinG: 150)],
          ),
        ),
      );

      expect(_call(brief, CallDomain.food), isNull);
      expect(_words(brief), isNot(contains(RegExp(r'\b0 g\b'))));
    });
  });

  group('no watch', () {
    test('typed-in nights give an aim, not a bedtime or a reminder', () {
      final brief = composeDailyBrief(
        fullDay(sleepData: BriefSleep(needHours: 8, nights: [day(0, 7.8)])),
      );
      final call = _call(brief, CallDomain.sleep)!;

      expect(call.title, 'Aim for 8h tonight');
      expect(call.action, isA<OpenSleep>());
    });

    test('with no nights at all there is no sleep call', () {
      final brief = composeDailyBrief(
        DailyBriefInputs(
          now: now,
          food: food,
          recovery: recovery,
          training: training,
        ),
      );

      expect(_call(brief, CallDomain.sleep), isNull);
      expect(brief.calls, hasLength(2));
      expect(
        brief.trends.map((t) => t.source.kind),
        isNot(anyOf(contains(TrendKind.sleep), contains(TrendKind.restingHr))),
      );
    });
  });

  test('a brand-new account is told nothing it cannot know', () {
    final brief = composeDailyBrief(DailyBriefInputs(now: now));

    expect(brief.isNew, isTrue);
    expect(brief.subject, isNull);
    expect(brief.expectations, isNull);
    expect(brief.story, isEmpty);
  });

  test('a rough morning is said even when the hours were fine', () {
    final brief = composeDailyBrief(
      DailyBriefInputs(
        now: now,
        sleep: BriefSleep(
          needHours: 8,
          lastNightHours: 8.1,
          mood: SleepMood.poor,
          nights: [day(0, 8.1)],
        ),
      ),
    );

    expect(
      _call(brief, CallDomain.sleep)!.line,
      startsWith('You woke up feeling rough.'),
    );
  });

  test('a rest day is called one only when a plan exists', () {
    final resting = composeDailyBrief(
      DailyBriefInputs(now: now, training: const BriefTraining(hasPlan: true)),
    );

    expect(resting.calls.single.title, 'Rest day');
  });

  test('a finished session is done, with nothing to swap', () {
    final brief = composeDailyBrief(
      fullDay(
        trainingData: const BriefTraining(
          hasPlan: true,
          today: BriefSession(
            scheduleId: 1,
            title: 'Legs',
            focus: SessionFocus.lower,
            isDone: true,
            completedSessionId: 9,
          ),
        ),
      ),
    );
    final call = _call(brief, CallDomain.workout)!;

    expect(call.done, isTrue);
    expect((call.action as OpenSession).sessionId, 9);
  });

  group('go easier', () {
    // A planned session and no upper day to swap to: the call can only ask for
    // fewer sets.
    BriefTraining planned(SessionFocus focus) => BriefTraining(
      hasPlan: true,
      today: BriefSession(scheduleId: 4, title: 'Session', focus: focus),
    );

    DailyBrief legsTired() =>
        composeDailyBrief(fullDay(trainingData: planned(SessionFocus.lower)));

    DailyBrief upperTired() => composeDailyBrief(
      DailyBriefInputs(
        now: now,
        recovery: BriefRecovery(
          scores: muscles({'Chest': 40, 'Back': 50, 'Lats': 60}),
          tomorrow: muscles({}),
        ),
        training: planned(SessionFocus.upper),
      ),
    );

    test('tired legs offer the lighter session, with sets that are real', () {
      final call = _call(legsTired(), CallDomain.workout)!;

      expect(call.title, 'Go easier on legs');
      expect(
        call.line,
        'Legs are 47% recovered. Do fewer sets today, and keep your main '
        'lifts to two.',
      );
      final action = call.action as ApplyLighter;
      expect(action.label, 'Make it lighter');
      expect(action.scheduleId, 4);
      expect(action.volumeFactor, lighterSessionVolumeFactor);
      expect(
        action.reason,
        'Legs are 47% recovered, so today gets fewer sets.',
      );
      // What the button does when the session cannot be changed.
      expect(action.fallback.scheduleId, 4);
    });

    test('a tired upper body offers it too', () {
      final call = _call(upperTired(), CallDomain.workout)!;

      expect(call.title, 'Go easier today');
      expect(
        call.line,
        'Upper body is 50% recovered. Do fewer sets today, and keep your '
        'main lifts to two.',
      );
      final action = call.action as ApplyLighter;
      expect(action.scheduleId, 4);
      expect(
        action.reason,
        'Upper body is 50% recovered, so today gets fewer sets.',
      );
    });

    test('never promises a flat set cut per exercise', () {
      for (final brief in [legsTired(), upperTired()]) {
        expect(_words(brief), isNot(matches(RegExp(r'one\s+set\s+less'))));
        expect(_words(brief), isNot(matches(_jargon)));
      }
    });

    test('the lighter factor trims accessories and does not zero anything', () {
      expect(lighterSessionVolumeFactor, inExclusiveRange(0.5, 1));
    });

    test('a built-up training load only opens the workout', () {
      final brief = composeDailyBrief(
        DailyBriefInputs(
          now: now,
          recovery: BriefRecovery(
            scores: muscles({}),
            tomorrow: muscles({}),
            deloadSuggested: true,
          ),
          training: planned(SessionFocus.upper),
        ),
      );
      final call = _call(brief, CallDomain.workout)!;

      expect(call.title, 'Go lighter today');
      expect(call.action, isA<OpenPlanned>());
    });
  });

  test('uses the plain words on every surface', () {
    for (final inputs in [
      fullDay(),
      fullDay(at: DateTime(2026, 12, 14, 19)),
      DailyBriefInputs(now: now, sleep: sleep),
      DailyBriefInputs(now: now, food: food),
    ]) {
      final words = _words(composeDailyBrief(inputs));
      expect(words, isNot(matches(_jargon)), reason: words);
    }
  });

  test('speaks pounds when the user does', () {
    final brief = composeDailyBrief(
      DailyBriefInputs(
        now: now,
        unit: const BriefWeightUnit(label: 'lb', perKg: 2.2046),
        weight: weight,
        sleep: sleep,
        lifts: [bench],
      ),
    );

    expect(brief.expectations!.lines.first.text, contains(' lb'));
    expect(_words(brief), isNot(contains(' kg')));
  });
}
