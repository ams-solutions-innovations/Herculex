import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The round box that finishes a set. The check is drawn in when the set
/// becomes done. Display only: the tap that saves the set belongs to the
/// caller and waits for none of this.
class HxSetTick extends StatefulWidget {
  const HxSetTick({super.key, required this.done, required this.size});

  final bool done;
  final double size;

  static const duration = Duration(milliseconds: 240);

  @override
  State<HxSetTick> createState() => _HxSetTickState();
}

class _HxSetTickState extends State<HxSetTick>
    with SingleTickerProviderStateMixin {
  late final AnimationController _draw;

  @override
  void initState() {
    super.initState();
    _draw = AnimationController(
      vsync: this,
      duration: HxSetTick.duration,
      value: widget.done ? 1 : 0,
    );
  }

  @override
  void didUpdateWidget(HxSetTick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.done == oldWidget.done) return;
    if (!widget.done) {
      _draw.value = 0;
    } else if (HxMotion.isReduced(context)) {
      _draw.value = 1;
    } else {
      _draw.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return AnimatedContainer(
      duration: HxMotion.scaled(context, const Duration(milliseconds: 150)),
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: widget.done ? hx.primary : Colors.transparent,
        border: Border.all(
          color: widget.done ? hx.primary : hx.outline,
          width: 2,
        ),
      ),
      child: widget.done
          ? AnimatedBuilder(
              animation: _draw,
              builder: (context, _) => CustomPaint(
                key: const ValueKey('hx-set-tick-check'),
                painter: HxCheckPainter(
                  Curves.easeOut.transform(_draw.value),
                  hx.onPrimary,
                ),
              ),
            )
          : Icon(Icons.check, size: widget.size * 0.57, color: hx.outline),
    );
  }
}

/// A check mark, [progress] of the way drawn.
@visibleForTesting
class HxCheckPainter extends CustomPainter {
  const HxCheckPainter(this.progress, this.color);

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.22, size.height * 0.53)
      ..lineTo(size.width * 0.42, size.height * 0.72)
      ..lineTo(size.width * 0.76, size.height * 0.30);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.11
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(HxCheckPainter old) =>
      old.progress != progress || old.color != color;
}
