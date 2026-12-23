import 'package:flutter/material.dart';

import 'package:herculex/design_system/tokens/tokens.dart';

/// Lays one area's tile under a card that takes no colour of its own, so a
/// card shared between screens can be tinted from outside. Inside the tile,
/// text and outlined buttons are ink. Does nothing in a design without tints.
class HxTint extends StatelessWidget {
  const HxTint({super.key, required this.block, required this.child});

  final HxBlock block;
  final Widget child;

  /// The nearest tile colour, or null outside one.
  static Color? fillOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TintScope>()?.fill;

  @override
  Widget build(BuildContext context) {
    final fill = context.hxBlock(block);
    final theme = Theme.of(context);
    final ink = context.hx.onSurface;
    return _TintScope(
      fill: fill,
      child: Theme(
        data: fill == null
            ? theme
            : theme.copyWith(
                textButtonTheme: TextButtonThemeData(
                  style: TextButton.styleFrom(
                    foregroundColor: ink,
                  ).merge(theme.textButtonTheme.style),
                ),
                outlinedButtonTheme: OutlinedButtonThemeData(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ink,
                    side: BorderSide(color: context.hxTrack!),
                  ).merge(theme.outlinedButtonTheme.style),
                ),
              ),
        child: child,
      ),
    );
  }
}

/// An inset plate for a chart on a tinted tile, so bars and labels read on a
/// plain ground. The child alone in a design without tints.
class HxPlate extends StatelessWidget {
  const HxPlate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fill = context.hxPlate;
    if (fill == null) return child;
    return Container(
      key: const ValueKey('hx-plate'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
  }
}

class _TintScope extends InheritedWidget {
  const _TintScope({required this.fill, required super.child});

  final Color? fill;

  @override
  bool updateShouldNotify(_TintScope old) => old.fill != fill;
}
