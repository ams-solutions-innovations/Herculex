import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:herculex/design_system/motion/hx_grow_transition.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The iOS slide (and its edge-swipe back), with the app's backdrop painted
/// under each screen.
///
/// Every Scaffold is transparent: the gradient is painted once, behind the
/// navigator. Once a slide finishes that is fine, because the screen below is
/// no longer painted. During one, both are, so the screen coming in showed the
/// one underneath through it.
class HxPageTransitionsBuilder extends CupertinoPageTransitionsBuilder {
  const HxPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    Widget page = DecoratedBox(
      decoration: BoxDecoration(gradient: context.hx.backgroundGradient),
      child: child,
    );
    var primary = animation;
    var secondary = secondaryAnimation;
    // Standard moves as it always has. A Simplified design with motion
    // reduced fades in place; the edge swipe stays.
    if (context.hxLook.livingMotion) {
      final calm = HxMotion.isReduced(context);
      // In the tree either way, so flipping the switch keeps the page's state.
      page = _CalmFade(
        route: route,
        animation: animation,
        calm: calm,
        child: page,
      );
      if (calm) {
        primary = kAlwaysCompleteAnimation;
        secondary = kAlwaysDismissedAnimation;
      }
    }
    return super.buildTransitions(route, context, primary, secondary, page);
  }
}

class _CalmFade extends StatelessWidget {
  const _CalmFade({
    required this.route,
    required this.animation,
    required this.calm,
    required this.child,
  });

  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final bool calm;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      var opacity = 1.0;
      if (calm) {
        // The fade takes the first 200 ms of the route's time, both ways.
        final share =
            HxGrowTiming.calmFade.inMicroseconds /
            route.transitionDuration.inMicroseconds;
        final value = animation.value;
        opacity = route.popGestureInProgress
            ? value
            : animation.status == AnimationStatus.reverse
            ? 1 - math.min(1.0, (1 - value) / share)
            : math.min(1.0, value / share);
      }
      return Opacity(
        key: const ValueKey('hx-page-fade'),
        opacity: opacity.clamp(0.0, 1.0),
        child: child,
      );
    },
  );
}
