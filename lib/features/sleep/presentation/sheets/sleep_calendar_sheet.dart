import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_calendar.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_week_strip.dart';
import 'package:intl/intl.dart';

/// A month of nights as a heat map: each day is coloured by how it compared
/// with the sleep goal. Tap a day to open that night.
class SleepCalendarSheet extends ConsumerStatefulWidget {
  const SleepCalendarSheet({
    super.key,
    required this.selected,
    required this.latest,
  });

  /// Nights this far back are loaded for the map.
  static const historyDays = 400;

  final DateTime selected;
  final DateTime latest;

  /// Opens the sheet; resolves to the night picked, or null.
  static Future<DateTime?> show(
    BuildContext context, {
    required DateTime selected,
    required DateTime latest,
  }) => HxSheet.show<DateTime>(
    context,
    builder: (context) =>
        SleepCalendarSheet(selected: selected, latest: latest),
  );

  @override
  ConsumerState<SleepCalendarSheet> createState() => _SleepCalendarSheetState();
}

class _SleepCalendarSheetState extends ConsumerState<SleepCalendarSheet> {
  late DateTime _month = DateTime(widget.selected.year, widget.selected.month);

  bool get _canGoForward => DateTime(
    _month.year,
    _month.month + 1,
  ).isBefore(DateTime(widget.latest.year, widget.latest.month + 1));

  void _move(int months) {
    Haptics.selection();
    setState(() => _month = DateTime(_month.year, _month.month + months));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final goal = ref.watch(sleepTargetHoursProvider);
    final records = {
      for (final r
          in ref
                  .watch(sleepHistoryProvider(SleepCalendarSheet.historyDays))
                  .valueOrNull ??
              const [])
        r.dateIso: r,
    };
    final firstWeekday = ref.watch(firstWeekdayProvider);
    final weeks = monthGridOf(_month, firstWeekday: firstWeekday);
    var counted = 0;
    var total = 0.0;
    for (final week in weeks) {
      for (final day in week) {
        final r = day == null ? null : records[dateIso(day)];
        if (r != null) {
          counted++;
          total += r.totalHours;
        }
      }
    }

    return HxSheet(
      initialSize: 0.7,
      title: 'Sleep calendar',
      subtitle: counted == 0
          ? 'No nights recorded this month.'
          : '$counted nights · average ${(total / counted).toStringAsFixed(1)} h',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                key: const ValueKey('sleep-calendar-previous'),
                icon: const Icon(Icons.chevron_left_rounded),
                tooltip: 'Previous month',
                onPressed: () => _move(-1),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM y').format(_month),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('sleep-calendar-next'),
                icon: const Icon(Icons.chevron_right_rounded),
                tooltip: 'Next month',
                onPressed: _canGoForward ? () => _move(1) : null,
              ),
            ],
          ),
          const SizedBox(height: HxSpace.x2),
          Row(
            children: [
              for (final label in weekdayLettersFrom(firstWeekday))
                Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: hx.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: HxSpace.x1),
          for (final week in weeks)
            Row(
              children: [
                for (final day in week)
                  Expanded(
                    child: day == null
                        ? const SizedBox(height: 48)
                        : _MonthCell(
                            day: day,
                            isSelected:
                                dateIso(day) == dateIso(widget.selected),
                            enabled: !day.isAfter(widget.latest),
                            hours: records[dateIso(day)]?.totalHours,
                            goalHours: goal,
                            onTap: () {
                              Haptics.selection();
                              Navigator.of(context).pop(day);
                            },
                          ),
                  ),
              ],
            ),
          const SizedBox(height: HxSpace.x4),
          Wrap(
            spacing: HxSpace.x3,
            runSpacing: HxSpace.x2,
            children: [
              for (final heat in SleepHeat.values.reversed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: sleepHeatColor(context, heat),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(heat.label, style: theme.textTheme.labelSmall),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.day,
    required this.isSelected,
    required this.enabled,
    required this.hours,
    required this.goalHours,
    required this.onTap,
  });

  final DateTime day;
  final bool isSelected;
  final bool enabled;
  final double? hours;
  final double goalHours;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final h = hours;
    final color = h == null
        ? null
        : sleepHeatColor(context, SleepHeat.of(h, goalHours));
    return Semantics(
      button: true,
      enabled: enabled,
      selected: isSelected,
      excludeSemantics: true,
      label:
          '${DateFormat('EEEE, MMMM d').format(day)}, '
          '${h == null ? 'no sleep recorded' : '${h.toStringAsFixed(1)} hours'}',
      child: InkWell(
        key: ValueKey('sleep-calendar-${dateIso(day)}'),
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 44,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: color?.withValues(alpha: 0.28),
            border: Border.all(
              color: isSelected ? hx.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Opacity(
            opacity: enabled ? 1 : 0.3,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                if (h != null)
                  Text(
                    h.toStringAsFixed(1),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9,
                      color: hx.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
