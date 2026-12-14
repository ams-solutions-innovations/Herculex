import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_debt.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// How regular the user's sleep is, and what they owe themselves: the
/// regularity index, the usual bedtime and its spread, how weekends differ and
/// 14 nights of sleep debt.
class SleepRhythmCard extends StatelessWidget {
  const SleepRhythmCard({
    super.key,
    required this.rhythm,
    required this.debt,
    required this.use24h,
    this.onEditGoal,
  });

  final SleepRhythm rhythm;
  final SleepDebtResult debt;
  final bool use24h;

  /// Opens the sleep goal; the debt line is a button when this is set.
  final VoidCallback? onEditGoal;

  String? get _usualBedtime {
    final minute = rhythm.usualBedtimeMinute;
    if (minute == null) return null;
    return clockText(DateTime(2000, 1, 1, 0, minute), use24h: use24h);
  }

  String get _weekend {
    final later = rhythm.weekendLaterMin;
    if (later == null) return 'Weekends: needs more nights.';
    final minutes = (later.abs() / 5).round() * 5;
    if (later.abs() < 15) {
      return 'Weekends: you sleep at about the same time as on weekdays.';
    }
    return 'Weekends: you sleep about $minutes min '
        '${later > 0 ? 'later' : 'earlier'} than on weekdays.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
    );
    final spread = rhythm.bedtimeSdMin;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('RHYTHM & DEBT'),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Stat(
                label: 'REGULARITY',
                value: rhythm.sri == null ? '--' : '${rhythm.sri!.round()}',
                caption: rhythm.sri == null ? 'Needs a week' : 'of 100',
              ),
              _Stat(
                label: 'USUAL BEDTIME',
                value: _usualBedtime ?? '--',
                caption: spread == null
                    ? 'Needs a week'
                    : '± ${spread.round()} min',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(_weekend, style: theme.textTheme.bodySmall),
          const SizedBox(height: 18),
          InkWell(
            onTap: onEditGoal,
            borderRadius: HxRadius.smAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sleep debt ${debt.debtHours.toStringAsFixed(1)} h',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(_debtCaption(debt), style: muted),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    height: 36,
                    child: CustomPaint(
                      painter: _SparklinePainter(
                        values: [for (final p in debt.series) p.debtHours],
                        color: hx.domainRecovery,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _debtCaption(SleepDebtResult debt) {
    final change = debt.debtHours - debt.debtHoursWeekAgo;
    final trend = change.abs() < 0.25
        ? 'About the same as a week ago.'
        : change > 0
        ? '${change.toStringAsFixed(1)} h more than a week ago.'
        : '${(-change).toStringAsFixed(1)} h less than a week ago.';
    return debt.missingNights > 0
        ? '$trend ${debt.missingNights} nights were not recorded.'
        : trend;
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.caption,
  });

  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: hx.secondary,
            fontSize: 9,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          caption,
          style: theme.textTheme.bodySmall?.copyWith(
            color: hx.onSurfaceVariant,
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}

/// A line through [values], oldest first, scaled to its own height.
class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final max = values.reduce((a, b) => a > b ? a : b);
    final top = max < 1 ? 1.0 : max;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - size.height * (values[i] / top).clamp(0.0, 1.0);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.color != color ||
      old.values.length != values.length ||
      !_same(old.values);

  bool _same(List<double> other) {
    for (var i = 0; i < values.length; i++) {
      if (values[i] != other[i]) return false;
    }
    return true;
  }
}
