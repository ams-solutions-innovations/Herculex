// lib/features/sleep/presentation/views/sleep_tracking_view.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/presentation/health_reconnect_card.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/sleep/application/night_vitals_access_provider.dart';
import 'package:herculex/features/sleep/application/sleep_check_in_scheduling.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_outlook_scheduling.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_trial.dart';
import 'package:herculex/features/sleep/presentation/sheets/manual_sleep_entry_sheet.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_goal_sheet.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_trial_sheet.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_check_in_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_coach_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_evening_tags_row.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_gradient_trend_chart.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_hero_gauge.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_hrv_trend_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_insights_section.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_lifting_correlation_chart.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_patterns_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_rhythm_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_stages_breakdown_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_tonight_outlook_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_vitals_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_wake_pattern_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_weightlifting_impact_card.dart';
import 'package:intl/intl.dart';

/// Main hub for sleep monitoring, recovery analytics, and resistance training adaptation.
class SleepTrackingView extends ConsumerStatefulWidget {
  const SleepTrackingView({super.key});

  @override
  ConsumerState<SleepTrackingView> createState() => _SleepTrackingViewState();
}

class _SleepTrackingViewState extends ConsumerState<SleepTrackingView>
    with WidgetsBindingObserver {
  bool _isSyncing = false;
  double _horizontalDragDistance = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A report built in the morning has no outlook; once it is past 15:00 the
    // page reads it again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final now = ref.read(clockProvider).now();
      final today = sleepIntelligenceProvider(_formatDateIso(now));
      if (now.hour >= SleepIntelligenceParams.outlookFromHour &&
          ref.exists(today) &&
          ref.read(today).hasValue &&
          ref.read(today).requireValue.outlook == null) {
        ref.invalidate(today);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Tonight's outlook only exists from 15:00, and nothing re-reads the report
  /// as the clock passes it: coming back to the page reads it again (D32).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(sleepIntelligenceProvider);
      // Access may have been granted in the Health app's own settings.
      ref.invalidate(nightVitalsAccessProvider);
    }
  }

  String _formatDateIso(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  void _goToPreviousDay() {
    final selectedDate = ref.read(selectedSleepDateProvider);
    ref.read(selectedSleepDateProvider.notifier).state = selectedDate.addDays(
      -1,
    );
  }

  void _goToNextDay() {
    final selectedDate = ref.read(selectedSleepDateProvider);
    final now = ref.read(clockProvider).now();
    if (!_isSameDay(selectedDate, now)) {
      ref.read(selectedSleepDateProvider.notifier).state = selectedDate.addDays(
        1,
      );
    }
  }

  Future<void> _syncHealthData() async {
    setState(() => _isSyncing = true);
    // Taken before the awaits: the page may be gone by the time they finish.
    final rescheduleOutlook = ref.read(sleepOutlookRescheduleProvider);
    final rescheduleCheckIn = ref.read(sleepCheckInRescheduleProvider);
    await ref.read(healthServiceProvider).runDailySync();
    unawaited(rescheduleOutlook());
    unawaited(rescheduleCheckIn());
    if (!mounted) return;
    setState(() => _isSyncing = false);
  }

  /// Asks, then starts a "try it for 10 nights" trial for [pattern].
  Future<void> _tryPattern(PersonalPattern pattern) async {
    // Taken before the awaits: the page may be gone by the time they finish.
    final notices = AppNotice.of(context);
    final controller = ref.read(sleepTrialProvider.notifier);
    if (!await SleepTrialSheet.show(context, pattern)) return;
    final trial = await controller.start(
      avoid: pattern.exposure,
      outcome: pattern.outcome,
    );
    if (trial == null) {
      notices.show('A trial is already running.', kind: AppNoticeKind.info);
    } else {
      notices.show(
        'Trial started: no ${pattern.exposure.phrase} for '
        '${trial.nights} nights.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clock = ref.watch(clockProvider);
    final now = clock.now();

    final selectedDate = ref.watch(selectedSleepDateProvider);
    final isToday = _isSameDay(selectedDate, now);

    final selectedRecordAsync = ref.watch(selectedSleepRecordProvider);
    final targetHours = ref.watch(sleepTargetHoursProvider);
    final historyAsync = ref.watch(sleepHistoryProvider(30));
    final correlationAsync = ref.watch(sleepLiftingCorrelationProvider);
    final wakePattern = ref.watch(wakePatternProvider).valueOrNull;

    final record = selectedRecordAsync.valueOrNull;
    final nightIso = _formatDateIso(selectedDate);
    final report = ref.watch(sleepIntelligenceProvider(nightIso)).valueOrNull;
    final use24h = ref.watch(use24HourClockProvider);
    // One trial at a time: nothing new is offered while one is running.
    final canTry =
        ref.watch(sleepTrialProgressProvider).valueOrNull?.result.status !=
        TrialStatus.running;

    // The score and the lifting suggestion both need a recorded night.
    final score = record == null ? null : ref.watch(sleepScoreProvider(record));
    final impact = record == null
        ? null
        : liftingImpactFor(
            record,
            goalHours: targetHours,
            sleepScore: score?.score,
          );

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) {
        _horizontalDragDistance += details.primaryDelta ?? 0;
      },
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (_horizontalDragDistance > 50 || velocity > 200) {
          _goToPreviousDay();
        } else if (_horizontalDragDistance < -50 || velocity < -200) {
          _goToNextDay();
        }
        _horizontalDragDistance = 0;
      },
      onHorizontalDragCancel: () {
        _horizontalDragDistance = 0;
      },
      child: HxScreenShell(
        title: 'Sleep & Recovery',
        // A tab has nothing to go back to.
        showBack: ModalRoute.of(context)?.canPop ?? false,
        actions: [
          IconButton(
            icon: _isSyncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
            tooltip: 'Sync wearable data',
            onPressed: _isSyncing ? null : _syncHealthData,
          ),
          IconButton(
            icon: const Icon(Icons.edit_calendar_rounded),
            tooltip: 'Log or edit sleep',
            onPressed: () {
              ManualSleepEntrySheet.show(
                context,
                initialRecord: record,
                dateIso: nightIso,
              );
            },
          ),
        ],
        children: [
          // ── Date navigation bar ──────────────────────────────────────────────
          _buildDateNavigator(theme, selectedDate, isToday, now),
          const SizedBox(height: 16),
          // Only today is asked about.
          if (isToday) SleepCheckInCard(night: nightIso),
          const HealthReconnectCard(),

          // ── Sleep Recovery Score Gauge ───────────────────────────────────────
          SleepHeroGauge(
            record: record,
            night: ref.watch(selectedNightBiometricsProvider).valueOrNull,
            score: score,
            targetHours: targetHours,
            freeDayAverageHours: report?.debt.freeDayAverageHours,
          ),
          const SizedBox(height: 24),

          // ── What the engine found ────────────────────────────────────────────
          if (report != null) ...[
            if (isToday &&
                report.outlook != null &&
                SleepTonightOutlookCard.hasContent(report.outlook!)) ...[
              SleepTonightOutlookCard(
                outlook: report.outlook!,
                use24h: use24h,
                onTry: canTry ? _tryPattern : null,
              ),
              const SizedBox(height: 24),
            ],
            SleepInsightsSection(insights: report.insights),
            if (report.insights.isNotEmpty) const SizedBox(height: 24),
            SleepEveningTagsRow(
              nightIso: nightIso,
              dayBefore: report.dayBefore,
              use24h: use24h,
            ),
            const SizedBox(height: 24),
            SleepVitalsSection(
              deviations: report.deviations,
              isLastNight: isToday,
            ),
            const SizedBox(height: 24),
            SleepHrvTrendCard(trend: report.hrv),
            const SizedBox(height: 24),
            SleepRhythmCard(
              rhythm: report.rhythm,
              debt: report.debt,
              use24h: use24h,
              onEditGoal: () => SleepGoalSheet.show(
                context,
                freeDayAverageHours: report.debt.freeDayAverageHours,
              ),
            ),
            const SizedBox(height: 24),
            SleepPatternsCard(
              patterns: report.patterns,
              insights: report.insights,
              onTry: canTry ? _tryPattern : null,
            ),
            const SizedBox(height: 24),
            if (SleepCoachCard.shouldShow(report)) ...[
              SleepCoachCard(
                report: report,
                nightIso: nightIso,
                needHours: targetHours,
              ),
              const SizedBox(height: 24),
            ],
          ],

          // ── What last night means for lifting ────────────────────────────────
          if (impact != null) ...[
            SleepWeightliftingImpactCard(impact: impact),
            const SizedBox(height: 24),
          ],

          // ── Sleep Stages & Physiological Cycles ──────────────────────────────
          SleepStagesBreakdownCard(record: record),
          const SizedBox(height: 24),

          // ── Animated Gradient Sleep Trend Chart ──────────────────────────────
          historyAsync.when(
            data: (history) => SleepGradientTrendChart(
              history: history,
              targetHours: targetHours,
            ),
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (e, _) => Center(child: Text('Error loading trend: $e')),
          ),
          const SizedBox(height: 24),

          if (wakePattern != null) ...[
            SleepWakePatternCard(pattern: wakePattern, today: now),
            const SizedBox(height: 24),
          ],

          // ── Empirical Sleep vs. Workout RPE Correlation Chart ────────────────
          correlationAsync.when(
            data: (correlation) =>
                SleepLiftingCorrelationChart(correlation: correlation),
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          Text(
            "Herculex compares you with your own history. It's coaching, not "
            'a medical device.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.hx.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          // The page scrolls on under the floating navigation bar.
          SizedBox(height: HxNavBar.clearanceOf(context)),
        ],
      ),
    );
  }

  Widget _buildDateNavigator(
    ThemeData theme,
    DateTime selectedDate,
    bool isToday,
    DateTime now,
  ) {
    final dateLabel = isToday
        ? 'Today, ${DateFormat('MMM d').format(selectedDate)}'
        : DateFormat('EEEE, MMM d').format(selectedDate);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            visualDensity: VisualDensity.compact,
            onPressed: _goToPreviousDay,
          ),
          Text(
            dateLabel,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            visualDensity: VisualDensity.compact,
            onPressed: isToday ? null : _goToNextDay,
          ),
        ],
      ),
    );
  }
}
