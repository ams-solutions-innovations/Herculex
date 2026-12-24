import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A bar that takes one pair of plates for every finished set. It counts sets,
/// not kilos, so it works for kettlebells and bodyweight too.
class HxPlateBar extends StatefulWidget {
  const HxPlateBar({super.key, required this.done, required this.total});

  final int done;
  final int total;

  static const slide = Duration(milliseconds: 280);
  static const fade = Duration(milliseconds: 160);
  static const curve = Cubic(0.2, 0.8, 0.2, 1);
  static const distance = 40.0;

  @override
  State<HxPlateBar> createState() => _HxPlateBarState();
}

class _HxPlateBarState extends State<HxPlateBar> {
  /// Plates there from the start are simply there; later ones slide on.
  bool _built = false;

  static const _height = 28.0;
  static const _grip = 48.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _built = true);
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final total = math.max(1, widget.total);
    final done = widget.done.clamp(0, total);
    return Semantics(
      container: true,
      label: '$done of ${widget.total} sets done',
      child: ExcludeSemantics(
        child: SizedBox(
          height: _height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slot = math.min(
                12.0,
                (constraints.maxWidth - _grip) / 2 / total,
              );
              Widget plate(String side, int i) => _Plate(
                key: ValueKey('$side-$i'),
                plateKey: ValueKey('hx-plate-$side-$i'),
                width: math.max(3.0, slot - 2),
                gap: slot >= 5 ? 1 : 0,
                from: side == 'left'
                    ? -HxPlateBar.distance
                    : HxPlateBar.distance,
                slides: _built,
              );
              return Stack(
                alignment: Alignment.center,
                children: [
                  Container(height: 3, color: hx.outlineVariant),
                  Row(
                    children: [
                      // Each side fills from the grip outwards, so a plate
                      // already on never moves.
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            for (var i = done - 1; i >= 0; i--)
                              plate('left', i),
                          ],
                        ),
                      ),
                      const SizedBox(width: _grip),
                      Expanded(
                        child: Row(
                          children: [
                            for (var i = 0; i < done; i++) plate('right', i),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Plate extends StatefulWidget {
  const _Plate({
    super.key,
    required this.plateKey,
    required this.width,
    required this.gap,
    required this.from,
    required this.slides,
  });

  final Key plateKey;
  final double width;
  final double gap;
  final double from;
  final bool slides;

  @override
  State<_Plate> createState() => _PlateState();
}

class _PlateState extends State<_Plate> with SingleTickerProviderStateMixin {
  late final AnimationController _on;

  @override
  void initState() {
    super.initState();
    _on = AnimationController(
      vsync: this,
      duration: HxPlateBar.slide,
      value: widget.slides ? 0 : 1,
    );
    if (widget.slides) _on.forward();
  }

  @override
  void dispose() {
    _on.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = HxMotion.isReduced(context);
    final color = context.hx.primary;
    return AnimatedBuilder(
      animation: _on,
      builder: (context, _) {
        final t = HxPlateBar.curve.transform(_on.value);
        final opacity = math.min(
          1.0,
          _on.value *
              HxPlateBar.slide.inMilliseconds /
              HxPlateBar.fade.inMilliseconds,
        );
        return Transform.translate(
          offset: Offset(still ? 0 : widget.from * (1 - t), 0),
          child: Opacity(
            opacity: opacity,
            child: Container(
              key: widget.plateKey,
              width: widget.width,
              height: 22,
              margin: EdgeInsets.symmetric(horizontal: widget.gap),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        );
      },
    );
  }
}
