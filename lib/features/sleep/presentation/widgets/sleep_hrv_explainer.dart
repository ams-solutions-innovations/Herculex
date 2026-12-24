import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// What HRV is, in plain words, with a picture of why the gap between beats
/// is the thing being measured. The line draws itself once, left to right, so
/// the gaps are seen arriving one after another.
class SleepHrvExplainer extends StatelessWidget {
  const SleepHrvExplainer({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.4);
    Widget reading(String title, String meaning, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: HxRadius.mdAll,
        ),
        child: Column(
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              meaning,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
            ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'What is HRV?',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 64,
          width: double.infinity,
          child: HxReveal(
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeInOut,
            builder: (context, t, _) =>
                CustomPaint(painter: _BeatsPainter(hx.domainRecovery, t)),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          "Your heart doesn't beat like a metronome. The gap between beats "
          'keeps changing a little, and HRV measures how much.',
          style: body,
        ),
        const SizedBox(height: 8),
        Text(
          'More variation usually means your body is relaxed and recovered. '
          "Compare it only with your own usual: other people's numbers say "
          'little about you.',
          style: body,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            reading('Below usual', 'Go easier', context.hxWarningText),
            const SizedBox(width: 6),
            reading('Usual', 'Train as planned', hx.domainRecovery),
            const SizedBox(width: 6),
            reading('Above usual', 'Recovered', hx.success),
          ],
        ),
      ],
    );
  }
}

/// Four heartbeats with slightly different gaps between them.
class _BeatsPainter extends CustomPainter {
  const _BeatsPainter(this.color, this.progress);

  final Color color;

  /// How much of the line is drawn, 0 to 1.
  final double progress;

  /// Where each beat sits, as a share of the width; the gaps differ on
  /// purpose.
  static const _beats = [0.12, 0.36, 0.66, 0.88];

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height * 0.72;
    final path = Path()..moveTo(0, base);
    for (final beat in _beats) {
      final x = size.width * beat;
      path
        ..lineTo(x - 6, base)
        ..lineTo(x, size.height * 0.08)
        ..lineTo(x + 6, size.height * 0.96)
        ..lineTo(x + 10, base);
    }
    path.lineTo(size.width, base);
    final metric = path.computeMetrics().first;
    final reached = metric.length * progress.clamp(0.0, 1.0);
    canvas.drawPath(
      metric.extractPath(0, reached),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    // The pen, while the line is still being drawn.
    if (progress > 0 && progress < 1) {
      final tip = metric.getTangentForOffset(reached);
      if (tip != null) {
        canvas.drawCircle(tip.position, 3.5, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_BeatsPainter old) =>
      old.color != color || old.progress != progress;
}
