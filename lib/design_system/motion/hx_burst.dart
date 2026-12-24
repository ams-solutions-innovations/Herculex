import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Six dots flying out from the middle, once. Nothing when motion is reduced.
class HxBurst extends StatefulWidget {
  const HxBurst({
    super.key,
    required this.play,
    this.wait = HxBurst.defaultWait,
    this.length = HxBurst.defaultLength,
  });

  /// The dots go once, each time this turns true.
  final bool play;

  final Duration wait;
  final Duration length;

  static const defaultWait = Duration(milliseconds: 120);
  static const defaultLength = Duration(milliseconds: 520);

  @override
  State<HxBurst> createState() => _HxBurstState();
}

class _HxBurstState extends State<HxBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.wait + widget.length,
  );

  bool _played = false;

  double get _from =>
      widget.wait.inMicroseconds / (widget.wait + widget.length).inMicroseconds;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(HxBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.play && !oldWidget.play) _played = false;
    _start();
  }

  void _start() {
    if (!widget.play || _played || HxMotion.isReduced(context)) return;
    _played = true;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final value = _controller.value;
          if (value <= _from || value >= 1) return const SizedBox.expand();
          return CustomPaint(
            key: const ValueKey('hx-burst-dots'),
            size: Size.infinite,
            painter: _Dots(
              Curves.easeOut.transform((value - _from) / (1 - _from)),
              [hx.primary, hx.success, hx.warning],
            ),
          );
        },
      ),
    );
  }
}

class _Dots extends CustomPainter {
  const _Dots(this.t, this.colors);

  final double t;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final reach = size.shortestSide / 2;
    final paint = Paint();
    for (var i = 0; i < 6; i++) {
      final angle = i * math.pi / 3 - math.pi / 2;
      paint.color = colors[i % colors.length].withValues(alpha: 1 - t);
      canvas.drawCircle(
        centre +
            Offset(math.cos(angle), math.sin(angle)) *
                (reach * (0.4 + 0.6 * t)),
        4,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Dots oldDelegate) => oldDelegate.t != t;
}
