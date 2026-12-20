import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A thick progress ring with rounded ends and its content in the middle.
///
/// [value] is 0–1 (more is held at a full ring: say "over" with [color] and
/// the text, not with a ring that wraps). The arc sweeps in on first show and
/// eases between values; with Reduce Motion it is simply there.
class HxProgressRing extends StatelessWidget {
  const HxProgressRing({
    super.key,
    required this.value,
    required this.color,
    this.size = 64,
    this.strokeWidth = 6,
    this.child,
  });

  final double value;
  final Color color;
  final double size;
  final double strokeWidth;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final target = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    final track = context.hx.surfaceVariant;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target),
        duration: HxMotion.scaled(context, HxMotion.slower),
        curve: HxMotion.emphasized,
        builder: (context, v, child) => CustomPaint(
          painter: _RingPainter(
            value: v,
            color: color,
            track: track,
            strokeWidth: strokeWidth,
          ),
          child: Center(child: child),
        ),
        child: child,
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.color,
    required this.track,
    required this.strokeWidth,
  });

  final double value;
  final Color color;
  final Color track;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, base..color = track);
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      base..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value ||
      old.color != color ||
      old.track != track ||
      old.strokeWidth != strokeWidth;
}
