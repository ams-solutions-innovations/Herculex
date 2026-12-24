import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/domain/food_free_window.dart';

/// Sits next to the Started / Ended times of a finished fast. When meals were
/// logged during it, says so in plain words and offers to end the fast at the
/// first one: the usual reason a fast's end time is wrong.
class FastEatenNotice extends ConsumerWidget {
  const FastEatenNotice({
    super.key,
    required this.fast,
    required this.onEndAtFirstMeal,
  });

  final FastSpan fast;

  /// Called with the first meal's time when the user accepts.
  final ValueChanged<DateTime>? onEndAtFirstMeal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = ref.watch(foodFreeWindowProvider(fast)).valueOrNull;
    final first = window?.firstMealInFast;
    if (window == null || first == null || window.mealsDuringFast == 0) {
      return const SizedBox.shrink();
    }
    final hx = context.hx;
    final meals = window.mealsDuringFast == 1
        ? '1 meal'
        : '${window.mealsDuringFast} meals';
    final time = formatClockTime(context, first);

    return Container(
      margin: const EdgeInsets.only(top: HxSpace.x2, bottom: HxSpace.x2),
      padding: const EdgeInsets.all(HxSpace.x3),
      decoration: BoxDecoration(
        color: hx.warning.withValues(alpha: 0.12),
        borderRadius: HxRadius.mdAll,
        border: Border.all(color: hx.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'You ate during this fast: $meals, the first at $time.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: HxSpace.x2),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: onEndAtFirstMeal == null
                  ? null
                  : () => onEndAtFirstMeal!(first),
              child: Text('End the fast at the first meal ($time)'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Solid red circle with an icon that stays readable on it: black on the
/// bright red of the dark themes, white on the deeper red of the light ones.
class FastDeleteButton extends StatelessWidget {
  const FastDeleteButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  /// Whichever of white and black has the higher contrast on [background]:
  /// 0.179 is the luminance where the two contrast ratios are equal.
  // fixed-colour-start: picked by the contrast of the fill itself
  static Color iconOn(Color background) =>
      background.computeLuminance() > 0.179 ? Colors.black : Colors.white;
  // fixed-colour-end

  @override
  Widget build(BuildContext context) {
    final red = context.hx.danger;
    return IconButton.filled(
      tooltip: 'Delete fast',
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: red,
        foregroundColor: iconOn(red),
        disabledBackgroundColor: red.withValues(alpha: 0.35),
      ),
      icon: const Icon(Icons.delete_outline),
    );
  }
}
