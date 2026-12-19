import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/domain/intelligence/tonight_outlook.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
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
    this.onWindDown,
  });

  final TonightOutlook outlook;
  final bool use24h;

  /// "Try it for 10 nights" under a warning the user can act on. Hidden while
  /// null.
  final void Function(PersonalPattern pattern)? onTry;

  /// "Wind down", which opens the breathing screen. Hidden while null.
  final VoidCallback? onWindDown;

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
          const SleepSectionTitle('TONIGHT'),
          const SizedBox(height: 10),
          if (bedtime != null && outlook.usualWake != null) ...[
            Center(
              child: SleepBedtimeArc(
                bedtime: bedtime,
                wake: outlook.usualWake!,
                use24h: use24h,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (bedtime != null)
            Text(
              'Aim for bed by ${clockText(bedtime, use24h: use24h)}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          // How far behind is said once, by the debt card under Week.
          if (outlook.debtHours >= _minDebtHours)
            Text('An earlier night helps you catch up.', style: muted),
          if (onWindDown != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onWindDown,
              icon: const Icon(Icons.self_improvement_rounded, size: 18),
              label: const Text('Wind down'),
            ),
          ],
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

/// Bed to wake on a 12-hour dial, with the time in bed in the middle.
class SleepBedtimeArc extends StatelessWidget {
  const SleepBedtimeArc({
    super.key,
    required this.bedtime,
    required this.wake,
    required this.use24h,
  });

  final DateTime bedtime;
  final DateTime wake;
  final bool use24h;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    // Clock times: the wake is the next time the clock shows it after bed.
    final minutes =
        (wake.hour * 60 + wake.minute - bedtime.hour * 60 - bedtime.minute) %
        (24 * 60);

    Widget time(String label, DateTime t) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: hx.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        Text(
          clockText(t, use24h: use24h),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        time('Bed', bedtime),
        const SizedBox(width: 18),
        SizedBox.square(
          dimension: 120,
          child: CustomPaint(
            painter: _DialPainter(
              from: bedtime.hour * 60 + bedtime.minute,
              minutes: minutes,
              track: hx.outlineVariant.withValues(alpha: 0.35),
              arc: hx.domainRecovery,
            ),
            child: Center(
              child: Text(
                '${formatSleepMinutes(minutes)}\nin bed',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 18),
        time('Wake', wake),
      ],
    );
  }
}

class _DialPainter extends CustomPainter {
  const _DialPainter({
    required this.from,
    required this.minutes,
    required this.track,
    required this.arc,
  });

  final int from;
  final int minutes;
  final Color track;
  final Color arc;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    const full = 12 * 60;
    final box = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      box.deflate(stroke / 2),
      0,
      2 * math.pi,
      false,
      paint..color = track,
    );
    canvas.drawArc(
      box.deflate(stroke / 2),
      // Twelve o'clock is at the top of the dial.
      2 * math.pi * (from % full) / full - math.pi / 2,
      2 * math.pi * (minutes.clamp(0, full)) / full,
      false,
      paint..color = arc,
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.from != from || old.minutes != minutes || old.arc != arc;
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
