part of '../hx_nav_bar.dart';

/// Simplified designs: a solid dark pill. The current page is a lighter pill
/// with its icon and name; the others are icons only. The selection moves
/// with the same duration as Standard's lens, and reduced motion snaps it.
class _SageNavPill extends StatelessWidget {
  const _SageNavPill({required this.currentIndex, required this.onTap});

  static const height = 68.0;
  static const _itemHeight = 52.0;
  static const _iconOnlyWidth = 44.0;
  static const _homeLabel = 'Home';

  final int currentIndex;
  final ValueChanged<int> onTap;

  static String labelFor(int index) =>
      index == 0 ? _homeLabel : HxNavBar.destinations[index].label;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final duration = HxMotion.isReduced(context)
        ? Duration.zero
        : HxMotion.base;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: hx.isDark ? hx.surfaceContainerLowest : hx.onSurface,
        borderRadius: BorderRadius.circular(height / 2),
        boxShadow: const [HxGlass.paperShadow],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (var i = 0; i < HxNavBar.destinations.length; i++)
              if (i == currentIndex)
                Expanded(child: _item(context, i, true, duration))
              else
                SizedBox(
                  width: _iconOnlyWidth,
                  child: _item(context, i, false, duration),
                ),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int i, bool selected, Duration duration) {
    final hx = context.hx;
    final label = labelFor(i);
    final icon = Icon(
      HxNavBar.destinations[i].icon,
      size: 22,
      color: selected ? hx.onSurface : hx.tertiary,
    );
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Haptics.selection();
            onTap(i);
          },
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              curve: HxMotion.standard,
              height: _itemHeight,
              padding: EdgeInsets.symmetric(horizontal: selected ? 12 : 0),
              decoration: BoxDecoration(
                color: selected
                    ? (hx.isDark ? hx.surfaceVariant : hx.background)
                    : hx.background.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(_itemHeight / 2),
              ),
              child: selected
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        icon,
                        const SizedBox(width: 6),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: context.hxLook.fontBody,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: hx.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Center(child: icon),
            ),
          ),
        ),
      ),
    );
  }
}
