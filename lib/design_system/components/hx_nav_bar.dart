import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:herculex/design_system/components/hx_glass.dart';
import 'package:herculex/design_system/components/hx_layout_scope.dart';
import 'package:herculex/design_system/components/hx_nav_lens.dart';
import 'package:herculex/design_system/components/hx_quick_add_button.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

part 'hx_nav_bar/_sage_pill.part.dart';

/// The app's single global bottom navigation: five destinations in one
/// frosted pill, plus a separate quick-add button riding outside it on the
/// right.
///
/// Replaces `widgets/floating_nav_bar.dart`. The selection is a lens: a flat
/// filled circle at rest, no coloured shadow, no halo pulse. Press and drag
/// along the bar and it swells into a glass blob that follows the finger;
/// let go and the destination under it opens. It also follows the page
/// swipe when the shell passes [pagePosition]. Glass reads as frosted, not
/// glowing, and that rule extends to the quick-add button too: it is its own
/// tinted glass, not a solid fill, and its accent color is deliberately
/// distinct from both the neutral bar glass and the primary selection fill.
class HxNavBar extends StatefulWidget {
  const HxNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.quickAddOpen,
    required this.onQuickAddTap,
    this.pagePosition,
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

  /// A destination was tapped, or the lens was released over one other than
  /// [currentIndex]. Tapping the current one reports too: the shell scrolls
  /// its tab to the top on a second tap.
  final ValueChanged<int> onTap;
  final bool quickAddOpen;
  final VoidCallback onQuickAddTap;

  /// The page view's fractional position, in destinations. When given, the
  /// lens rides it, so swiping the content slides the lens along.
  final ValueListenable<double>? pagePosition;

  static const _barHeight = 60.0;

  /// Space between the glass edge and the first/last slot.
  static const _trackInset = HxSpace.x2;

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
  State<HxNavBar> createState() => _HxNavBarState();
}

class _HxNavBarState extends State<HxNavBar> with TickerProviderStateMixin {
  static final _count = HxNavBar.destinations.length;

