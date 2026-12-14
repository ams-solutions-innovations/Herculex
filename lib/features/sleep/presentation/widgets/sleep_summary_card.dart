import 'package:flutter/material.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';

/// Last night at a glance: the ring, and one line on what happened.
class SleepSummaryCard extends StatelessWidget {
  const SleepSummaryCard({
    super.key,
    required this.record,
    required this.picture,
    required this.score,
    required this.usualScore,
    required this.goalHours,
    required this.headline,
    required this.use24h,
    this.onWhy,
  });

  final SleepRecord record;
  final NightPicture picture;

  /// Null while the user's normal is being read.
  final SleepRecoveryScore? score;
  final int? usualScore;
  final double goalHours;

  /// The verdict's first line.
  final String headline;
  final bool use24h;

  /// Opens the reasons; only shown where no other card offers it.
  final VoidCallback? onWhy;

  String? get _pill {
    final s = score?.score;
    if (s == null) return null;
    final usual = usualScore;
    if (usual == null) return 'Score $s';
    final diff = s - usual;
    return diff == 0
        ? 'Score $s · your usual'
        : 'Score $s · ${diff > 0 ? '+' : ''}$diff vs usual';
  }

  /// Said when the ring cannot show the night in full.
  String? get _missing => switch (picture) {
    StagedNight() => null,
    TimedNight() => 'No sleep stages were recorded for this night.',
    UntimedNight() =>
      record.isManual
          ? 'Logged by hand, so there are no times to draw.'
          : 'No bedtime or wake time was recorded for this night.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
    );
    final times = switch (picture) {
      StagedNight(:final from, :final to) => (from, to),
      TimedNight(:final from, :final to) => (from, to),
      UntimedNight() => null,
    };
    final pill = _pill;
    final missing = _missing;

    return Column(
      children: [
        SleepRing(
          picture: picture,
          goalFraction: goalHours <= 0 ? 0 : record.totalHours / goalHours,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bedtime_rounded, color: hx.domainRecovery, size: 22),
              if (score case final s?)
                FittedBox(
                  child: Text(
                    s.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              Text(
                '${formatSleepDuration(record.totalHours)} asleep',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (pill != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: hx.domainRecovery.withValues(alpha: 0.15),
                    borderRadius: HxRadius.pillAll,
                  ),
                  child: FittedBox(
                    child: Text(
                      pill,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (times case (final from, final to))
          SizedBox(
            width: 260,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _Time(label: 'bedtime', time: from, use24h: use24h),
                _Time(label: 'wake', time: to, use24h: use24h),
              ],
            ),
          ),
        if (picture is StagedNight) ...[
          const SizedBox(height: 10),
          const _Legend(),
        ],
        if (missing != null) ...[
          const SizedBox(height: 8),
          Text(missing, style: muted, textAlign: TextAlign.center),
        ],
        const SizedBox(height: 14),
        Text(
          headline,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
        if (onWhy != null)
          TextButton(onPressed: onWhy, child: const Text('Why?')),
      ],
    );
  }
}

class _Time extends StatelessWidget {
  const _Time({required this.label, required this.time, required this.use24h});

  final String label;
  final DateTime time;
  final bool use24h;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          clockText(time, use24h: use24h),
          style: theme.textTheme.titleSmall?.copyWith(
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

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: context.hx.onSurfaceVariant,
      fontSize: 11,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      children: [
        for (final stage in const [
          SleepStage.deep,
          SleepStage.light,
          SleepStage.rem,
          SleepStage.awake,
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: sleepStageColor(stage),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(sleepStageName(stage), style: style),
            ],
          ),
      ],
    );
  }
}
