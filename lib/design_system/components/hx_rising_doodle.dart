import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A drawing that comes up into place once, like a moon rising. With Calm
/// motion or reduced motion it only fades.
class HxRisingDoodle extends StatefulWidget {
  const HxRisingDoodle(this.id, {super.key, required this.size});

  final HxDoodleId id;
  final double size;

  static const rise = Duration(milliseconds: 1800);

  @override
  State<HxRisingDoodle> createState() => _HxRisingDoodleState();
}

class _HxRisingDoodleState extends State<HxRisingDoodle>
    with SingleTickerProviderStateMixin {
  static const _height = 24.0;
  static const _stillFade = Duration(milliseconds: 200);

  late final AnimationController _rise;
  bool _still = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _rise = AnimationController(
      vsync: this,
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = HxMotion.isReduced(context);
    if (_started) return;
    _started = true;
    _rise.duration = _still ? _stillFade : HxRisingDoodle.rise;
    _rise.forward();
  }

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _rise,
    child: HxDoodle(widget.id, size: widget.size),
    builder: (context, child) {
      final up = Curves.easeOutCubic.transform(_rise.value);
      return Opacity(
        opacity: up,
        child: Transform.translate(
          offset: Offset(0, _still ? 0 : _height * (1 - up)),
          child: child,
        ),
      );
    },
  );
}
