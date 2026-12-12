import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// Debt below this is not worth a line (heuristic, the same as the insights).
const _minDebtHours = 0.5;

/// What today means for tonight's sleep: when to be in bed, what the user's
/// own nights say about today's evening, and what to do about it.
class SleepTonightOutlookCard extends StatelessWidget {
  const SleepTonightOutlookCard({
    super.key,
    required this.outlook,
    required this.use24h,
    this.onTry,
  });

  final TonightOutlook outlook;
  final bool use24h;

  /// "Try it for 10 nights" under a warning the user can act on. Hidden while
  /// null.
  final void Function(PersonalPattern pattern)? onTry;

  /// Whether there is anything to put on the card: a bedtime, a debt worth a
  /// line, or something expected or suggested.
  static bool hasContent(TonightOutlook outlook) =>
      outlook.suggestedBedtime != null ||
      outlook.debtHours >= _minDebtHours ||
      !outlook.isEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
      height: 1.35,
    );
    final bedtime = outlook.suggestedBedtime;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle("TONIGHT'S OUTLOOK"),
          const SizedBox(height: 10),
          if (bedtime != null)
            Text(
              'Aim for bed by ${clockText(bedtime, use24h: use24h)}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          if (outlook.debtHours >= _minDebtHours)
            Text(
              'You are ${outlook.debtHours.toStringAsFixed(1)} h behind on '
              'sleep.',
              style: muted,
            ),
          for (final p in outlook.expected) ...[
            const SizedBox(height: 10),
            _Line(
              icon: Icons.insights_rounded,
              color: hx.warning,
              text: expectedPatternLine(p),
            ),
            if (onTry != null && p.exposure.canAvoid)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => onTry!(p),
                  child: const Text('Try it for 10 nights'),
                ),
              ),
          ],
          for (final note in outlook.research) ...[
            const SizedBox(height: 10),
            Text(
              note.text,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
            ),
            Text('Source: ${note.source}', style: muted),
          ],
          for (final s in outlook.suggestions) ...[
            const SizedBox(height: 10),
            _Line(
              icon: Icons.lightbulb_outline_rounded,
              color: hx.domainRecovery,
              text: s.tonight,
            ),
            Padding(
              padding: const EdgeInsets.only(left: 22, top: 2),
              child: Text('Next time: ${s.nextTime}', style: muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 14, color: color),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
        ),
      ),
    ],
  );
}
