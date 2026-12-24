import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A card opening out of the tile it was tapped on, and folding back into it.
abstract final class HxGrowTiming {
  static const open = Duration(milliseconds: 420);
  static const openCurve = Cubic(0.05, 0.7, 0.1, 1);
  static const close = Duration(milliseconds: 340);
  static const closeCurve = Cubic(0.4, 0, 0.2, 1);
  static const closeFade = Duration(milliseconds: 140);
  static const calmFade = Duration(milliseconds: 200);
  static const lift = Duration(milliseconds: 160);
  static const liftCurve = Cubic(0.2, 0, 0, 1);
  static const liftScale = 1.02;
  static const contentStart = Duration(milliseconds: 140);
  static const contentStep = Duration(milliseconds: 60);
  static const contentFade = Duration(milliseconds: 260);
  static const contentSlide = Duration(milliseconds: 360);
  static const contentRise = 16.0;
  static const tileRadius = 26.0;
}

/// The tile the next [HxGrowPage] grows out of. A tile sets it just before it
/// navigates; the route takes it once, when it is created. The key, not a
/// rect, is kept: the tile is measured again on the way back.
abstract final class HxGrowOrigin {
  static GlobalKey? _pending;

  static void set(GlobalKey tile) => _pending = tile;

  static GlobalKey? take() {
    final tile = _pending;
    _pending = null;
    return tile;
  }
}

/// Pushes [builder]'s page so that it grows out of [origin].
Future<T?> showHxGrowingCard<T>(
  BuildContext context, {
  required GlobalKey origin,
  required WidgetBuilder builder,
}) => Navigator.of(
  context,
).push<T>(HxGrowRoute<T>(origin: origin, builder: builder));

/// A go_router page that grows out of a tile when one asked for it, and is an
/// ordinary page otherwise (a link, the rail, the profile screen).
class HxGrowPage<T> extends Page<T> {
  const HxGrowPage({
    required this.child,
    super.key,
    super.name,
    super.restorationId,
  });

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) {
    final origin = HxGrowOrigin.take();
    return origin == null
        ? _PlainRoute<T>(this)
        : HxGrowRoute<T>(origin: origin, settings: this);
  }
}

/// What `MaterialPage` does, for a [HxGrowPage] nothing asked to grow.
class _PlainRoute<T> extends PageRoute<T> with MaterialRouteTransitionMixin<T> {
  _PlainRoute(HxGrowPage<T> page) : super(settings: page);

  @override
  Widget buildContent(BuildContext context) =>
      (settings as HxGrowPage<T>).child;

  @override
  bool get maintainState => true;
}

/// The growing page. It keeps the iOS edge swipe back and replaces the slide.
class HxGrowRoute<T> extends PageRoute<T>
    with CupertinoRouteTransitionMixin<T> {
  HxGrowRoute({required this.origin, this.builder, super.settings});

  final GlobalKey origin;

  /// The page, when the route was not made from a [HxGrowPage].
  final WidgetBuilder? builder;

  @override
  String? get title => null;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  /// The screen underneath stays put.
  @override
  DelegatedTransitionBuilder? get delegatedTransition => null;

  bool get _calm => navigator != null && HxMotion.isReduced(navigator!.context);

  @override
  Duration get transitionDuration =>
      _calm ? HxGrowTiming.calmFade : HxGrowTiming.open;

  @override
  Duration get reverseTransitionDuration =>
      _calm ? HxGrowTiming.calmFade : HxGrowTiming.close;

  @override
  Widget buildContent(BuildContext context) =>
      builder?.call(context) ?? (settings as HxGrowPage<T>).child;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final calm = HxMotion.isReduced(context);
    return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
      this,
      context,
      kAlwaysCompleteAnimation,
      calm ? kAlwaysDismissedAnimation : secondaryAnimation,
      _GrowWindow(route: this, animation: animation, calm: calm, child: child),
    );
  }

  /// Read from the controller: the first frame of a push is offstage, and
  /// there the route's animation claims to be complete already.
  bool get _isOpen => controller?.isCompleted ?? false;

  /// Where the tile is now, in the navigator's coordinates, or null when it
  /// has gone or is off screen.
  Rect? _tileRect(Size screen) {
    final box = origin.currentContext?.findRenderObject();
    final root = navigator?.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(root),
      Offset.zero & box.size,
    );
    return rect.overlaps(Offset.zero & screen) ? rect : null;
  }
}

/// The clipped window the page is seen through while it grows or folds.
class _GrowWindow extends StatelessWidget {
  const _GrowWindow({
    required this.route,
    required this.animation,
    required this.calm,
    required this.child,
  });

