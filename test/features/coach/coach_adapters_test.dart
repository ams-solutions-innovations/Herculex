import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/coach/domain/coach_from_brief.dart';
import 'package:herculex/features/coach/domain/coach_from_hercul.dart';
import 'package:herculex/features/coach/domain/coach_from_labs.dart';
import 'package:herculex/features/coach/domain/coach_from_sleep.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';
import 'package:herculex/features/labs/domain/labs_models.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';

const _open = CoachOpenRoute('Open', '/somewhere');

SleepInsight _sleep(
  InsightKind kind, {
  int priority = 60,
  InsightCertainty certainty = InsightCertainty.pattern,
  String? suggestion,
}) => SleepInsight(
  id: kind.name,
  kind: kind,
  certainty: certainty,
  priority: priority,
  title: 'Title ${kind.name}',
  body: 'Body ${kind.name}',
  suggestion: suggestion,
);

LabsFinding _finding(String support, {String id = 'f1'}) => LabsFinding(
  id: id,
  category: LabsCategory.sleep,
  title: 'Sleep changed',
  detail: 'About 20 minutes more',
  support: support,
  points: const [],
  coverage: 1,
);

LabsSnapshot _snapshot({
  List<LabsFinding> findings = const [],
  List<Map<String, dynamic>> experiments = const [],
}) => LabsSnapshot(
  period: LabsPeriod(DateTime(2026, 12), DateTime(2026, 12, 16)),
  generatedAt: DateTime(2026, 12, 15),
  findings: findings,
  experiments: experiments,
);

