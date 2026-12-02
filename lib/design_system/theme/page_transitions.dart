import 'package:flutter/cupertino.dart';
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
    return super.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      DecoratedBox(
        decoration: BoxDecoration(gradient: context.hx.backgroundGradient),
        child: child,
      ),
    );
  }
}
