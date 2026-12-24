import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/motion/hx_grow_transition.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Where Home's drawings and slim header are at a scroll offset.
@immutable
class HomeScrollDepth {
  const HomeScrollDepth._({
    required this.drawingDy,
    required this.drawingDegrees,
    required this.drawingScale,
    required this.greetingOpacity,
    required this.tileDrawingDy,
    required this.headerOpacity,
    required this.headerDy,
  });

  factory HomeScrollDepth.at(double offset) {
    // iOS overscroll counts as the top.
    final y = math.max(0.0, offset);
    final p = math.min(1.0, y / _gone);
    return HomeScrollDepth._(
      drawingDy: -math.min(y, 160) * 0.35,
      drawingDegrees: -8 * p,
      drawingScale: 1 - 0.12 * p,
      greetingOpacity: 1 - 0.6 * p,
      tileDrawingDy: -math.min(y, 400) * 0.06,
      headerOpacity: p,
      headerDy: -8 * (1 - p),
    );
  }

  /// The top of the page: nothing moved.
  static final rest = HomeScrollDepth.at(0);

  /// The offset by which the greeting has given way to the slim header.
  static const _gone = 140.0;

  final double drawingDy;
  final double drawingDegrees;
  final double drawingScale;
  final double greetingOpacity;
  final double tileDrawingDy;
  final double headerOpacity;
  final double headerDy;
}

double _offsetOf(ScrollController controller) =>
    controller.hasClients ? controller.positions.first.pixels : 0;

/// Hands Home's scroll position to the cards inside it, so only the drawings
/// rebuild as it moves, never the dashboard.
class HomeScrollScope extends InheritedWidget {
  const HomeScrollScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final ScrollController controller;

  @override
  bool updateShouldNotify(HomeScrollScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Builds [child] for the depth Home is scrolled to. Outside Home, in
/// Standard and with motion reduced, that is always the top.
class HomeDepth extends StatelessWidget {
  const HomeDepth({super.key, required this.builder, required this.child});

  final Widget Function(
    BuildContext context,
    HomeScrollDepth depth,
    Widget child,
  )
  builder;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<HomeScrollScope>();
    final moves =
        scope != null &&
        context.hxLook.livingMotion &&
        !HxMotion.isReduced(context);
    return AnimatedBuilder(
      animation: moves ? scope.controller : kAlwaysDismissedAnimation,
      child: child,
      builder: (context, child) => builder(
        context,
        moves
            ? HomeScrollDepth.at(_offsetOf(scope.controller))
            : HomeScrollDepth.rest,
        child!,
      ),
    );
  }
}

/// The greeting's one line, kept at the top once the card has scrolled away.
class HomeSlimHeader extends StatelessWidget {
  const HomeSlimHeader({
    super.key,
    required this.controller,
    required this.greeting,
  });

  final ScrollController controller;
  final String greeting;

  @override
  Widget build(BuildContext context) {
    // Calm: a fade where it stands, nothing tied to the finger.
    final calm = HxMotion.isReduced(context);
    final theme = Theme.of(context);
    final bar = Container(
      width: double.infinity,
      color: context.hx.gradientTop,
      padding: const EdgeInsets.symmetric(
        horizontal: HxSpace.x6,
        vertical: HxSpace.x3,
      ),
      child: Text(
        greeting,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return AnimatedBuilder(
      animation: controller,
      child: bar,
      builder: (context, bar) {
        final depth = HomeScrollDepth.at(_offsetOf(controller));
        final opacity = calm
            ? (depth.headerOpacity >= 1 ? 1.0 : 0.0)
            : depth.headerOpacity;
        final hidden = opacity < 0.05;
        return IgnorePointer(
          ignoring: hidden,
          child: ExcludeSemantics(
            excluding: hidden,
            child: AnimatedOpacity(
              opacity: opacity,
              duration: calm ? HxGrowTiming.calmFade : Duration.zero,
              child: Transform.translate(
                offset: Offset(0, calm ? 0 : depth.headerDy),
                child: bar,
              ),
            ),
          ),
        );
      },
    );
  }
}
