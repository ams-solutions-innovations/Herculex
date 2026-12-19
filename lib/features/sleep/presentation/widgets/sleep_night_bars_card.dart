import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';
import 'package:intl/intl.dart';

/// One night of the week; without a score it is a gap, and [why] says what is
/// known about it.
typedef SleepNightBar = ({DateTime day, int? score, String? why});

/// Below this score a night is drawn as rough.
const _okNight = 60;

const _barHeight = 90.0;

/// The score of each night of the week. A night without data is left empty,
/// never drawn as zero.
class SleepNightBarsCard extends StatelessWidget {
  const SleepNightBarsCard({
    super.key,
    required this.nights,
    required this.onOpen,
  });

  /// Oldest first.
  final List<SleepNightBar> nights;
  final ValueChanged<DateTime> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 10,
    );
    final reasons = {for (final n in nights) ?n.why};

    Color colorOf(int score) => score >= SleepScoreEngine.goodNightScore
        ? hx.success
        : score >= _okNight
        ? hx.domainRecovery
        : hx.warning;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('NIGHT BY NIGHT'),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, n) in nights.indexed)
                Expanded(
                  child: InkWell(
                    onTap: () => onOpen(n.day),
                    borderRadius: HxRadius.smAll,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(n.score?.toString() ?? '–', style: muted),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: _barHeight,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: n.score == null
                                ? Container(
                                    width: 18,
                                    height: 2,
                                    color: hx.outlineVariant,
                                  )
                                // Each night grows from the baseline, one
                                // after the other, oldest first.
                                : HxGrow(
                                    axis: Axis.vertical,
                                    delay: HxMotion.stagger * i,
                                    child: Container(
                                      width: 18,
                                      height:
                                          _barHeight *
                                          n.score!.clamp(0, 100) /
                                          100,
                                      decoration: BoxDecoration(
                                        color: colorOf(n.score!),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('E').format(n.day).substring(0, 2),
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (reasons.isNotEmpty) Text('– ${reasons.join(' ')}', style: muted),
          Text('Tap a night to open it.', style: muted),
        ],
      ),
    );
  }
}
