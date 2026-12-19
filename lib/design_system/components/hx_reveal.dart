import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Plays a short 0 → 1 reveal once, when it first appears, and hands the
/// eased value to [builder]. It is for things that explain themselves by
/// arriving: a bar growing to its length, a dot sliding to its value.
///
/// When the phone asks for no motion (iOS Reduce Motion, Android "Remove
/// animations"), or [animate] is false, the first build already shows the end
/// state and no controller runs.
///
/// Build only transforms and opacity from `t`, so the layout never moves.
class HxReveal extends StatefulWidget {
  const HxReveal({
    super.key,
    required this.builder,
    this.duration = HxMotion.slower,
    this.delay = Duration.zero,
    this.curve = HxMotion.emphasized,
    this.animate = true,
    this.child,
  });

  /// Called with the eased value, 0 at the start and 1 at the end. [child] is
  /// whatever the builder does not need to rebuild.
  final Widget Function(BuildContext context, double t, Widget? child) builder;
  final Duration duration;

  /// Waited out before the reveal starts, so siblings can follow each other.
  final Duration delay;
  final Curve curve;
  final bool animate;
  final Widget? child;

  /// A reveal over [duration] after [delay] stays inside the plan's 1.5 s.
  static const longest = Duration(milliseconds: 1500);

  @override
  State<HxReveal> createState() => _HxRevealState();
}

class _HxRevealState extends State<HxReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.delay + widget.duration,
  );
  late final Animation<double> _eased;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final total = (widget.delay + widget.duration).inMicroseconds;
    final begin = total == 0 ? 0.0 : widget.delay.inMicroseconds / total;
    _eased = CurvedAnimation(
      parent: _controller,
      curve: Interval(begin, 1, curve: widget.curve),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.animate || HxMotion.isReduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _eased,
    child: widget.child,
    builder: (context, child) => widget.builder(context, _eased.value, child),
  );
}

/// Grows [child] from one edge to its full size, and fades it in.
class HxGrow extends StatelessWidget {
  const HxGrow({
    super.key,
    required this.child,
    this.axis = Axis.horizontal,
    this.alignment,
    this.duration = HxMotion.slower,
    this.delay = Duration.zero,
    this.animate = true,
  });

  final Widget child;

  /// The axis it grows along: horizontal bars grow in width from the left,
  /// vertical ones in height from the bottom.
  final Axis axis;

  /// The edge it grows from; defaults to the left or the bottom.
  final Alignment? alignment;
  final Duration duration;
  final Duration delay;
  final bool animate;

  @override
  Widget build(BuildContext context) => HxReveal(
    duration: duration,
    delay: delay,
    animate: animate,
    child: child,
    builder: (context, t, child) => Transform.scale(
      scaleX: axis == Axis.horizontal ? t : 1,
      scaleY: axis == Axis.vertical ? t : 1,
      alignment:
          alignment ??
          (axis == Axis.horizontal
              ? Alignment.centerLeft
              : Alignment.bottomCenter),
      child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
    ),
  );
}

/// Pops [child] in from a little smaller, fading as it goes: for small marks
/// that arrive one after another, like the rings of a week.
class HxPopIn extends StatelessWidget {
  const HxPopIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = HxMotion.slow,
    this.animate = true,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final bool animate;

  @override
  Widget build(BuildContext context) => HxReveal(
    duration: duration,
    delay: delay,
    animate: animate,
    child: child,
    builder: (context, t, child) => Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.scale(scale: 0.6 + 0.4 * t, child: child),
    ),
  );
}
