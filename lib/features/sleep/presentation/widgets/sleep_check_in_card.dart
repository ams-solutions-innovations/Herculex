import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_tint.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_check_in_sheet.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_check_in_result.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_mood_face.dart';

/// The dashboard asks once. Sleep also shows the answer on rated nights.
class SleepCheckInCard extends ConsumerWidget {
  const SleepCheckInCard({
    super.key,
    required this.night,
    this.gapBelow = HxSpace.x4,
    this.ask = true,
    this.showAnswer = false,
    this.score,
  });

  /// The `dateIso` the night is filed under.
  final String night;

  /// Space under the card, only while it shows.
  final double gapBelow;
  final bool ask;
  final bool showAnswer;
  final SleepRecoveryScore? score;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(sleepCheckInForDayProvider(night)).valueOrNull;
    if (day == null) return const SizedBox.shrink();
    final answer = day.checkIn;
    if (answer != null && showAnswer) {
      return Padding(
        padding: EdgeInsets.only(bottom: gapBelow),
        child: HxTint(
          block: HxBlock.sand,
          child: GlassContainer(
            padding: const EdgeInsets.all(HxSpace.x4),
            child: SleepCheckInSummary(
              answer: answer,
              score: score,
              onEdit: () =>
                  SleepCheckInSheet.show(context, night: night, editing: true),
            ),
          ),
        ),
      );
    }
    if (!ask || answer != null || day.skipped) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final hx = context.hx;

    return Padding(
      padding: EdgeInsets.only(bottom: gapBelow),
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => SleepCheckInSheet.show(context, night: night),
          child: HxTint(
            block: HxBlock.sand,
            child: GlassContainer(
              padding: const EdgeInsets.all(HxSpace.x4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'How did you sleep?',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Tap to rate',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: hx.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final mood in const [
                    SleepMood.poor,
                    SleepMood.okay,
                    SleepMood.great,
                  ])
                    Padding(
                      padding: const EdgeInsets.only(left: HxSpace.x1),
                      child: SleepMoodFace(mood: mood, size: 26),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
