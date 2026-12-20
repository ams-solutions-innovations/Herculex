import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/application/alcohol_day_provider.dart';
import 'package:herculex/features/nutrition/domain/alcohol_day_summary.dart';

/// The plain account of a day's drinks: what they cost, what they do to the
/// scale and to sleep. Shows nothing on a day without alcohol.
class AlcoholCoachCard extends ConsumerWidget {
  const AlcoholCoachCard({super.key, required this.date, this.compact = false});

  /// The day whose log is read.
  final DateTime date;

  /// Leaves out the heading when the surrounding sheet already names the day.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary =
        ref.watch(alcoholDayProvider(date)).valueOrNull ??
        AlcoholDaySummary.none;
    if (!summary.hasAlcohol) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final hx = context.hx;
    return Semantics(
      container: true,
      label: 'Alcohol: ${summary.noteText}. ${summary.coachLine}',
      child: Container(
        key: const ValueKey('alcohol-coach-card'),
        width: double.infinity,
        padding: const EdgeInsets.all(HxSpace.x3),
        decoration: BoxDecoration(
          color: hx.warning.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: hx.warning.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_bar_outlined, size: 18, color: hx.warning),
                const SizedBox(width: HxSpace.x2),
                Expanded(
                  child: Text(
                    compact
                        ? summary.noteText
                        : 'Alcohol · ${summary.noteText}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HxSpace.x2),
            Text(
              summary.coachLine,
              style: theme.textTheme.bodySmall?.copyWith(
                color: hx.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
