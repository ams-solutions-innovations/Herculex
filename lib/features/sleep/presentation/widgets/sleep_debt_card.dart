import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:intl/intl.dart';

/// Debt at or below this is not being behind (heuristic, as the insights).
const _minDebtHours = 0.5;

/// Buttons inside the card do not add a full tap target's height to it.
final _compact = TextButton.styleFrom(
  padding: EdgeInsets.zero,
  minimumSize: const Size(44, 32),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// The sleep the user is short of: the one place the page says it.
class SleepDebtCard extends StatelessWidget {
  const SleepDebtCard({
    super.key,
    required this.debt,
    required this.week,
    required this.goalHours,
    required this.onEditGoal,
    this.onWhy,
  });

  final SleepDebtResult debt;

  /// The last seven nights, oldest first; [hours] is null when not recorded.
  final List<({DateTime day, double? hours})> week;
  final double goalHours;
  final VoidCallback onEditGoal;

  /// Opens the research behind sleep debt.
  final VoidCallback? onWhy;

  String get _trend {
    final change = debt.debtHours - debt.debtHoursWeekAgo;
    final trend = change.abs() < 0.25
        ? 'About the same as a week ago.'
        : change > 0
        ? '${formatSleepDuration(change)} more than a week ago.'
        : '${formatSleepDuration(-change)} less than a week ago.';
    return debt.missingNights > 0
        ? '$trend ${debt.missingNights} nights were not recorded.'
        : trend;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
    );
    final behind = debt.debtHours > _minDebtHours;
    final slept = [for (final n in week) ?n.hours];
    final total = slept.fold(0.0, (a, b) => a + b);
    final needed = goalHours * slept.length;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(
            "SLEEP YOU'RE MISSING",
            trailing: TextButton(
              style: _compact,
              onPressed: onEditGoal,
              child: Text('Goal: ${formatSleepDuration(goalHours)}'),
            ),
          ),
          Text(
            behind ? formatSleepDuration(debt.debtHours) : "You're not behind",
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(_trend, style: muted),
          if (slept.isNotEmpty) ...[
            const SizedBox(height: 12),
            // The meter fills to how much of the week's need was slept.
            ClipRRect(
              borderRadius: HxRadius.pillAll,
              child: Stack(
                children: [
                  Container(
                    height: 8,
                    color:
                        context.hxTrack ??
                        hx.outlineVariant.withValues(alpha: 0.35),
                  ),
                  HxGrow(
                    child: FractionallySizedBox(
                      widthFactor: needed <= 0
                          ? 0
                          : (total / needed).clamp(0.0, 1.0),
                      alignment: Alignment.centerLeft,
                      child: Container(height: 8, color: hx.domainRecovery),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Last 7 days: slept ${formatSleepDuration(total)} of '
              '${formatSleepDuration(needed)} over ${slept.length} nights.',
              style: muted,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (i, n) in week.indexed)
                Column(
                  children: [
                    HxPopIn(
                      delay: HxMotion.stagger * i,
                      child: SleepGoalRing(
                        met: n.hours == null ? null : n.hours! >= goalHours,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('E').format(n.day).substring(0, 2),
                      style: muted,
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'A full ring met your goal; a dashed one fell short.',
            style: muted,
          ),
          if (behind) ...[
            const SizedBox(height: 10),
            Text(
              'Pay it back slowly: a few nights of 30–45 extra minutes beat '
              'one long lie-in.',
              style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
            ),
          ],
          if (onWhy != null)
            TextButton(
              style: _compact,
              onPressed: onWhy,
              child: const Text('Why?'),
            ),
        ],
      ),
    );
  }
}

/// A night against the goal: solid when met, dashed when short, faint with no
/// night.
class SleepGoalRing extends StatelessWidget {
  const SleepGoalRing({super.key, required this.met});

  final bool? met;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return CustomPaint(
      size: const Size.square(26),
      painter: _RingPainter(
        met: met,
        color: switch (met) {
          true => hx.success,
          false => hx.warning,
          null => hx.outlineVariant.withValues(alpha: 0.5),
        },
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.met, required this.color});

  final bool? met;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(2.5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = color;
    if (met != false) {
      canvas.drawArc(box, 0, 6.2831853, false, paint);
      return;
    }
    const dashes = 8;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(box, 6.2831853 * i / dashes, 0.45, false, paint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.met != met || old.color != color;
}
