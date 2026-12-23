import 'package:flutter/material.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/wake_pattern.dart';
import 'package:intl/intl.dart';

const _day = 24 * 60;

/// When the user usually wakes on each weekday: a dot for the typical time
/// and a bar for the middle half of mornings, on one shared clock.
class SleepWakePatternCard extends StatelessWidget {
  const SleepWakePatternCard({
    super.key,
    required this.pattern,
    required this.today,
  });

  /// Monday first, as [wakeByWeekday] gives it.
  final List<WeekdayWake> pattern;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final known = [
      for (final d in pattern)
        if (d.typical != null) d,
    ];
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
    );

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'WAKE TIME BY WEEKDAY',
            style: theme.textTheme.labelSmall?.copyWith(
              color: hx.secondary,
              letterSpacing: 1.2,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 10),
          if (known.isEmpty)
            Text(
              'Shows up once a few weeks of sleep with wake times are '
              'imported from your health app.',
              style: muted,
            )
          else
            ..._chart(context, known, muted),
        ],
      ),
    );
  }

  List<Widget> _chart(
    BuildContext context,
    List<WeekdayWake> known,
    TextStyle? muted,
  ) {
    final theme = Theme.of(context);
    final tomorrow = today.addDays(1).weekday;
    final next = pattern[tomorrow - 1];
    final name = DateFormat('EEEE').format(today.addDays(1));

    // Minutes either side of one reference, so an axis across midnight works.
    final reference = known.first.typical!;
    int offset(int minutes) =>
        (minutes - reference + _day ~/ 2) % _day - _day ~/ 2;
    var low = known
        .map((d) => offset(d.early!))
        .reduce((a, b) => a < b ? a : b);
    var high = known
        .map((d) => offset(d.late!))
        .reduce((a, b) => a > b ? a : b);
    low -= 30;
    high += 30;
    if (high - low < 120) {
      final extra = (120 - (high - low)) ~/ 2;
      low -= extra;
      high += extra;
    }
    double position(int minutes) => (offset(minutes) - low) / (high - low);
    String clock(int minutes) => TimeOfDay(
      hour: minutes % _day ~/ 60,
      minute: minutes % 60,
    ).format(context);

    return [
      Text(
        next.typical == null
            ? 'Not enough ${name}s yet to say when you wake tomorrow.'
            : 'Tomorrow is $name: you usually wake around '
                  '${clock(next.typical!)}.',
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 14),
      for (final d in pattern)
        _Row(
          label: DateFormat('EEE').format(DateTime(2024, 1, d.weekday)),
          highlighted: d.weekday == tomorrow,
          time: d.typical == null ? '—' : clock(d.typical!),
          from: d.early == null ? null : position(d.early!),
          dot: d.typical == null ? null : position(d.typical!),
          to: d.late == null ? null : position(d.late!),
        ),
      const SizedBox(height: 10),
      Text(
        'Last 6 months. The dot is your typical time and half of your '
        'mornings fall inside the bar. A day needs '
        '$wakePatternMinNights nights.',
        style: muted,
      ),
    ];
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.highlighted,
    required this.time,
    this.from,
    this.dot,
    this.to,
  });

  final String label, time;
  final bool highlighted;

  /// Positions along the track, 0 to 1.
  final double? from, dot, to;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final style = theme.textTheme.labelMedium?.copyWith(
      color: highlighted ? hx.onSurface : hx.onSurfaceVariant,
      fontWeight: highlighted ? FontWeight.w800 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(width: 40, child: Text(label, style: style)),
          Expanded(
            child: SizedBox(
              height: 12,
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = box.maxWidth;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 5.5,
                        height: 1,
                        child: ColoredBox(
                          color:
                              context.hxTrack ??
                              hx.outlineVariant.withValues(alpha: 0.4),
                        ),
                      ),
                      if (dot != null) ...[
                        Positioned(
                          left: from! * width,
                          width: (to! - from!) * width,
                          top: 2,
                          height: 8,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: hx.primary.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        Positioned(
                          left: dot! * width - 5,
                          top: 1,
                          width: 10,
                          height: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: hx.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
          SizedBox(
            width: 70,
            child: Text(time, textAlign: TextAlign.end, style: style),
          ),
        ],
      ),
    );
  }
}
