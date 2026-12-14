import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_glass.dart';
import 'package:herculex/design_system/components/hx_layout_scope.dart';
import 'package:herculex/design_system/components/hx_quick_add_button.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The app's single global bottom navigation: five destinations in one
/// frosted pill, plus a separate quick-add button riding outside it on the
/// right.
///
/// Replaces `widgets/floating_nav_bar.dart`. The selection bubble is a flat
/// filled circle — no colored shadow, no halo pulse. Glass reads as frosted,
/// not glowing, and that rule extends to the quick-add button too: it is its
/// own tinted glass, not a solid fill, and its accent color is deliberately
/// distinct from both the neutral bar glass and the primary selection fill.
class HxNavBar extends StatelessWidget {
  const HxNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.quickAddOpen,
    required this.onQuickAddTap,
  });

  /// In the order of the shell's `MainTab`.
  static const destinations = [
    (icon: Icons.grid_view_rounded, label: 'Dashboard', recovery: false),
    (icon: Icons.restaurant_rounded, label: 'Nutrition', recovery: false),
    (icon: Icons.bedtime_rounded, label: 'Sleep', recovery: true),
    (icon: Icons.fitness_center_rounded, label: 'Workouts', recovery: false),
    (icon: Icons.person_rounded, label: 'Profile', recovery: false),
  ];

  /// The selection bubble and the icon on it, for the destination at [index].
  /// Sleep takes the recovery colour. Some themes make that pale, so its icon
  /// falls back to whichever end of the theme reads better on it.
  static ({Color fill, Color icon}) selectionColors(HxColors hx, int index) {
    if (!destinations[index].recovery) {
      return (fill: hx.primary, icon: hx.onPrimary);
    }
    final fill = hx.domainRecovery;
    if (_contrast(hx.onPrimary, fill) >= 3) {
      return (fill: fill, icon: hx.onPrimary);
    }
    final light = _contrast(hx.onSurface, fill);
    final dark = _contrast(hx.background, fill);
    return (fill: fill, icon: light > dark ? hx.onSurface : hx.background);
  }

  static double _contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
  }

  final int currentIndex;
  final ValueChanged<int> onTap;
  final bool quickAddOpen;
  final VoidCallback onQuickAddTap;

  static const _barHeight = 60.0;

  /// Bottom space, above the system safe area, that content sitting under
  /// the floating bar must leave free: the bar, its margins and a small gap.
  /// Use it for bottom-anchored controls (the workout action bar, the
  /// full-screen workout's Complete Set button) so they never crowd it.
  static const double clearance = _barHeight + HxSpace.x4 * 2 + 12;

  /// [clearance] where the bottom bar is shown; just a margin where the
  /// navigation is a side rail ([HxLayoutScope]) and the bottom is free.
  static double clearanceOf(BuildContext context) =>
      HxLayoutScope.placementOf(context) == HxNavPlacement.rail
      ? HxSpace.x8
      : clearance;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(
        left: HxSpace.x4,
        right: HxSpace.x4,
        top: HxSpace.x4,
        bottom: bottomInset > 0 ? bottomInset + HxSpace.x2 : HxSpace.x4,
      ),
      child: SizedBox(
        height: _barHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: HxGlass(
                borderRadius: HxRadius.pillAll,
                fill: HxGlass.frostedFill(context.hx),
                borderColor: HxGlass.frostedBorder(context.hx),
                padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    const bubbleSize = 44.0;
                    final slotWidth =
                        constraints.maxWidth / destinations.length;
                    final bubbleLeft =
                        slotWidth * currentIndex + (slotWidth - bubbleSize) / 2;
                    final bubbleTop = (constraints.maxHeight - bubbleSize) / 2;

                    return Stack(
                      children: [
                        AnimatedPositioned(
                          duration: HxMotion.slow,
                          curve: HxMotion.emphasized,
                          left: bubbleLeft,
                          top: bubbleTop,
                          child: AnimatedContainer(
                            duration: HxMotion.slow,
                            width: bubbleSize,
                            height: bubbleSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: selectionColors(
                                context.hx,
                                currentIndex,
                              ).fill,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < destinations.length; i++)
                              Expanded(
                                child: _NavItem(
                                  icon: destinations[i].icon,
                                  label: destinations[i].label,
                                  selectedColor: selectionColors(
                                    context.hx,
                                    i,
                                  ).icon,
                                  selected: currentIndex == i,
                                  onTap: () => onTap(i),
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
            const SizedBox(width: HxSpace.x3),
            HxQuickAddButton(
              open: quickAddOpen,
              onTap: onQuickAddTap,
              size: _barHeight,
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selectedColor,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color selectedColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Tooltip(
      message: label,
      child: GestureDetector(
        // The selected destination reports too: the shell scrolls its tab to
        // the top on a second tap.
        onTap: () {
          Haptics.selection();
          onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Icon(
            icon,
            size: 24,
            color: selected ? selectedColor : hx.secondary,
          ),
        ),
      ),
    );
  }
}
