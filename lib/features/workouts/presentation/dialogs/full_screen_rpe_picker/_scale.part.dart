part of '../full_screen_rpe_picker.dart';

/// Gradient effort track with a thumb. Dragging or tapping anywhere on it
/// snaps to the nearest scale step.
class _RpeScale extends StatelessWidget {
  const _RpeScale({
    required this.options,
    required this.index,
    required this.onPick,
  });

  final List<RpeOption> options;
  final int index;
  final void Function(double dx, double width) onPick;

  // fixed-colour-start: effort scale gradient
  static const _track = [
    Color(0xFF94A3B8),
    Color(0xFF06B6D4),
    Color(0xFF22C55E),
    Color(0xFFEAB308),
    Color(0xFFF97316),
    Color(0xFFEF4444),
  ];
  // fixed-colour-end

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final steps = options.length - 1;
    final fraction = index / steps;
    final selected = options[index];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => onPick(d.localPosition.dx, width),
              onHorizontalDragStart: (d) => onPick(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) => onPick(d.localPosition.dx, width),
              child: SizedBox(
                height: 56,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 22,
                      height: 12,
                      child: Opacity(
                        opacity: 0.35,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            gradient: const LinearGradient(colors: _track),
                          ),
                        ),
                      ),
                    ),
                    // The filled part shows the same gradient, cut at the
                    // thumb, so the colour under the thumb is the answer's.
                    Positioned(
                      left: 0,
                      top: 22,
                      height: 12,
                      width: width * fraction,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: OverflowBox(
                          alignment: Alignment.centerLeft,
                          minWidth: width,
                          maxWidth: width,
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: _track),
                            ),
                            child: SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                    for (var i = 0; i <= steps; i++)
                      Positioned(
                        left: width * i / steps - 2,
                        top: 26,
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: hx.background.withValues(alpha: 0.7),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 150),
                      curve: Curves.easeOut,
                      left: width * fraction - 18,
                      top: 10,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          // fixed-colour: slider knob
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: context.hxInk(selected.color),
                            width: 6,
                          ),
                          boxShadow: [
                            BoxShadow(
                              // fixed-colour: knob shadow
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 20,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 18,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i <= steps; i++)
                    Positioned(
                      left: width * i / steps - 16,
                      width: 32,
                      child: Text(
                        options[i].label,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontFamily: Theme.of(
                            context,
                          ).textTheme.displaySmall?.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: i == index
                              ? context.hxInk(options[i].color)
                              : hx.tertiary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