void main() {
  group('coachItemsFromBrief', () {
    final workout = DailyCall(
      domain: CallDomain.workout,
      title: 'Upper day today',
      line: 'Legs need one more night.',
      action: const OpenTrain('Open workout'),
    );
    final food = DailyCall(
      domain: CallDomain.food,
      title: 'Protein',
      line: '40 g to go',
      action: const OpenFood('Open Food'),
      done: true,
    );

    test('maps the subject, calls and wins', () {
      final items = coachItemsFromBrief(
        DailyBrief(
          subject: const BriefSubject(
            kind: SubjectKind.recovery,
            summary: 'Legs 60% recovered',
            headline: 'Upper body today.',
          ),
          calls: [workout, food],
          wins: const [
            Win(
              kind: WinKind.earlyNights,
              title: '5 early nights',
              line: 'Nice',
            ),
          ],
          story: const [StoryCard(title: 'One')],
        ),
      );

      final byId = {for (final i in items) i.id: i};
      expect(byId.keys, {
        'brief:subject:recovery',
        'brief:call:workout',
        'brief:call:food',
        'brief:win:earlyNights',
      });
      expect(byId['brief:subject:recovery']!.hasStory, isTrue);
      expect(byId['brief:subject:recovery']!.domain, CoachDomain.training);
      expect(byId['brief:call:workout']!.action, isA<CoachBriefAction>());
      expect(byId['brief:call:workout']!.action!.label, 'Open workout');
      expect(byId['brief:win:earlyNights']!.domain, CoachDomain.sleep);
    });

    test('a call that is done ranks far below one still open', () {
      final items = coachItemsFromBrief(DailyBrief(calls: [workout, food]));
      final byId = {for (final i in items) i.id: i};

      expect(byId['brief:call:food']!.done, isTrue);
      expect(
        byId['brief:call:food']!.priority,
        lessThan(byId['brief:call:workout']!.priority),
      );
    });

    test('a win that is the subject is not listed twice', () {
      final items = coachItemsFromBrief(
        DailyBrief(
          subject: const BriefSubject(
            kind: SubjectKind.win,
            summary: 'New best bench',
            headline: '100 kg',
          ),
          wins: const [
            Win(kind: WinKind.newBest, title: 'New best bench', line: '100 kg'),
          ],
        ),
      );

      expect(items.map((i) => i.id), ['brief:subject:win']);
      expect(items.single.domain, CoachDomain.training);
      expect(items.single.kind, CoachKind.win);
    });

    test('a brand-new account has nothing to say', () {
      expect(coachItemsFromBrief(const DailyBrief()), isEmpty);
    });
  });

  group('coachItemsFromSleep', () {
    test('leaves out what the brief already says and the learning note', () {
      final items = coachItemsFromSleep([
        _sleep(InsightKind.debt),
        _sleep(InsightKind.lastNight),
        _sleep(InsightKind.calibrating),
        _sleep(InsightKind.rhythm),
      ], open: _open);

      expect(items.map((i) => i.id), ['sleep:rhythm']);
    });

    test('maps certainty and turns a big finding into a warning', () {
      final items = coachItemsFromSleep([
        _sleep(
          InsightKind.strain,
          priority: 90,
          certainty: InsightCertainty.measured,
        ),
        _sleep(
          InsightKind.hrvTrend,
          priority: 40,
          certainty: InsightCertainty.possibility,
          suggestion: 'Try an easier day',
        ),
      ], open: _open);

      expect(items[0].kind, CoachKind.warning);
      expect(items[0].certainty, CoachCertainty.measured);
      expect(items[1].kind, CoachKind.tip);
      expect(items[1].certainty, CoachCertainty.early);
      expect(items[1].body, 'Try an easier day');
      expect(items.every((i) => i.domain == CoachDomain.sleep), isTrue);
      expect(items.every((i) => i.action == _open), isTrue);
    });
  });

  group('coachItemsFromHercul', () {
    HerculMessage message(
      HerculDomain domain, {
      int priority = 60,
      HerculCta? cta,
      int cooldownDays = 7,
    }) => HerculMessage(
      ruleId: 'rule_${domain.name}',
      domain: domain,
      priority: priority,
      text: 'Say something',
      cta: cta,
      cooldownDays: cooldownDays,
    );

    test('maps domains, keeping nothing outside the coach', () {
      final items = coachItemsFromHercul([
        for (final d in HerculDomain.values) message(d),
      ]);
      final domains = {for (final i in items) i.id: i.domain};

      expect(domains['hercul:rule_nutrition'], CoachDomain.food);
      expect(domains['hercul:rule_bodyweight'], CoachDomain.body);
      expect(domains['hercul:rule_recovery'], CoachDomain.training);
      expect(domains['hercul:rule_volume'], CoachDomain.training);
      expect(domains['hercul:rule_consistency'], CoachDomain.training);
      expect(domains['hercul:rule_ergonomics'], CoachDomain.training);
    });

    test('says it plainly and keeps the message for "Why?"', () {
      final item = coachItemsFromHercul([
        const HerculMessage(
          ruleId: 'regeneration-compromised-warning',
          domain: HerculDomain.recovery,
          priority: 88,
          text: 'Regeneration score is 30%. Train smart at RPE 7.',
          cta: HerculCta(type: 'route', value: '/recovery'),
        ),
      ]).single;

      expect(item.headline, 'Take it easy today');
      expect(item.body, isNot(contains('RPE')));
      expect(item.detail, contains('30%'));
      expect(item.action!.label, 'See recovery');
    });

    test('a food button opens the Food tab, not Home on top of itself', () {
      final item = coachItemsFromHercul([
        message(
          HerculDomain.nutrition,
          cta: const HerculCta(type: 'route', value: '/app'),
        ),
      ]).single;

      expect((item.action as CoachBriefAction).brief, isA<OpenFood>());
      expect(item.action!.label, 'See food');
    });

    test('no button leads back to the page the card is on', () {
      for (final domain in [HerculDomain.volume, HerculDomain.recovery]) {
        final item = coachItemsFromHercul([
          message(
            domain,
            cta: const HerculCta(type: 'route', value: '/insights'),
          ),
        ]).single;
        expect((item.action as CoachOpenRoute).path, isNot('/insights'));
      }
    });

    test('keeps a route button and drops one it cannot honour', () {
      final items = coachItemsFromHercul([
        message(
          HerculDomain.recovery,
          cta: const HerculCta(type: 'route', value: '/workouts'),
        ),
        message(
          HerculDomain.volume,
          cta: const HerculCta(type: 'substitute', value: 'squat'),
        ),
      ]);

      expect((items[0].action as CoachOpenRoute).path, '/workouts');
      expect(items[1].action, isNull);
    });

    test(
      'keeps its own cooldown, under a key the Hercul report does not use',
      () {
        final item = coachItemsFromHercul([
          message(HerculDomain.recovery, cooldownDays: 14, priority: 85),
        ]).single;

        expect(item.cooldownKey, 'hercul:rule_recovery');
        expect(item.cooldownDays, 14);
        expect(item.kind, CoachKind.warning);
      },
    );
  });

  group('coachItemsFromLabs', () {
    test('keeps changes and early signs, not what is still collecting', () {
      final items = coachItemsFromLabs(
        _snapshot(
          findings: [
            _finding('Descriptive change', id: 'a'),
            _finding('Exploratory association', id: 'b'),
            _finding('Collecting data', id: 'c'),
            _finding('Inconclusive', id: 'd'),
          ],
        ),
        open: _open,
      );

      expect(items.map((i) => i.id), ['labs:a', 'labs:b']);
      expect(items[0].certainty, CoachCertainty.pattern);
      expect(items[1].certainty, CoachCertainty.early);
      expect(items.every((i) => i.domain == CoachDomain.labs), isTrue);
    });

    test('a finished experiment is a win when it worked, a tip when not', () {
      Map<String, dynamic> experiment(String id, Object? met) => {
        'id': id,
        'title': 'Caffeine cutoff',
        'evaluation': {'targetMet': met},
      };
      final items = coachItemsFromLabs(
        _snapshot(
          experiments: [
            experiment('e1', true),
            experiment('e2', false),
            experiment('e3', null),
          ],
        ),
        open: _open,
      );

      expect(items.map((i) => i.id), [
        'labs:experiment:e1',
        'labs:experiment:e2',
      ]);
      expect(items[0].kind, CoachKind.win);
      expect(items[1].kind, CoachKind.tip);
      expect(items[0].headline, 'Experiment done: Caffeine cutoff');
    });

    test('an empty snapshot says nothing', () {
      expect(coachItemsFromLabs(_snapshot(), open: _open), isEmpty);
    });
  });
}
