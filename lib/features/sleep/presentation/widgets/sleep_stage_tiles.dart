import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/robust_stats.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_ring.dart';

/// The night's four stage lengths, each against the user's own usual.
class SleepStageTiles extends StatelessWidget {
  const SleepStageTiles({
    super.key,
    required this.stages,
    this.usuals,
    this.wakeUps,
    this.onStageTap,
  });

  final SleepStageBreakdown stages;

  /// Null while still being read, and for a field with too few nights.
  final StageUsuals? usuals;

  /// How many times the user woke, when the stages recorded it.
  final int? wakeUps;

  /// Called with the stage of a tapped tile, so the ring can bring it forward.
  final ValueChanged<SleepStage>? onStageTap;

  /// How [minutes] sits against [usual], or null with nothing to compare.
  static String? against(double minutes, RobustBaseline? usual) {
    if (usual == null) return null;
    final range = usual.usualRange(
      madFloor: SleepIntelligenceParams.stageMadFloorMin,
    );
    if (minutes >= range.low && minutes <= range.high) return 'As usual';
    final diff = (minutes - usual.median).round();
    return '${formatSleepMinutes(diff.abs())} '
        '${diff > 0 ? 'more' : 'less'} than usual';
  }

  @override
  Widget build(BuildContext context) {
    final awakeNote = switch (wakeUps) {
      null => against(stages.awakeMinutes, usuals?.awake),
      0 => 'No wake-ups',
      1 => '1 wake-up',
      final n => '$n wake-ups',
    };
    Widget tile(SleepStage stage, double minutes, String? note) => Expanded(
      child: _Tile(
        stage: stage,
        minutes: minutes,
        note: note,
        onTap: onStageTap == null ? null : () => onStageTap!(stage),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tile(
              SleepStage.deep,
              stages.deepMinutes,
              against(stages.deepMinutes, usuals?.deep),
            ),
            const SizedBox(width: 10),
            tile(
              SleepStage.rem,
              stages.remMinutes,
              against(stages.remMinutes, usuals?.rem),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tile(
              SleepStage.light,
              stages.lightMinutes,
              against(stages.lightMinutes, usuals?.light),
            ),
            const SizedBox(width: 10),
            tile(SleepStage.awake, stages.awakeMinutes, awakeNote),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          "Stage times are your watch's estimate.",
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: context.hx.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.stage,
    required this.minutes,
    this.note,
    this.onTap,
  });

  final SleepStage stage;
  final double minutes;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return GlassContainer(
      padding: EdgeInsets.zero,
      borderRadius: HxRadius.lg,
      child: InkWell(
        onTap: onTap,
        borderRadius: HxRadius.lgAll,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: sleepStageColor(stage, HxSleepStages.of(context)),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    sleepStageName(stage),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hx.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                formatSleepMinutes(minutes.round()),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                note ?? ' ',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: hx.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
