import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:intl/intl.dart';

/// One night of a metric for the bars; [value] is null when not measured.
typedef SleepMetricNight = ({DateTime day, double? value});

/// One vital over the last seven nights, with the user's usual range shaded
/// behind the bars.
class SleepMetricBarsCard extends StatelessWidget {
  const SleepMetricBarsCard({
    super.key,
    required this.title,
    required this.unit,
    required this.nights,
    this.usual,
    this.higherIsBetter = true,
    this.isLastNight = true,
    this.footer,
  });

  /// Small caps heading, such as `HRV`.
  final String title;
  final String unit;

  /// Oldest first; the last is the night the page shows.
  final List<SleepMetricNight> nights;

  /// The user's usual range in the metric's unit, when learned.
  final ({double low, double high})? usual;

  /// Which side of the usual range is good news: up for HRV, down for a
  /// heart rate.
  final bool higherIsBetter;
  final bool isLastNight;
  final Widget? footer;

  /// How the night's value sits against the usual range.
  static String? status(double? value, ({double low, double high})? usual) {
    if (value == null || usual == null) return null;
    if (value > usual.high) return 'Higher than usual';
    if (value < usual.low) return 'Lower than usual';
    return 'In your usual range';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final value = nights.isEmpty ? null : nights.last.value;
    final state = status(value, usual);
    final worse = switch (usual) {
      final u? when value != null =>
        higherIsBetter ? value < u.low : value > u.high,
      _ => false,
    };
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
    );

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(title),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value == null ? '--' : '${value.round()} $unit',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              if (state != null)
                Expanded(
                  child: Text(
                    state,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: worse ? context.hxWarningText : hx.success,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 90,
            width: double.infinity,
            child: CustomPaint(
              painter: _BarsPainter(
                nights: nights,
                usual: usual,
                bar: hx.domainRecovery.withValues(alpha: 0.55),
                last: hx.domainRecovery,
                range: hx.success.withValues(alpha: 0.14),
                gap: hx.outlineVariant,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final n in nights)
                Expanded(
                  child: Text(
                    DateFormat('E').format(n.day).substring(0, 2),
                    textAlign: TextAlign.center,
                    style: muted?.copyWith(fontSize: 10),
                  ),
                ),
            ],
          ),
          if (usual case final u?) ...[
            const SizedBox(height: 8),
            Text(
              '${isLastNight ? 'Last night' : 'This night'} · shaded is your '
              'usual, ${u.low.round()}–${u.high.round()} $unit',
              style: muted,
            ),
          ],
          ?footer,
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.nights,
    required this.usual,
    required this.bar,
    required this.last,
    required this.range,
    required this.gap,
  });

  final List<SleepMetricNight> nights;
  final ({double low, double high})? usual;
  final Color bar;
  final Color last;
  final Color range;
  final Color gap;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [for (final n in nights) ?n.value, ?usual?.high];
    if (nights.isEmpty || values.isEmpty) return;
    final top = values.reduce((a, b) => a > b ? a : b) * 1.05;
    // Not from zero: a few beats of difference would not show.
    final bottom =
        [...values, ?usual?.low].reduce((a, b) => a < b ? a : b) * 0.6;
    if (top <= bottom) return;
    double y(double v) =>
        size.height -
        size.height * ((v - bottom) / (top - bottom)).clamp(0.0, 1.0);

    if (usual case final u?) {
      canvas.drawRect(
        Rect.fromLTRB(0, y(u.high), size.width, y(u.low)),
        Paint()..color = range,
      );
    }
    final slot = size.width / nights.length;
    for (var i = 0; i < nights.length; i++) {
      final left = slot * i + slot * 0.22;
      final width = slot * 0.56;
      final value = nights[i].value;
      if (value == null) {
        // A night without a reading is a dash on the floor, not a zero bar.
        canvas.drawRect(
          Rect.fromLTWH(left, size.height - 2, width, 2),
          Paint()..color = gap,
        );
        continue;
      }
      canvas.drawRRect(
        RRect.fromLTRBR(
          left,
          y(value),
          left + width,
          size.height,
          const Radius.circular(4),
        ),
        Paint()..color = i == nights.length - 1 ? last : bar,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.nights != nights ||
      old.usual != usual ||
      old.bar != bar ||
      old.range != range;
}
