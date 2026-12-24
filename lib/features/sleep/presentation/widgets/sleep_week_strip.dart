import 'package:flutter/material.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_calendar.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:intl/intl.dart';

/// The colour of a night on the heat map: how it compares with the goal.
Color sleepHeatColor(BuildContext context, SleepHeat heat) {
  final hx = context.hx;
  return switch (heat) {
    SleepHeat.short => hx.danger,
    SleepHeat.low => hx.warning,
    SleepHeat.near =>
      hx.blendsStatus
          ? Color.lerp(hx.warning, hx.success, 0.6)!
          : Color.alphaBlend(
              // Opaque: the month calendar replaces the alpha with its own.
              hx.success.withValues(alpha: 0.55),
              hx.surfaceContainerLowest,
            ),
    SleepHeat.met => hx.success,
  };
}

/// Seven nights, starting on the user's first weekday, each with a dot for how it compared with the
/// goal. Tap a night to open it; swipe the strip to move a week.
class SleepWeekStrip extends StatelessWidget {
  const SleepWeekStrip({
    super.key,
    required this.selected,
    required this.latest,
    required this.recordsByDay,
    required this.goalHours,
    required this.onSelect,
    this.firstWeekday = DateTime.monday,
  });

  final DateTime selected;

  /// The newest night that can be opened.
  final DateTime latest;
  final Map<String, SleepRecord> recordsByDay;
  final double goalHours;
  final ValueChanged<DateTime> onSelect;

  /// The day the week starts on (1 = Monday ... 7 = Sunday).
  final int firstWeekday;

  static bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _swipe(DragEndDetails details) {
    final v = details.primaryVelocity ?? 0;
    if (v.abs() < 200) return;
    final weeks = v < 0 ? 1 : -1;
    if (weeks > 0 && _same(selected, latest)) return;
    final target = shiftWeeks(selected, weeks, latest: latest);
    if (_same(target, selected)) return;
    Haptics.selection();
    onSelect(target);
  }

  @override
  Widget build(BuildContext context) {
    final days = weekDaysOf(selected, firstWeekday: firstWeekday);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: _swipe,
      child: Row(
        key: const ValueKey('sleep-week-strip'),
        children: [
          for (final day in days)
            Expanded(
              child: _DayCell(
                day: day,
                isSelected: _same(day, selected),
                enabled: !day.isAfter(latest),
                record: recordsByDay[dateIso(day)],
                goalHours: goalHours,
                onTap: () => onSelect(day),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.isSelected,
    required this.enabled,
    required this.record,
    required this.goalHours,
    required this.onTap,
  });

  final DateTime day;
  final bool isSelected;
  final bool enabled;
  final SleepRecord? record;
  final double goalHours;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final rec = record;
    final heat = rec == null ? null : SleepHeat.of(rec.totalHours, goalHours);
    final dot = heat == null ? null : sleepHeatColor(context, heat);
    final tile = context.hxBlock(HxBlock.sleep);
    final corner = BorderRadius.circular(tile == null ? 14 : 16);
    final weekday = DateFormat.E().format(day);
    final hours = rec == null
        ? 'no sleep recorded'
        : '${rec.totalHours.toStringAsFixed(1)} hours';
    return Semantics(
      button: true,
      enabled: enabled,
      selected: isSelected,
      label: '${DateFormat('EEEE, MMMM d').format(day)}, $hours',
      excludeSemantics: true,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: corner,
        child: AnimatedContainer(
          duration: HxMotion.scaled(context, HxMotion.fast),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: corner,
            color: isSelected ? tile ?? hx.surfaceVariant : null,
            border: Border.all(
              color: isSelected && tile == null
                  ? hx.primary
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Opacity(
            opacity: enabled ? 1 : 0.35,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  weekday.substring(0, 1),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${day.day}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  key: ValueKey('sleep-dot-${dateIso(day)}'),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dot,
                    border: dot == null
                        ? Border.all(color: hx.outlineVariant, width: 1.5)
                        : null,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  rec == null ? '–' : rec.totalHours.toStringAsFixed(1),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.onSurfaceVariant,
                    fontSize: 10,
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
