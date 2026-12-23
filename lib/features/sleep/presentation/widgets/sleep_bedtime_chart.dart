import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_tint.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/domain/sleep_night_detail.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:intl/intl.dart' show DateFormat;

/// One column: the night that ended on [day].
typedef SleepBedtimeNight = ({
  DateTime day,
  DateTime? bedtime,
  DateTime? wake,
  List<SleepSegment> segments,
});

/// Minutes after noon of the day before the night ended, so bed and wake of
/// one night sit on one scale across midnight.
int sleepChartMinute(DateTime t) =>
    (t.hour * 60 + t.minute - 12 * 60) % (24 * 60);

/// When each night of the week ran, bed at the top and wake at the bottom.
class SleepBedtimeChart extends StatelessWidget {
  const SleepBedtimeChart({
    super.key,
    required this.nights,
    required this.use24h,
    this.usualBedtimeMinute,
  });

  /// Oldest first.
  final List<SleepBedtimeNight> nights;
  final bool use24h;

  /// Minutes since midnight, drawn as a dashed line when known.
  final int? usualBedtimeMinute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 10,
    );
    final timed = [
      for (final n in nights)
        if (n.bedtime != null && n.wake != null) n,
    ];

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('WHEN YOU SLEPT'),
          const SizedBox(height: 12),
          if (timed.isEmpty)
            Text(
              'No bedtimes were recorded this week.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: hx.onSurfaceVariant,
              ),
            )
          else ...[
            HxPlate(
              child: Column(
                children: [
                  SizedBox(
                    height: 170,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _BedtimePainter(
                        nights: nights,
                        usualBedtimeMinute: usualBedtimeMinute,
                        use24h: use24h,
                        weekend: hx.warning.withValues(alpha: 0.10),
                        plain: hx.domainRecovery,
                        line: hx.onSurfaceVariant,
                        labelStyle: muted ?? const TextStyle(fontSize: 10),
                        stages: HxSleepStages.of(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: _BedtimePainter.axis),
                    child: Row(
                      children: [
                        for (final n in nights)
                          Expanded(
                            child: Text(
                              DateFormat('E').format(n.day).substring(0, 2),
                              textAlign: TextAlign.center,
                              style: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              usualBedtimeMinute == null
                  ? 'Weekend nights are shaded.'
                  : 'Weekend nights are shaded. The dashed line is your usual '
                        'bedtime.',
              style: muted,
            ),
          ],
        ],
      ),
    );
  }
}

class _BedtimePainter extends CustomPainter {
  const _BedtimePainter({
    required this.nights,
    required this.usualBedtimeMinute,
    required this.use24h,
    required this.weekend,
    required this.plain,
    required this.line,
    required this.labelStyle,
    required this.stages,
  });

  static const axis = 46.0;

  final List<SleepBedtimeNight> nights;
  final int? usualBedtimeMinute;
  final bool use24h;
  final Color weekend;
  final Color plain;
  final Color line;
  final TextStyle labelStyle;
  final HxSleepStages stages;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (final n in nights) ...[
        if (n.bedtime case final b?) sleepChartMinute(b),
        if (n.wake case final w?) sleepChartMinute(w),
      ],
    ];
    if (points.isEmpty) return;
    var low = points.reduce((a, b) => a < b ? a : b);
    var high = points.reduce((a, b) => a > b ? a : b);
    // Whole hours around the week, so the two labels read cleanly.
    low = (low ~/ 60) * 60;
    high = ((high + 59) ~/ 60) * 60;
    if (high <= low) high = low + 60;
    double y(int minute) => size.height * (minute - low) / (high - low);

    final slot = (size.width - axis) / nights.length;
    for (var i = 0; i < nights.length; i++) {
      final n = nights[i];
      final left = axis + slot * i;
      // The night ending Saturday or Sunday is a weekend night.
      if (n.day.weekday >= DateTime.saturday) {
        canvas.drawRect(
          Rect.fromLTWH(left, 0, slot, size.height),
          Paint()..color = weekend,
        );
      }
      final bed = n.bedtime;
      final wake = n.wake;
      if (bed == null || wake == null) continue;
      final barLeft = left + slot * 0.25;
      final barRight = left + slot * 0.75;
      final top = y(sleepChartMinute(bed));
      final bottom = y(sleepChartMinute(wake));
      if (bottom <= top) continue;
      final shape = RRect.fromLTRBR(
        barLeft,
        top,
        barRight,
        bottom,
        const Radius.circular(5),
      );
      if (n.segments.isEmpty) {
        canvas.drawRRect(shape, Paint()..color = plain);
        continue;
      }
      canvas.save();
      canvas.clipRRect(shape);
      canvas.drawRect(shape.outerRect, Paint()..color = plain);
      final length = wake.difference(bed).inSeconds;
      for (final s in n.segments) {
        double at(DateTime t) =>
            top +
            (bottom - top) *
                (t.difference(bed).inSeconds / length).clamp(0.0, 1.0);
        canvas.drawRect(
          Rect.fromLTRB(barLeft, at(s.from), barRight, at(s.to)),
          Paint()..color = sleepStageColor(s.stage, stages),
        );
      }
      canvas.restore();
    }

    if (usualBedtimeMinute case final usual?) {
      final minute = (usual - 12 * 60) % (24 * 60);
      if (minute >= low && minute <= high) {
        final at = y(minute);
        final paint = Paint()
          ..color = line
          ..strokeWidth = 1;
        for (var x = axis; x < size.width; x += 9) {
          canvas.drawLine(Offset(x, at), Offset(x + 5, at), paint);
        }
      }
    }

    for (final minute in [low, high]) {
      final clock = DateTime(2000, 1, 1, 12).add(Duration(minutes: minute));
      final painter = TextPainter(
        text: TextSpan(
          text: clockText(clock, use24h: use24h),
          style: labelStyle,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(0, minute == low ? 0 : size.height - painter.height),
      );
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_BedtimePainter old) =>
      old.nights != nights ||
      old.usualBedtimeMinute != usualBedtimeMinute ||
      old.plain != plain ||
      old.stages != stages;
}
