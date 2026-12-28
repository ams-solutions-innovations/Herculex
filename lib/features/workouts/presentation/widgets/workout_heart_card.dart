import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/workout_heart_provider.dart';
import 'package:herculex/features/workouts/domain/workout_heart_summary.dart';

/// Average, highest and the line between, as the watch recorded them. Takes no
/// space at all for a workout without heart rate.
class WorkoutHeartCard extends ConsumerWidget {
  const WorkoutHeartCard({
    super.key,
    required this.sessionId,
    this.padding = EdgeInsets.zero,
  });

  final int sessionId;

  /// Around the card, and gone with it.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final heart = ref.watch(workoutHeartProvider(sessionId)).valueOrNull;
    if (heart == null) return const SizedBox.shrink();
    final hx = context.hx;
    return Padding(
      padding: padding,
      child: HxCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'HEART RATE',
              style: TextStyle(
                color: hx.secondary,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.6,
              ),
            ),
            const SizedBox(height: HxSpace.x3),
            Row(
              children: [
                Expanded(
                  child: _Figure(value: heart.average, label: 'average'),
                ),
                Expanded(
                  child: _Figure(value: heart.highest, label: 'highest'),
                ),
              ],
            ),
            if (heart.samples.length > 1) ...[
              const SizedBox(height: HxSpace.x4),
              SizedBox(
                key: const Key('workout-heart-graph'),
                height: 96,
                child: CustomPaint(
                  painter: _HeartPainter(
                    heart: heart,
                    line: hx.danger,
                    average: hx.secondary,
                    peak: hx.onSurface,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.favorite_rounded, size: 18, color: hx.danger),
              const SizedBox(width: HxSpace.x2),
              Flexible(
                child: Text(
                  '$value',
                  maxLines: 1,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: hx.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
          ),
        ],
      ),
    );
  }
}

/// The same graph the watch draws: placed by time, the highest reading at the
/// top, a dashed line at the average and a dot on the peak.
class _HeartPainter extends CustomPainter {
  const _HeartPainter({
    required this.heart,
    required this.line,
    required this.average,
    required this.peak,
  });

  final WorkoutHeartSummary heart;
  final Color line;
  final Color average;
  final Color peak;

  static const _dot = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = heart.samples;
    final high = samples.map((s) => s.bpm).reduce(math.max);
    final low = samples.map((s) => s.bpm).reduce(math.min);
    final span = samples.last.second - samples.first.second;
    double down(num bpm) =>
        _dot + (high - bpm) / (high - low + 8) * (size.height - 2 * _dot);
    double across(int second) =>
        _dot +
        (span > 0 ? (second - samples.first.second) / span : 0.5) *
            (size.width - 2 * _dot);
    final points = [
      for (final s in samples) Offset(across(s.second), down(s.bpm)),
    ];

    final path = Path()..addPolygon(points, false);
    canvas.drawPath(
      Path.from(path)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(points.first.dx, size.height)
        ..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.35), line.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );

    final dash = Paint()
      ..color = average
      ..strokeWidth = 1;
    final level = down(heart.average);
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, level), Offset(x + 3, level), dash);
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final top = points.reduce((a, b) => a.dy <= b.dy ? a : b);
    canvas.drawCircle(top, _dot, Paint()..color = peak);
  }

  @override
  bool shouldRepaint(_HeartPainter old) =>
      old.heart != heart || old.line != line || old.average != average;
}
