import 'dart:async';
import 'dart:ui';

/// What holding a dragged dashboard widget over a tile is about to do.
enum DashboardDragZone { stack, move }

/// The middle half of a tile is for stacking onto it; the rest of it, and all
/// of a tile that cannot be stacked with, means "put it here".
DashboardDragZone dashboardDragZone(
  Rect tile,
  Offset pointer, {
  required bool canStack,
}) {
  final middle = Rect.fromCenter(
    center: tile.center,
    width: tile.width / 2,
    height: tile.height / 2,
  );
  return canStack && middle.contains(pointer)
      ? DashboardDragZone.stack
      : DashboardDragZone.move;
}

/// Turns where a dragged widget hovers into moves and stacks.
///
/// Resting near a tile's edge moves the widget there while it is still held,
/// so the others make room. Resting on a tile's middle offers to stack, and
/// only letting go then does it.
class DashboardDragSession {
  DashboardDragSession({required this.onMove, required this.onStackOffer});

  static const moveDelay = Duration(milliseconds: 300);
  static const stackDelay = Duration(milliseconds: 550);

  /// Move the dragged widget to where the tile with this id is.
  final void Function(String targetId) onMove;

  /// [stackTarget] changed.
  final void Function() onStackOffer;

  String? _target;
  DashboardDragZone? _zone;
  String? _movedOnto;
  String? _stackTarget;
  Timer? _timer;

  /// The tile that letting go now would stack onto.
  String? get stackTarget => _stackTarget;

  /// The pointer is over [target] (never the dragged widget itself), or over
  /// no tile when null.
  void hover(String? target, DashboardDragZone? zone) {
    if (target == _target && zone == _zone) return;
    // One move per visit: the layout shifting under a still finger must not
    // send the widget back and forth.
    if (target != _target) _movedOnto = null;
    _target = target;
    _zone = zone;
    _timer?.cancel();
    _offerStack(null);
    if (target == null || zone == null) return;
    switch (zone) {
      case DashboardDragZone.stack:
        _timer = Timer(stackDelay, () => _offerStack(target));
      case DashboardDragZone.move:
        if (_movedOnto == target) return;
        _timer = Timer(moveDelay, () => _move(target));
    }
  }

  /// Lets go. Returns the tile to stack onto, if one was offered; otherwise
  /// moves to the tile under the finger when that had not happened yet.
  String? drop() {
    final stack = _stackTarget;
    final target = _target;
    if (stack == null && target != null && _movedOnto != target) _move(target);
    cancel();
    return stack;
  }

  /// Forgets the drag without acting on it.
  void cancel() {
    _timer?.cancel();
    _target = null;
    _zone = null;
    _movedOnto = null;
    _stackTarget = null;
  }

  void _move(String target) {
    _movedOnto = target;
    onMove(target);
  }

  void _offerStack(String? target) {
    if (_stackTarget == target) return;
    _stackTarget = target;
    onStackOffer();
  }
}
