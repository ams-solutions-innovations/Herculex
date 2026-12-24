import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Which way a page change travels.
enum SlideDirection {
  /// The new page comes in from the right, like a pushed route.
  forward,

  /// The new page comes in from the left, like a popped route.
  back,
}

/// Slides between whole onboarding pages whenever [child]'s key changes.
///
/// The old page leaves the way the new one pushes it, so a step forward
/// reads as right-to-left and a step back as left-to-right. With the OS
/// "reduce motion" setting on, pages swap without moving.
class OnboardingSlideSwitcher extends StatelessWidget {
  const OnboardingSlideSwitcher({
    super.key,
    required this.direction,
    required this.child,
  });

  /// Direction of the change that produced [child]. Applies to the page
  /// leaving as well, which is why the transition is rebuilt each time.
  final SlideDirection direction;

  /// A full page whose key names it: a new key means a new page.
  final Widget child;

  static const duration = Duration(milliseconds: 340);

  @override
  Widget build(BuildContext context) {
    final from = direction == SlideDirection.forward ? 1.0 : -1.0;
    final currentKey = child.key;
    return AnimatedSwitcher(
      duration: HxMotion.isReduced(context) ? Duration.zero : duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeOutCubic,
      // A fresh closure on every build is deliberate: AnimatedSwitcher
      // re-applies a changed builder to the page already leaving, so it exits
      // in the direction of the latest change.
      transitionBuilder: (page, animation) {
        final incoming = page.key == currentKey;
        // The leaving page runs its animation from 1 back to 0, so its tween
        // starts where it will end up: off the opposite edge.
        final offset = Tween<Offset>(
          begin: Offset(incoming ? from : -from, 0),
          end: Offset.zero,
        );
        return SlideTransition(position: animation.drive(offset), child: page);
      },
      child: child,
    );
  }
}
