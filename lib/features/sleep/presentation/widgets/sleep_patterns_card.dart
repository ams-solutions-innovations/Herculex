import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// The patterns Herculex found in the user's own nights: each as the sentence
/// the insights wrote, how many of the nights it holds for, and whether it is
/// still emerging or already consistent.
class SleepPatternsCard extends StatelessWidget {
  const SleepPatternsCard({
    super.key,
    required this.patterns,
    required this.insights,
    this.onTry,
  });

  final List<PersonalPattern> patterns;
  final List<SleepInsight> insights;

  /// "Try it for 10 nights" on a pattern that goes with worse sleep, for
  /// something a person can skip. Hidden while null.
  final void Function(PersonalPattern pattern)? onTry;

  String _sentence(PersonalPattern p) {
    final id = patternInsightId(p);
    for (final insight in insights) {
      if (insight.id == id) return insight.body;
    }
    return 'After ${p.exposure.phrase}, your ${p.outcome.label} was '
        '${p.delta.abs().round()} ${p.outcome.unit} ${patternDirection(p)}.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('YOUR PATTERNS'),
          const SizedBox(height: 12),
          if (patterns.isEmpty)
            Text(
              'None yet. They show up once there are enough nights after a '
              'kind of day and enough without it to compare.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: hx.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          for (var i = 0; i < patterns.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            _PatternTile(
              pattern: patterns[i],
              sentence: _sentence(patterns[i]),
              onTry:
                  onTry != null &&
                      patterns[i].isWorse &&
                      patterns[i].exposure.canAvoid
                  ? () => onTry!(patterns[i])
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _PatternTile extends StatelessWidget {
  const _PatternTile({
    required this.pattern,
    required this.sentence,
    required this.onTry,
  });

  final PersonalPattern pattern;
  final String sentence;
  final VoidCallback? onTry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final consistent = pattern.strength == PatternStrength.consistent;
    final badge = consistent ? hx.success : hx.warning;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: badge.withValues(alpha: 0.15),
                borderRadius: HxRadius.pillAll,
              ),
              child: Text(
                consistent ? 'Consistent' : 'Emerging',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: badge,
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${pattern.nOnEffectSide} of ${pattern.nWith} nights',
              style: muted,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(sentence, style: theme.textTheme.bodySmall?.copyWith(height: 1.4)),
        if (pattern.outcome.isEstimate)
          Text('Estimate: stage numbers come from your device.', style: muted),
        if (onTry != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onTry,
              child: const Text('Try it for 10 nights'),
            ),
          ),
      ],
    );
  }
}
