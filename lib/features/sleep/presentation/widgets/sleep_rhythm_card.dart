import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_rhythm.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// How regular the user's sleep timing is: one number, the spread of bedtime
/// and wake time, and how weekends differ from weekdays.
class SleepRhythmCard extends StatelessWidget {
  const SleepRhythmCard({
    super.key,
    required this.rhythm,
    required this.use24h,
  });

  final SleepRhythm rhythm;
  final bool use24h;

  String _clock(int minute) =>
      clockText(DateTime(2000, 1, 1, 0, minute), use24h: use24h);

  String get _weekend {
    final later = rhythm.weekendLaterMin;
    if (later == null) return 'Weekends: needs more nights.';
    final minutes = (later.abs() / 5).round() * 5;
    if (later.abs() < 15) {
      return 'Weekends: you sleep at about the same time as on weekdays.';
    }
    return 'Weekends: you sleep about $minutes min '
        '${later > 0 ? 'later' : 'earlier'} than on weekdays.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
    );
    final bedSpread = rhythm.bedtimeSdMin;
    final wakeSpread = rhythm.wakeSdMin;
    final weekday = rhythm.weekdayBedtimeMinute;
    final weekend = rhythm.weekendBedtimeMinute;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SleepSectionTitle(
            'REGULARITY',
            trailing: rhythm.sri == null
                ? null
                : Text('${rhythm.sri!.round()} of 100', style: muted),
          ),
          const SizedBox(height: 8),
          Text(
            bedSpread == null
                ? 'Needs a week of nights'
                : 'Bedtime varies ±${bedSpread.round()} min',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (wakeSpread != null)
            Text(
              'Wake-up varies ±${wakeSpread.round()} min over two weeks.',
              style: muted,
            ),
          if (weekday != null && weekend != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _Split(
                    label: 'Before work days',
                    value: _clock(weekday),
                  ),
                ),
                Expanded(
                  child: _Split(
                    label: 'Before days off',
                    value: _clock(weekend),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Text(_weekend, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _Split extends StatelessWidget {
  const _Split({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.hx.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}
