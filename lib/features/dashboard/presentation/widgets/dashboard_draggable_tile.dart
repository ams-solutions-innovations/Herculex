import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A dashboard widget in edit mode: press and hold to pick it up. Where it
/// goes is decided by the dashboard from the pointer, not by a drop target.
class DashboardDraggableTile extends StatelessWidget {
  const DashboardDraggableTile({
    super.key,
    required this.id,
    required this.width,
    required this.offersStack,
    required this.onDragStarted,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.child,
  });

  final String id;

  /// How wide the tile is in the grid, for the copy under the finger.
  final double width;

  /// Letting go now stacks the held widget onto this one.
  final bool offersStack;

  final VoidCallback onDragStarted;
  final DragUpdateCallback onDragUpdate;
  final VoidCallback onDragEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return LongPressDraggable<String>(
      data: id,
      delay: const Duration(milliseconds: 120),
      onDragStarted: onDragStarted,
      onDragUpdate: onDragUpdate,
      // Nothing accepts the drag, so this is called on every release, even
      // when the widget has since been rebuilt elsewhere.
      onDraggableCanceled: (_, _) => onDragEnd(),
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: width,
          child: Transform.scale(
            scale: 1.04,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    // fixed-colour: shadow
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 24,
                    spreadRadius: 4,
                    offset: const Offset(0, 10),
                  ),
                  BoxShadow(
                    color: hx.primary.withValues(alpha: 0.35),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Transform.rotate(
                angle: 0.025,
                child: Opacity(opacity: 0.95, child: child),
              ),
            ),
          ),
        ),
      ),
      childWhenDragging: AnimatedOpacity(
        duration: HxMotion.fast,
        opacity: 0.25,
        child: child,
      ),
      child: AnimatedScale(
        scale: offersStack ? 0.96 : 1,
        duration: HxMotion.fast,
        curve: HxMotion.emphasized,
        child: AnimatedContainer(
          duration: HxMotion.fast,
          curve: HxMotion.emphasized,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: offersStack
                ? Border.all(color: hx.primary, width: 2.5)
                : null,
            boxShadow: offersStack
                ? [
                    BoxShadow(
                      color: hx.primary.withValues(alpha: 0.5),
                      blurRadius: 18,
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [child, if (offersStack) const _StackHint()],
          ),
        ),
      ),
    );
  }
}

class _StackHint extends StatelessWidget {
  const _StackHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: context.hx.primary,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3), // fixed-colour: shadow
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.layers_outlined,
            size: 14,
            color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
          ),
          const SizedBox(width: 4),
          Text(
            'Drop to Stack',
            style: TextStyle(
              color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
