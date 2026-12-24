part of '../duration_wheel_sheet.dart';

/// Custom painter for the circular 60s time dial
class _DurationDialPainter extends CustomPainter {
  final int seconds;
  final int minutes;
  final bool isDragging;
  final List<Color> ring;
  final Color tick;
  final Color glow;
  final Color knob;
  final Color knobBorder;

  _DurationDialPainter({
    required this.seconds,
    required this.minutes,
    required this.isDragging,
    required this.ring,
    required this.tick,
    required this.glow,
    required this.knob,
    required this.knobBorder,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 16;

    // Outer background track
    final trackPaint = Paint()
      ..color = AppColors.surfaceVariant.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    canvas.drawCircle(center, radius, trackPaint);

    // Active progress arc (seconds 0..60)
    final sweepAngle = (seconds / 60.0) * 2 * math.pi;
    final progressPaint = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: ring,
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 10;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle > 0 ? sweepAngle : 0.01,
      false,
      progressPaint,
    );

    // Second tick marks around the ring (every 5 seconds prominent, every 1s subtle)
    final tickPaint = Paint()
      ..color = AppColors.outline.withValues(alpha: 0.35)
      ..strokeWidth = 1.5;

    final majorTickPaint = Paint()
      ..color = tick
      ..strokeWidth = 2.5;

    for (var s = 0; s < 60; s++) {
      final isMajor = s % 5 == 0;
      final angle = (s / 60.0) * 2 * math.pi - (math.pi / 2);
      final outerR = radius + 6;
      final innerR = isMajor ? radius - 10 : radius - 5;

      final p1 = Offset(
        center.dx + outerR * math.cos(angle),
        center.dy + outerR * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + innerR * math.cos(angle),
        center.dy + innerR * math.sin(angle),
      );
      canvas.drawLine(p1, p2, isMajor ? majorTickPaint : tickPaint);
    }

    // Drag knob / pointer at current second position
    final currentAngle = (seconds / 60.0) * 2 * math.pi - (math.pi / 2);
    final knobCenter = Offset(
      center.dx + radius * math.cos(currentAngle),
      center.dy + radius * math.sin(currentAngle),
    );

    // Outer glow on knob
    final knobGlowPaint = Paint()
      ..color = glow.withValues(alpha: isDragging ? 0.6 : 0.3)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(knobCenter, isDragging ? 16 : 12, knobGlowPaint);

    // Inner solid knob
    final knobPaint = Paint()
      ..color = knob
      ..style = PaintingStyle.fill;
    canvas.drawCircle(knobCenter, isDragging ? 9 : 7, knobPaint);

    final knobBorderPaint = Paint()
      ..color = knobBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawCircle(knobCenter, isDragging ? 9 : 7, knobBorderPaint);
  }

  @override
  bool shouldRepaint(covariant _DurationDialPainter oldDelegate) {
    return oldDelegate.seconds != seconds ||
        oldDelegate.minutes != minutes ||
        oldDelegate.isDragging != isDragging ||
        oldDelegate.tick != tick ||
        oldDelegate.ring != ring ||
        oldDelegate.glow != glow ||
        oldDelegate.knob != knob ||
        oldDelegate.knobBorder != knobBorder;
  }
}
