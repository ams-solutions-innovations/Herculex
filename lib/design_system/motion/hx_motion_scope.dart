import 'package:flutter/widgets.dart';

/// Carries the user's Calm motion choice to everything below it, so
/// `HxMotion.isReduced` answers for the phone's setting and ours alike.
class HxMotionScope extends InheritedWidget {
  const HxMotionScope({super.key, required this.calm, required super.child});

  final bool calm;

  static bool calmOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HxMotionScope>()?.calm ??
      false;

  @override
  bool updateShouldNotify(HxMotionScope oldWidget) => calm != oldWidget.calm;
}