  /// Follows the page position or the finger; a spring, so it can overshoot.
  static final _restSpring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 260,
    ratio: 0.8,
  );
  static final _dragSpring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 620,
    ratio: 0.9,
  );

  // Created in initState, not lazily: the Sage pill never reads them, and a
  // lazy controller first created in dispose() looks up a dead context.
  late final AnimationController _lens;
  late final AnimationController _grab;

  double? _finger;
  int _hapticIndex = -1;

  /// The destination a release chose, held until the pages catch up so the
  /// lens does not slide back to the old tab while they do.
  int? _settling;

  double get _restTarget {
    final settling = _settling;
    if (settling != null) return settling.toDouble();
    return (widget.pagePosition?.value ?? widget.currentIndex.toDouble()).clamp(
      0.0,
      _count - 1.0,
    );
  }

  @override
  void initState() {
    super.initState();
    _lens = AnimationController.unbounded(vsync: this, value: _restTarget);
    _grab = AnimationController(vsync: this, duration: HxMotion.base);
    widget.pagePosition?.addListener(_onPage);
  }

  @override
  void didUpdateWidget(HxNavBar old) {
    super.didUpdateWidget(old);
    if (old.pagePosition != widget.pagePosition) {
      old.pagePosition?.removeListener(_onPage);
      widget.pagePosition?.addListener(_onPage);
    }
    final settling = _settling;
    if (settling != null &&
        widget.currentIndex == settling &&
        (widget.pagePosition == null ||
            (widget.pagePosition!.value - settling).abs() < 0.02)) {
      _settling = null;
    }
    if (old.currentIndex != widget.currentIndex) _retarget();
  }

  @override
  void dispose() {
    widget.pagePosition?.removeListener(_onPage);
    _lens.dispose();
    _grab.dispose();
    super.dispose();
  }

  void _onPage() {
    final settling = _settling;
    if (settling != null &&
        widget.currentIndex == settling &&
        (widget.pagePosition!.value - settling).abs() < 0.02) {
      _settling = null;
    }
    if (_finger == null) _retarget();
  }

  void _retarget({bool dragging = false}) {
    final target = _finger ?? _restTarget;
    if (HxMotion.isReduced(context)) {
      _lens.stop();
      _lens.value = target;
      return;
    }
    _lens.animateWith(
      SpringSimulation(
        dragging ? _dragSpring : _restSpring,
        _lens.value,
        target,
        _lens.velocity,
      ),
    );
  }

  // ── The drag ──────────────────────────────────────────────────────────

  void _onDragStart(DragStartDetails d, double width) {
    _settling = null;
    _grabTo(d.localPosition.dx, width);
    if (!HxMotion.isReduced(context)) _grab.forward();
  }

  void _onDragUpdate(DragUpdateDetails d, double width) =>
      _grabTo(d.localPosition.dx, width);

  void _grabTo(double dx, double width) {
    _finger = HxNavLensMath.slotAt(
      dx,
      width: width,
      count: _count,
      inset: HxNavBar._trackInset,
    );
    final index = _finger!.round();
    if (index != _hapticIndex) {
      // A tick for every destination the lens crosses, not for the first.
      if (_hapticIndex != -1) Haptics.selection();
      _hapticIndex = index;
    }
    _retarget(dragging: true);
  }

  void _onDragEnd(DragEndDetails d, double width) {
    final slot = (width - HxNavBar._trackInset * 2) / _count;
    final velocity = slot <= 0 ? 0.0 : d.velocity.pixelsPerSecond.dx / slot;
    final index = HxNavLensMath.snap(_finger ?? _lens.value, velocity, _count);
    _release(index);
  }

  void _release(int index) {
    _finger = null;
    _hapticIndex = -1;
    _grab.reverse();
    if (index == widget.currentIndex) {
      _settling = null;
      _retarget();
      return;
    }
    _settling = index;
    _retarget();
    widget.onTap(index);
    // If the shell refused the change the lens must not stay on the wrong
    // destination: once the frame has gone through, give up the hold.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _settling != index) return;
      if (widget.currentIndex != index) {
        _settling = null;
        _retarget();
      }
    });
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final glass = context.hxLook.useGlass;
    final height = glass ? HxNavBar._barHeight : _SageNavPill.height;
    return Padding(
      padding: EdgeInsets.only(
        left: HxSpace.x4,
        right: HxSpace.x4,
        top: HxSpace.x4,
        bottom: bottomInset > 0 ? bottomInset + HxSpace.x2 : HxSpace.x4,
      ),
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: glass
                  ? _bar(context)
                  : _SageNavPill(
                      currentIndex: widget.currentIndex,
                      onTap: widget.onTap,
                    ),
            ),
            const SizedBox(width: HxSpace.x3),
            HxQuickAddButton(
              open: widget.quickAddOpen,
              onTap: widget.onQuickAddTap,
              size: height,
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(BuildContext context) {
    final hx = context.hx;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final slotWidth = (width - HxNavBar._trackInset * 2) / _count;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) => _onDragStart(d, width),
          onHorizontalDragUpdate: (d) => _onDragUpdate(d, width),
          onHorizontalDragEnd: (d) => _onDragEnd(d, width),
          onHorizontalDragCancel: () => _release(widget.currentIndex),
          child: AnimatedBuilder(
            animation: Listenable.merge([_lens, _grab]),
            builder: (context, _) {
              // A spring never lands exactly; at rest the lens sits on its
              // destination, not 0.0001 short of it.
              final raw = _lens.value.clamp(0.0, _count - 1.0);
              final pos = (raw - raw.roundToDouble()).abs() < 0.003
                  ? raw.roundToDouble()
                  : raw;
              final shown = pos.round().clamp(0, _count - 1);
              final lo = pos.floor().clamp(0, _count - 1);
              final hi = pos.ceil().clamp(0, _count - 1);
              final fill = Color.lerp(
                HxNavBar.selectionColors(hx, lo).fill,
                HxNavBar.selectionColors(hx, hi).fill,
                pos - lo,
              )!;
              final reduced = HxMotion.isReduced(context);
              final lens = HxNavLens(
                fill: fill,
                grab: reduced ? 0 : Curves.easeOut.transform(_grab.value),
                stretch: reduced
                    ? 0
                    : HxNavLensMath.stretchFor(_lens.velocity) * _grab.value,
              );
              final size = lens.size;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: HxGlass(
                      borderRadius: HxRadius.pillAll,
                      fill: HxGlass.frostedFill(hx),
                      borderColor: HxGlass.frostedBorder(hx),
                      padding: EdgeInsets.zero,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Positioned(
                    left:
                        HxNavBar._trackInset +
                        slotWidth * pos +
                        (slotWidth - size.width) / 2,
                    top: (HxNavBar._barHeight - size.height) / 2,
                    child: IgnorePointer(child: lens),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: HxNavBar._trackInset,
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < _count; i++)
                          Expanded(
                            child: _NavItem(
                              icon: HxNavBar.destinations[i].icon,
                              label: HxNavBar.destinations[i].label,
                              selectedColor: HxNavBar.selectionColors(
                                hx,
                                i,
                              ).icon,
                              selected: shown == i,
                              onTap: () => widget.onTap(i),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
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
