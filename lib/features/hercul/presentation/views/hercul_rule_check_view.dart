import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_service.dart';
import 'package:herculex/features/hercul/application/hercul_rule_check_providers.dart';
import 'package:herculex/features/hercul/domain/hercul_rule_check.dart';

/// Every Hercul rule against this phone's real data, so each one can be marked
/// keep, fix or kill before its copy is rewritten. Temporary.
class HerculRuleCheckView extends ConsumerStatefulWidget {
  const HerculRuleCheckView({super.key});

  @override
  ConsumerState<HerculRuleCheckView> createState() =>
      _HerculRuleCheckViewState();
}

class _HerculRuleCheckViewState extends ConsumerState<HerculRuleCheckView> {
  List<String> _heartRate = const [];
  bool _readingHeartRate = false;

  Future<void> _readHeartRate() async {
    setState(() => _readingHeartRate = true);
    final lines = await ref
        .read(healthServiceProvider)
        .describeRestingHeartRate();
    if (!mounted) return;
    setState(() {
      _heartRate = lines;
      _readingHeartRate = false;
    });
  }

  Future<void> _copyAll(List<RuleCheck> checks) async {
    await Clipboard.setData(
      ClipboardData(
        text: ruleCheckReport(
          checks: checks,
          marks: ref.read(herculRuleMarksProvider),
          generatedAt: ref.read(clockProvider).now(),
          heartRateLines: _heartRate,
        ),
      ),
    );
    if (!mounted) return;
    AppNotice.show(context, 'Copied.');
  }

  @override
  Widget build(BuildContext context) {
    final checks = ref.watch(herculRuleChecksProvider);
    final marks = ref.watch(herculRuleMarksProvider);
    final rules = checks.valueOrNull ?? const <RuleCheck>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rule check'),
        actions: [
          IconButton(
            tooltip: 'Copy all',
            icon: const Icon(Icons.copy_all_rounded),
            onPressed: rules.isEmpty ? null : () => _copyAll(rules),
          ),
        ],
      ),
      body: checks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Could not check the rules.')),
        data: (list) => ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: list.length + 2,
          itemBuilder: (context, index) {
            if (index == 0) return _summary(context, list, marks);
            if (index > list.length) return _heartRateSection(context);
            final check = list[index - 1];
            return _RuleCard(
              check: check,
              mark: marks[check.rule.id],
              onMark: (mark) => ref
                  .read(herculRuleMarksProvider.notifier)
                  .mark(check.rule.id, mark),
            );
          },
        ),
      ),
    );
  }

  Widget _summary(
    BuildContext context,
    List<RuleCheck> list,
    Map<String, RuleMark> marks,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
    child: Text(
      '${list.length} rules · ${list.where((c) => c.matched).length} match '
      'now · ${list.where((c) => marks[c.rule.id] != null).length} marked. '
      'Mark each one, then Copy all.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );

  Widget _heartRateSection(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Heart rate check', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _readingHeartRate ? null : _readHeartRate,
          child: const Text('Read resting heart rate'),
        ),
        for (final line in _heartRate) Text(line),
      ],
    ),
  );
}

class _RuleCard extends StatelessWidget {
  final RuleCheck check;
  final RuleMark? mark;
  final ValueChanged<RuleMark?> onMark;

  const _RuleCard({
    required this.check,
    required this.mark,
    required this.onMark,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(check.rule.domain.name, style: muted)),
                Text(check.verdict, style: muted),
              ],
            ),
            const SizedBox(height: 2),
            Text(check.rule.id, style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            for (final clause in check.clauses)
              Text('${clause.description} → ${clause.actual}', style: muted),
            const SizedBox(height: 6),
            Text(check.text),
            const SizedBox(height: 8),
            SegmentedButton<RuleMark>(
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: RuleMark.keep, label: Text('Keep')),
                ButtonSegment(value: RuleMark.fix, label: Text('Fix')),
                ButtonSegment(value: RuleMark.kill, label: Text('Kill')),
              ],
              selected: {?mark},
              onSelectionChanged: (s) => onMark(s.firstOrNull),
            ),
          ],
        ),
      ),
    );
  }
}
