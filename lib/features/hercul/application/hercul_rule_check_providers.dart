import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/hercul/application/hercul_providers.dart';
import 'package:herculex/features/hercul/data/hercul_rule_marks_repository.dart';
import 'package:herculex/features/hercul/domain/hercul_engine.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';
import 'package:herculex/features/hercul/domain/hercul_rule_check.dart';

final herculRuleMarksRepositoryProvider = Provider(
  (ref) => HerculRuleMarksRepository(ref.watch(sharedPreferencesProvider)),
);

final herculRuleMarksProvider =
    NotifierProvider<HerculRuleMarksController, Map<String, RuleMark>>(
      HerculRuleMarksController.new,
    );

class HerculRuleMarksController extends Notifier<Map<String, RuleMark>> {
  @override
  Map<String, RuleMark> build() =>
      ref.watch(herculRuleMarksRepositoryProvider).load();

  /// Marks a rule; null takes the mark off.
  void mark(String ruleId, RuleMark? mark) {
    state = {
      for (final entry in state.entries)
        if (entry.key != ruleId) entry.key: entry.value,
      ruleId: ?mark,
    };
    unawaited(ref.read(herculRuleMarksRepositoryProvider).save(state));
  }
}

/// Every rule evaluated against this phone's data, grouped by domain.
final herculRuleChecksProvider = FutureProvider.autoDispose<List<RuleCheck>>((
  ref,
) async {
  final rules = await ref.watch(herculRulesProvider.future);
  final log = await ref.watch(herculMessageLogProvider.future);
  final context = await ref.watch(herculContextProvider.future);
  final tone = HerculTone.fromId(
    ref.watch(profileProvider).valueOrNull?.herculTone,
  );
  final ordered = [...rules]
    ..sort((a, b) {
      if (a.domain != b.domain) return a.domain.index - b.domain.index;
      if (a.priority != b.priority) return b.priority - a.priority;
      return a.id.compareTo(b.id);
    });
  return [
    for (final rule in ordered)
      HerculEngine.check(
        rule: rule,
        context: context,
        tone: tone,
        lastFiredAt: log[rule.id],
      ),
  ];
});
