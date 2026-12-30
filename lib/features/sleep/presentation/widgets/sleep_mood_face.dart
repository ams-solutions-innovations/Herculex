import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';

/// The face of a rating. Only the mouth curve differs, so one face can turn
/// into another: when [mood] changes the mouth bends and the colour fades to
/// the new face over 0.3 s, or at once with Reduce Motion on.
///
/// Standard draws a solid disc with the page colour for eyes and mouth. The
/// Simplified designs draw a soft tint of the mood colour with eyes and mouth
/// in that colour: their page colours made near-black eyes at night, and their
/// text colours near-black discs by day.
class SleepMoodFace extends StatelessWidget {
  const SleepMoodFace({super.key, required this.mood, this.size = 36});

  final SleepMood mood;
  final double size;

  /// -1 is the deepest frown, 1 the widest smile.
  static double curveFor(SleepMood mood) => (mood.value - 3) / 2;

  static Color colorFor(BuildContext context, SleepMood mood) {
    final hx = context.hx;
    return switch (mood) {
      SleepMood.awful => hx.danger,
      SleepMood.poor => hx.warning,
      SleepMood.okay => hx.onSurfaceVariant,
      SleepMood.good => hx.success.withValues(alpha: 0.75),
      SleepMood.great => hx.success,
    };
  }

  @override
  Widget build(BuildContext context) {
    final duration = HxMotion.scaled(context, HxMotion.slow);
    final soft = context.hxLook.design.isSimplified;
    final wash = context.hx.isDark ? 0.22 : 0.16;
    final page = context.hx.background;
    final tone = colorFor(context, mood);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: curveFor(mood)),
      duration: duration,
      curve: HxMotion.emphasized,
      builder: (context, curve, _) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: tone),
        duration: duration,
        curve: HxMotion.emphasized,
        builder: (context, color, _) {
          final now = color ?? tone;
          return CustomPaint(
            size: Size.square(size),
            painter: SleepMoodFacePainter(
              curve: curve,
              face: soft ? now.withValues(alpha: now.a * wash) : now,
              feature: soft ? now : page,
            ),
          );
        },
      ),
    );
  }
}

class SleepMoodFacePainter extends CustomPainter {
  const SleepMoodFacePainter({
    required this.curve,
    required this.face,
    required this.feature,
  });

  /// -1 (frown) to 1 (smile).
  final double curve;
  final Color face;
  final Color feature;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 28 × 28 grid, as on the design board.
    canvas.scale(size.width / 28, size.height / 28);
    canvas.drawCircle(const Offset(14, 14), 13, Paint()..color = face);
    final fill = Paint()..color = feature;
    canvas.drawCircle(const Offset(10, 11), 1.8, fill);
    canvas.drawCircle(const Offset(18, 11), 1.8, fill);
    // The corners move against the middle, so the mouth stays centred.
    final corner = 18 - curve * 2;
    final mouth = Path()
      ..moveTo(9, corner)
      ..quadraticBezierTo(14, corner + curve * 7, 19, corner);
    canvas.drawPath(
      mouth,
      Paint()
        ..color = feature
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(SleepMoodFacePainter old) =>
      old.curve != curve || old.face != face || old.feature != feature;
}
