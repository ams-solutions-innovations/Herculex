import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Segmented visual indicators (e.g. `● ● ○`) showing completed rounds vs daily goal.
class MiniWorkoutSegmentedProgress extends StatelessWidget {
  const MiniWorkoutSegmentedProgress({
    super.key,
    required this.completed,
    required this.total,
    this.dotSize = 9.0,
    this.spacing = 6.0,
  });

  final int completed;
  final int total;
  final double dotSize;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final primaryColor = context.hxInk(hx.domainTraining);
    final successColor = context.hxSwap(
      const Color(0xFF10B981),
      (hx) => hx.success,
    );
    final count = total.clamp(1, 12);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < count; i++) ...[
          if (i > 0) SizedBox(width: spacing),
          _buildDot(
            context: context,
            isDone: i < completed,
            isCurrent: i == completed,
            primaryColor: primaryColor,
            successColor: successColor,
            outlineColor: hx.outlineVariant.withValues(alpha: 0.5),
            isAllDone: completed >= total,
          ),
        ],
      ],
    );
  }

  Widget _buildDot({
    required BuildContext context,
    required bool isDone,
    required bool isCurrent,
    required Color primaryColor,
    required Color successColor,
    required Color outlineColor,
    required bool isAllDone,
  }) {
    final activeColor = isAllDone ? successColor : primaryColor;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      width: isDone ? dotSize * 1.15 : dotSize,
      height: isDone ? dotSize * 1.15 : dotSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDone
            ? activeColor
            : (isCurrent
                  ? activeColor.withValues(alpha: 0.22)
                  : Colors.transparent),
        border: Border.all(
          color: isDone
              ? activeColor
              : (isCurrent
                    ? activeColor.withValues(alpha: 0.75)
                    : outlineColor),
          width: isDone ? 0 : 1.4,
        ),
        boxShadow: isDone
            ? [
                BoxShadow(
                  color: activeColor.withValues(alpha: 0.45),
                  blurRadius: 5,
                  spreadRadius: 0.5,
                ),
              ]
            : null,
      ),
      child: isDone && dotSize >= 12
          ? Center(
              child: Icon(
                Icons.check,
                size: 9,
                color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
              ),
            )
          : null,
    );
  }
}
