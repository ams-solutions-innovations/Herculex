import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/hercul/domain/hercul_context.dart';
import 'package:herculex/features/hercul/domain/hercul_engine.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';
import 'package:herculex/features/hercul/domain/hercul_rule_check.dart';

/// The dump the founder marks up: every rule, what it saw on this phone, and
/// whether it would have spoken.
void main() {
  final now = DateTime(2026, 12, 10, 9);

  HerculRule rule(
    String id, {
    List<HerculCondition> when = const [],
    List<String> requires = const [],
    int cooldownDays = 3,
    HerculDomain domain = HerculDomain.nutrition,
  }) => HerculRule(
    id: id,
    domain: domain,
    priority: 50,
    cooldownDays: cooldownDays,
    requires: requires,
    when: when,
    copy: const {
      HerculTone.normal: 'Protein at {nutrition.proteinPct7d|pct}%.',
      HerculTone.honest: 'Protein is at {nutrition.proteinPct7d|pct}%.',
    },
  );

  const lowProtein = HerculCondition(
    signal: HerculSignals.proteinPct7d,
    op: ConditionOp.lt,
    value: 0.8,
  );

  test('a matching rule shows the value it matched on and its text', () {
    final check = HerculEngine.check(
      rule: rule('protein-low', when: const [lowProtein]),
      context: HerculContext(
        now: now,
        scalars: const {HerculSignals.proteinPct7d: 0.6},
      ),
    );

    expect(check.matched, isTrue);
    expect(check.coolingDown, isFalse);
    expect(check.text, 'Protein at 60%.');
    expect(check.clauses.single.description, 'nutrition.proteinPct7d < 0.8');
    expect(check.clauses.single.actual, '0.6');
    expect(check.clauses.single.met, isTrue);
  });

  test('a withheld signal says why instead of a value', () {
    final check = HerculEngine.check(
      rule: rule('protein-low', when: const [lowProtein]),
      context: HerculContext(
        now: now,
        withheld: const {
          HerculSignals.proteinPct7d: '2 of 4 logged days needed',
        },
      ),
    );

    expect(check.matched, isFalse);
    expect(check.clauses.single.met, isNull);
    expect(check.clauses.single.actual, 'withheld: 2 of 4 logged days needed');
  });

  test('a signal that never resolved is "no data", not a failed clause', () {
    final check = HerculEngine.check(
      rule: rule('protein-low', when: const [lowProtein]),
      context: HerculContext(now: now),
    );

    expect(check.clauses.single.actual, 'no data');
    expect(check.clauses.single.met, isNull);
  });

  test('a cooling-down rule still says whether it matched', () {
    final check = HerculEngine.check(
      rule: rule('protein-low', when: const [lowProtein]),
      context: HerculContext(
        now: now,
        scalars: const {HerculSignals.proteinPct7d: 0.6},
      ),
      lastFiredAt: now.subtract(const Duration(days: 1)),
    );

    expect(check.matched, isTrue);
    expect(check.coolingDown, isTrue);
  });

  test('a missing required signal stops the match and is listed', () {
    final check = HerculEngine.check(
      rule: rule('needs-goal', requires: const [HerculSignals.goal]),
      context: HerculContext(now: now),
    );

    expect(check.matched, isFalse);
    expect(check.clauses.single.description, 'needs profile.goal');
  });

  test('the dump lists every rule with its mark and the raw heart rate', () {
    final context = HerculContext(
      now: now,
      scalars: const {HerculSignals.proteinPct7d: 0.6},
    );
    final report = ruleCheckReport(
      checks: [
        HerculEngine.check(
          rule: rule('protein-low', when: const [lowProtein]),
          context: context,
        ),
        HerculEngine.check(rule: rule('other'), context: context),
      ],
      marks: const {'protein-low': RuleMark.kill},
      generatedAt: now,
      heartRateLines: const ['resting 07:00 52 bpm'],
    );

    expect(report, contains('2026-12-10'));
    expect(report, contains('protein-low [KILL] matched'));
    expect(report, contains('nutrition.proteinPct7d < 0.8 -> 0.6'));
    expect(report, contains('"Protein at 60%."'));
    expect(report, contains('other [unmarked]'));
    expect(report, contains('resting 07:00 52 bpm'));
  });
}