  final HxGrowRoute<dynamic> route;
  final Animation<double> animation;
  final bool calm;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gradient = Theme.of(
      context,
    ).extension<HxColors>()?.backgroundGradient;
    Widget page = DecoratedBox(
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null ? Theme.of(context).canvasColor : null,
      ),
      child: child,
    );
    if (!calm) {
      page = HxGrowScope(isOpen: () => route._isOpen, child: page);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = constraints.biggest;
        return AnimatedBuilder(
          animation: animation,
          child: page,
          builder: (context, child) {
            final value = animation.value;
            var rect = Offset.zero & screen;
            var radius = 0.0;
            var opacity = 1.0;
            if (calm) {
              opacity = value;
            } else {
              // A swipe moves with the finger; otherwise each way has its
              // own curve.
              final closing = animation.status == AnimationStatus.reverse;
              final grown = route.popGestureInProgress
                  ? value
                  : closing
                  ? 1 - HxGrowTiming.closeCurve.transform(1 - value)
                  : HxGrowTiming.openCurve.transform(value);
              final tile = route._tileRect(screen);
              if (tile == null) {
                opacity = value;
              } else {
                rect = Rect.lerp(tile, rect, grown)!;
                radius = HxGrowTiming.tileRadius * (1 - grown);
                if (closing && !route.popGestureInProgress) {
                  final share =
                      HxGrowTiming.closeFade.inMilliseconds /
                      HxGrowTiming.close.inMilliseconds;
                  opacity = math.min(1, value / share);
                }
              }
            }
            return Opacity(
              key: const ValueKey('hx-grow-fade'),
              opacity: opacity.clamp(0.0, 1.0),
              child: Stack(
                children: [
                  Positioned.fromRect(
                    rect: rect,
                    child: ClipRRect(
                      key: const ValueKey('hx-grow-window'),
                      borderRadius: BorderRadius.circular(radius),
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: screen.width,
                        maxWidth: screen.width,
                        minHeight: screen.height,
                        maxHeight: screen.height,
                        child: Transform.translate(
                          offset: -rect.topLeft,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Present on a page that is growing, so its parts can come in one by one.
class HxGrowScope extends InheritedWidget {
  const HxGrowScope({super.key, required this.isOpen, required super.child});

  /// Whether the card has finished opening.
  final bool Function() isOpen;

  static HxGrowScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HxGrowScope>();

  @override
  bool updateShouldNotify(HxGrowScope oldWidget) => false;
}

/// One part of a growing page: it fades and rises in after the card, [order]
/// steps behind the first. On any other page it is just [child].
class HxGrowIn extends StatefulWidget {
  const HxGrowIn({super.key, required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  State<HxGrowIn> createState() => _HxGrowInState();
}

class _HxGrowInState extends State<HxGrowIn>
    with SingleTickerProviderStateMixin {
  AnimationController? _in;

  late final Duration _start =
      HxGrowTiming.contentStart + HxGrowTiming.contentStep * widget.order;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = HxGrowScope.maybeOf(context);
    if (scope == null || _in != null) return;
    final controller = AnimationController(
      vsync: this,
      duration: _start + HxGrowTiming.contentSlide,
    );
    _in = controller;
    // A part that is first built once the page is open (scrolled into view)
    // is simply there.
    if (scope.isOpen()) {
      controller.value = 1;
    } else {
      controller.forward();
    }
  }

  @override
  void dispose() {
    _in?.dispose();
    super.dispose();
  }

  Curve _part(Duration length, Curve curve) {
    final total = _in!.duration!.inMicroseconds;
    return Interval(
      _start.inMicroseconds / total,
      (_start + length).inMicroseconds / total,
      curve: curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _in;
    if (controller == null) return widget.child;
    final slide = CurveTween(
      curve: _part(HxGrowTiming.contentSlide, HxGrowTiming.openCurve),
    );
    return FadeTransition(
      opacity: CurveTween(
        curve: _part(HxGrowTiming.contentFade, HxGrowTiming.openCurve),
      ).animate(controller),
      child: AnimatedBuilder(
        animation: controller,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(
            0,
            HxGrowTiming.contentRise * (1 - slide.evaluate(controller)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Holds the key a card grows from, for a widget that has no state of its own.
class HxGrowSource extends StatefulWidget {
  const HxGrowSource({super.key, required this.builder});

  final Widget Function(BuildContext context, GlobalKey origin) builder;

  @override
  State<HxGrowSource> createState() => _HxGrowSourceState();
}

class _HxGrowSourceState extends State<HxGrowSource> {
  final _origin = GlobalKey();

  @override
  Widget build(BuildContext context) => widget.builder(context, _origin);
}

/// The small lift a tile makes under the finger. It waits for nothing: the
/// tap underneath fires as it always did.
class HxLift extends StatefulWidget {
  const HxLift({super.key, required this.child});

  final Widget child;

  @override
  State<HxLift> createState() => _HxLiftState();
}

class _HxLiftState extends State<HxLift> {
  bool _down = false;

  void _set(bool down) {
    if (down != _down && mounted) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down && !HxMotion.isReduced(context) ? HxGrowTiming.liftScale : 1,
      duration: HxGrowTiming.lift,
      curve: HxGrowTiming.liftCurve,
      child: widget.child,
    ),
  );
}
