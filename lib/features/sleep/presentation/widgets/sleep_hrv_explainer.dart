import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// What HRV is, in plain words, with a picture of why the gap between beats
/// is the thing being measured.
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
          child: CustomPaint(painter: _BeatsPainter(hx.domainRecovery)),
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
            reading('Below usual', 'Go easier', hx.warning),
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
  const _BeatsPainter(this.color);

  final Color color;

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
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BeatsPainter old) => old.color != color;
}
