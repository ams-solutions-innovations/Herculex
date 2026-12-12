import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/domain/food_free_window.dart';
import 'package:intl/intl.dart';

/// What the meal times say about one fast, as rows for its detail sheet: the
/// last meal before, the first after, how long that was without food and what
/// was eaten during the fast.
class FoodFreeWindowRows extends ConsumerWidget {
  const FoodFreeWindowRows({super.key, required this.fast});

  final FastSpan fast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = ref.watch(foodFreeWindowProvider(fast)).valueOrNull;
    if (window == null) return const SizedBox.shrink();
    String stamp(DateTime t) =>
        '${DateFormat('d MMM').format(t)} ${formatClockTime(context, t)}';
    final without = window.withoutFood;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Row(
          icon: Icons.restaurant_outlined,
          title: 'Last meal before',
          value: window.lastMealBefore == null
              ? 'None logged'
              : stamp(window.lastMealBefore!),
        ),
        _Row(
          icon: Icons.restaurant_menu_outlined,
          title: 'First meal after',
          value: window.firstMealAfter == null
              ? 'None logged'
              : stamp(window.firstMealAfter!),
        ),
        if (without != null)
          _Row(
            icon: Icons.hourglass_bottom_rounded,
            title: 'Without food',
            value: foodFreeText(without, atLeast: window.isLowerBound),
          ),
        if (window.mealsDuringFast > 0)
          _Row(
            icon: Icons.fastfood_outlined,
            title: 'Eaten during the fast',
            value: window.mealsDuringFast == 1
                ? '1 meal'
                : '${window.mealsDuringFast} meals',
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Only meals with an eating time count.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.value});

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(value),
  );
}

/// "23 h 15 min", "23 h" or "40 min"; "At least …" when the stretch is only a
/// lower bound.
String foodFreeText(Duration d, {bool atLeast = false}) {
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  final text = hours == 0
      ? '$minutes min'
      : minutes == 0
      ? '$hours h'
      : '$hours h $minutes min';
  return atLeast ? 'At least $text' : text;
}
