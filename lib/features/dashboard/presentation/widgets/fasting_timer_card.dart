import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/domain/fasting_plan.dart';
import 'package:herculex/features/fasting/presentation/end_fast_dialog.dart';
import 'package:herculex/features/fasting/presentation/widgets/fasting_stage_icon.dart';
import 'package:intl/intl.dart';

class FastingTimerWidget extends ConsumerWidget {
  const FastingTimerWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final activeAsync = ref.watch(activeFastingSessionProvider);
    // Domain color-coding (UI-rework P1): fasting reads teal everywhere so the
    // section is recognisable at a glance.
    final accent = context.hx.domainFasting;
    final sand = context.hxBlock(HxBlock.sand);
    final ink = context.hxInk(accent, tint: 0.18, on: sand);
    final onAccent = context.hxSwap(Colors.white, (hx) => hx.onPrimary);
    final surface = context.hxFlat(
      BoxDecoration(
        color: sand,
        gradient: sand != null
            ? null
            : LinearGradient(
                colors: [
                  accent.withValues(alpha: context.hx.isDark ? 0.16 : 0.12),
                  context.hx.surfaceContainerLowest,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        borderRadius: BorderRadius.circular(28),
        border: sand != null
            ? null
            : Border.all(color: accent.withValues(alpha: 0.3)),
      ),
    );
    final mark = cardMark(
      context,
      HxDoodleId.coffee,
      Icon(Icons.timelapse, color: accent, size: 20),
    );

    return activeAsync.when(
      data: (active) {
        if (active != null) {
          final isQuickFast = isQuickFastTarget(active.targetSeconds);
          final tickerAsync = ref.watch(fastingTimerTickerProvider);
          final elapsed = tickerAsync.valueOrNull ?? Duration.zero;
          final target = Duration(seconds: active.targetSeconds);
          final remaining = target - elapsed;
          final isOverTarget = !isQuickFast && remaining.isNegative;
          final currentStage = ref.watch(currentFastingStageProvider);

          final progress = isQuickFast || target.inSeconds == 0
              ? null
              : (elapsed.inSeconds / target.inSeconds).clamp(0.0, 1.0);

          final startedStr = formatClockTime(context, active.startedAt);
          final targetEndStr = formatClockTime(
            context,
            active.startedAt.add(target),
          );

          String durationString(Duration duration) {
            final hours = duration.inHours.abs().toString().padLeft(2, '0');
            final minutes = (duration.inMinutes.abs() % 60).toString().padLeft(
              2,
              '0',
            );
            final seconds = (duration.inSeconds.abs() % 60).toString().padLeft(
              2,
              '0',
            );
            return "$hours:$minutes:$seconds";
          }

          return InkWell(
            onTap: () => context.push(AppRoutes.fasting),
            borderRadius: BorderRadius.circular(28),
            child: Container(
              padding: const EdgeInsets.all(32),
              decoration: surface,
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      mark,
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isQuickFast
                                ? "QUICK FAST"
                                : isOverTarget
                                ? "FASTING COMPLETE"
                                : "INTERMITTENT FASTING",
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: ink,
                              letterSpacing: 1.2,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 160,
                        height: 160,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 8,
                          backgroundColor:
                              context.hxTrack ?? AppColors.surfaceVariant,
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                        ),
                      ),
                      Column(
                        children: [
                          Text(
                            durationString(
                              isOverTarget || isQuickFast ? elapsed : remaining,
                            ),
                            style: theme.textTheme.displayLarge?.copyWith(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            isOverTarget || isQuickFast
                                ? "ELAPSED"
                                : "REMAINING",
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.secondary,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (currentStage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(
                          alpha: context.hx.isDark ? 0.18 : 0.12,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            getFastingStageIcon(currentStage.icon),
                            size: 14,
                            color: accent,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              "${currentStage.hour}h: ${currentStage.stageName}",
                              style: TextStyle(
                                color: ink,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "STARTED",
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.secondary,
                              fontSize: 10,
                            ),
                          ),
                          Text(
                            startedStr,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            isQuickFast ? "TARGET" : "TARGET END",
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.secondary,
                              fontSize: 10,
                            ),
                          ),
                          Text(
                            isQuickFast ? "None" : targetEndStr,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // End Fast reachable from the home screen (UI-rework P0).
                  InkWell(
                    onTap: () => confirmEndFast(context, ref),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.stop_circle_outlined,
                            color: onAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "END FAST",
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: onAccent,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        } else {
          final nextFast = ref.watch(nextScheduledFastProvider);

          return InkWell(
            onTap: () => context.push(AppRoutes.fasting),
            borderRadius: BorderRadius.circular(28),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: surface,
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      mark,
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            nextFast != null
                                ? "SCHEDULED FASTING"
                                : "INTERMITTENT FASTING",
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: ink,
                              letterSpacing: 1.2,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (nextFast != null) ...[
                    Builder(
                      builder: (context) {
                        final now = DateTime.now();
                        final isToday =
                            nextFast.nextOccurrence.year == now.year &&
                            nextFast.nextOccurrence.month == now.month &&
                            nextFast.nextOccurrence.day == now.day;
                        final isTomorrow =
                            nextFast.nextOccurrence.year == now.year &&
                            nextFast.nextOccurrence.month == now.month &&
                            nextFast.nextOccurrence.day == now.day + 1;
                        final timeStr = formatClockTime(
                          context,
                          nextFast.nextOccurrence,
                        );
                        final dayLabel = isToday
                            ? 'Today at'
                            : (isTomorrow
                                  ? 'Tomorrow at'
                                  : DateFormat(
                                      "EEEE 'at'",
                                    ).format(nextFast.nextOccurrence));
                        final hrsUntil = nextFast.timeUntil.inHours;
                        final minsUntil = nextFast.timeUntil.inMinutes % 60;
                        final untilStr = hrsUntil > 0
                            ? '${hrsUntil}h ${minsUntil}m'
                            : '${minsUntil}m';

                        return Column(
                          children: [
                            Text(
                              "Next fast: $dayLabel $timeStr",
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: 19,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                "${nextFast.planLabel} · Starts in $untilStr",
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: ink,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              "Schedule is active and will remind you when your fast begins.",
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.secondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        );
                      },
                    ),
                  ] else ...[
                    Text(
                      "No Active Fast",
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Track your fasting windows to align nutrition, metabolic health, and muscle recovery.",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.secondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 20),
                  InkWell(
                    onTap: () => context.push(AppRoutes.fasting),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        nextFast != null ? "START FAST NOW" : "START FASTING",
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: onAccent,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      },
      loading: () => const GlassContainer(
        padding: EdgeInsets.all(32),
        child: SizedBox(
          height: 160,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (err, stack) => GlassContainer(
        padding: const EdgeInsets.all(32),
        child: SizedBox(height: 160, child: Center(child: HxLoadError(err))),
      ),
    );
  }
}
