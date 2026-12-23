import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';
import 'package:herculex/design_system/components/hx_tint.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/insights/confidence.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// The nights after one kind of day against all the other nights: two bars
/// each, tagged by how sure the pattern is.
class SleepPatternsCard extends StatelessWidget {
  const SleepPatternsCard({super.key, required this.patterns, this.onTry});

  final List<PersonalPattern> patterns;

  /// "Try it for 10 nights" on a pattern that goes with worse sleep, for
  /// something a person can skip. Hidden while null.
  final void Function(PersonalPattern pattern)? onTry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('YOUR NIGHTS COMPARED'),
          const SizedBox(height: 4),
          Text(
            'Found by comparing your own nights with each other.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: hx.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 14),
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
            if (i > 0) const Divider(height: 28),
            _Comparison(
              pattern: patterns[i],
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

class _Comparison extends StatelessWidget {
  const _Comparison({required this.pattern, required this.onTry});

  final PersonalPattern pattern;
  final VoidCallback? onTry;

  /// Bedtime is stored as minutes from the usual bedtime.
  String _value(double v) {
    final rounded = v.round();
    return switch (pattern.outcome) {
      PatternOutcome.bedtime =>
        rounded == 0
            ? 'usual time'
            : '${rounded.abs()} min ${rounded > 0 ? 'later' : 'earlier'}',
      PatternOutcome.totalSleep ||
      PatternOutcome.deep ||
      PatternOutcome.rem => formatSleepMinutes(rounded),
      _ => '$rounded ${pattern.outcome.unit}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    // A simplified design says how sure it is in its own two words.
    final floored = context.hxLook.insightNotes;
    final clear = floored
        ? patternConfidence(pattern) == Confidence.solid
        : pattern.strength == PatternStrength.consistent;
    final badge = clear ? hx.success : hx.warning;
    final badgeInk = context.hxInk(
      badge,
      tint: 0.15,
      on: HxTint.fillOf(context),
    );
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
    );
    final top = [
      pattern.medianWith.abs(),
      pattern.medianWithout.abs(),
    ].reduce((a, b) => a > b ? a : b);

    Widget bar(
      String label,
      double value,
      Color color, {
      Duration delay = Duration.zero,
    }) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: muted)),
              Text(
                _value(value),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          // Grows from the left, so the two lengths are seen being compared.
          HxGrow(
            delay: delay,
            child: FractionallySizedBox(
              widthFactor: top == 0
                  ? 0.02
                  : (value.abs() / top).clamp(0.02, 1.0),
              alignment: Alignment.centerLeft,
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: HxRadius.pillAll,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: badge.withValues(alpha: 0.15),
            borderRadius: HxRadius.pillAll,
          ),
          child: Text(
            floored
                ? (clear ? 'Solid' : 'Early pattern')
                : (clear ? 'Clear pattern' : 'Early sign'),
            style: theme.textTheme.labelSmall?.copyWith(
              color: badgeInk,
              fontWeight: FontWeight.bold,
              fontSize: 10,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${pattern.exposure.label} and your ${pattern.outcome.label}',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        bar(
          'After ${pattern.exposure.phrase}',
          pattern.medianWith,
          pattern.isWorse ? hx.warning : hx.success,
        ),
        bar(
          'Other nights',
          pattern.medianWithout,
          hx.domainRecovery,
          delay: HxMotion.stagger * 4,
        ),
        const SizedBox(height: 6),
        Text(
          '${pattern.nWith} nights after it, ${pattern.nWithout} others. '
          'Held on ${pattern.nOnEffectSide} of ${pattern.nWith} nights.',
          style: muted,
        ),
        if (pattern.outcome.isEstimate)
          Text('Stage numbers come from your watch.', style: muted),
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
