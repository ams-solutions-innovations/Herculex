// lib/features/sleep/presentation/views/sleep_tracking_view.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart' show clockProvider;
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/presentation/health_reconnect_card.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/settings/application/first_weekday_provider.dart';
import 'package:herculex/features/sleep/application/night_vitals_access_provider.dart';
import 'package:herculex/features/sleep/application/sleep_apply_to_workout.dart';
import 'package:herculex/features/sleep/application/sleep_check_in_scheduling.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_outlook_scheduling.dart';
import 'package:herculex/features/sleep/application/sleep_page_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/metric_deviation.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';
import 'package:herculex/features/sleep/domain/intelligence/research_notes.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_insight_composer.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_trial.dart';
import 'package:herculex/features/sleep/domain/night_heart_rate.dart';
import 'package:herculex/features/sleep/domain/night_notes.dart';
import 'package:herculex/features/sleep/domain/night_picture.dart';
import 'package:herculex/features/sleep/domain/night_scrub.dart';
import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';
import 'package:herculex/features/sleep/domain/sleep_day.dart';
import 'package:herculex/features/sleep/domain/sleep_night_header.dart';
import 'package:herculex/features/sleep/domain/sleep_record.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_verdict.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/sheets/manual_sleep_entry_sheet.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_calendar_sheet.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_goal_sheet.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_layout_sheet.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_training_sheet.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_trial_sheet.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_why_sheet.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_apply_to_workout.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_bedtime_chart.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_card_block.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_check_in_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_coach_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_debt_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_evening_tags_row.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_gradient_trend_chart.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_hrv_trend_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_insights_section.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_lifting_correlation_chart.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_metric_bars_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_night_bars_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_patterns_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_rhythm_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_stage_tiles.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_summary_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_timeline_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_week_strip.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_today_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_tonight_outlook_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_training_meter_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_vitals_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_wake_alarm_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_wake_pattern_card.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_week_average_card.dart';
import 'package:herculex/services/platform/alarm_service.dart';
import 'package:intl/intl.dart';

part 'sleep_tracking_view/_chrome.part.dart';
part 'sleep_tracking_view/_night.part.dart';
part 'sleep_tracking_view/_last_night_cards.part.dart';
part 'sleep_tracking_view/_body_cards.part.dart';
part 'sleep_tracking_view/_week_cards.part.dart';
part 'sleep_tracking_view/_affects_cards.part.dart';

/// Last night, tonight, what the body did, the week and what affects sleep, in cards
/// the user can reorder and hide.
class SleepTrackingView extends ConsumerStatefulWidget {
  const SleepTrackingView({super.key, this.active = true});

  /// PageView may build an adjacent tab before the person actually visits it.
  final bool active;

  @override
  ConsumerState<SleepTrackingView> createState() => _SleepTrackingViewState();
}

class _SleepTrackingViewState extends ConsumerState<SleepTrackingView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  // Presentation only. The outlook can already be ready at 15:00.
  static const _tonightFromHour = 18;
  Timer? _switchTimer;
  bool _tonightFirst = false;

  /// The person chose a section by swiping or tapping an arrow. The 18:00
  /// switch never overrides that while the page stays open.
  bool _choseSection = false;
  bool _isSyncing = false;
  int _visit = 0;
  // Tonight changes the leading section without changing the wake date.
  (String, bool)? _introPlayedFor;

  @override
  void didUpdateWidget(SleepTrackingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _visit++;
      _introPlayedFor = null;
    }
  }

  // Slivers can unmount and later recreate the same card without rebuilding
  // this list. Only the first mount after a switch claims the animation.
  bool _takeIntro((String, bool) selection) {
    if (!widget.active || _introPlayedFor == selection) return false;
    // An outgoing cross-fade child can remount during the transition.
    final selected = ref.read(selectedSleepDateProvider);
    final tonight =
        _tonightFirst && _sameDay(selected, ref.read(sleepDayProvider).date);
    if (selection != (dateIso(selected), tonight)) return false;
    _introPlayedFor = selection;
    return true;
  }

  double _horizontalDragDistance = 0;

  /// Brings the next day's cards in from the side it was swiped from.
  late final AnimationController _daySlide = AnimationController(
    vsync: this,
    duration: HxMotion.slow,
    value: 1,
  );

  /// -1 when the cards come in from the left (an earlier day), 1 from the
  /// right.
  double _slideFrom = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _followSleepDate(ref.read(sleepDayProvider).date);
    // A report built in the morning has no outlook; once it is past 15:00 the
    // page reads it again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final day = ref.read(sleepDayProvider);
      final today = sleepIntelligenceProvider(dateIso(day.date));
      if (day.isEvening &&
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
    _switchTimer?.cancel();
    _daySlide.dispose();
    super.dispose();
  }

  // At 00:30 the sleep date is still yesterday, so its 18:00 has passed.
  // A new wake date (including an early wake) starts on Last night again.
  void _followSleepDate(DateTime date, {bool resuming = false}) {
    _switchTimer?.cancel();
    final switchAt = DateTime(
      date.year,
      date.month,
      date.day,
      _tonightFromHour,
    );
    final remaining = switchAt.difference(ref.read(clockProvider).now());
    if (remaining <= Duration.zero) {
      _tonightFirst = true;
      return;
    }
    if (!resuming) {
      _tonightFirst = false;
      _choseSection = false;
    }
    _switchTimer = Timer(remaining, () {
      if (!mounted || _choseSection || _tonightFirst) return;
      _showTonight(true, byPerson: false);
    });
  }

  /// Tonight's outlook only exists from 15:00, and nothing re-reads the report
  /// as the clock passes it: coming back to the page reads it again (D32).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_switchTimer?.isActive ?? false) {
        setState(
          () =>
              _followSleepDate(ref.read(sleepDayProvider).date, resuming: true),
        );
      }
      ref.invalidate(sleepIntelligenceProvider);
      // Access may have been granted in the Health app's own settings.
      ref.invalidate(nightVitalsAccessProvider);
    }
  }

  void _showDate(DateTime date) {
    _choseSection = true;
    ref.read(selectedSleepDateProvider.notifier).state = date;
  }

  void _slideTo(DateTime? from, DateTime to) {
    if (from == null || _sameDay(from, to)) return;
    // A night with no record has no card to claim its intro.
    _introPlayedFor = null;
    _slide(forward: to.isAfter(from));
  }

  void _slide({required bool forward}) {
    _slideFrom = forward ? 1 : -1;
    if (HxMotion.isReduced(context)) {
      _daySlide.value = 1;
    } else {
      _daySlide.forward(from: 0);
    }
  }

  void _showTonight(bool tonight, {bool byPerson = true}) {
    setState(() {
      // The other section's ring may have stayed below the sliver cache.
      _introPlayedFor = null;
      _tonightFirst = tonight;
      if (byPerson) _choseSection = true;
    });
    _slide(forward: tonight);
  }

  void _backToLastNight() {
    _tonightFirst = false;
    _showDate(ref.read(sleepDayProvider).date);
  }

  /// Opens [day] from the strip or the calendar. The newest night is the
  /// sleep day itself, which also puts the page back on its opening card.
  void _selectNight(_Night night, DateTime day) {
    if (_sameDay(day, night.date)) return;
    if (night.isDay(day)) {
      _backToLastNight();
    } else {
      _showDate(day);
    }
  }

  Future<void> _openCalendar(_Night night) async {
    final picked = await SleepCalendarSheet.show(
      context,
      selected: night.date,
      latest: night.sleepDay.date,
    );
    if (picked == null || !mounted) return;
    _selectNight(night, picked);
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
    ref.listen(sleepDayProvider.select((day) => day.date), (_, date) {
      _followSleepDate(date);
    });
    ref.listen<DateTime>(selectedSleepDateProvider, _slideTo);
    final night = _readNight(ref);
    final layout = ref.watch(sleepLayoutProvider);

    final tonightFirst = night.isToday && _tonightFirst;

    void previous() {
      if (tonightFirst) {
        _showTonight(false);
      } else {
        _showDate(night.date.addDays(-1));
      }
    }

    void next() {
      if (!night.isToday) {
        final date = night.date.addDays(1);
        if (night.isDay(date)) {
          _backToLastNight();
        } else {
          _showDate(date);
        }
      } else if (!tonightFirst) {
        _showTonight(true);
      }
    }

    final navigator = _DateNavigator(
      date: night.date,
      isToday: night.isToday,
      tonightFirst: tonightFirst,
      onPrevious: previous,
      onNext: tonightFirst ? null : next,
      onOpenCalendar: () => _openCalendar(night),
    );
    final week = SleepWeekStrip(
      selected: night.date,
      latest: night.sleepDay.date,
      recordsByDay: night.recordsByDay,
      goalHours: ref.watch(sleepTargetHoursProvider),
      onSelect: (day) => _selectNight(night, day),
      firstWeekday: ref.watch(firstWeekdayProvider),
    );

    final children = <Widget>[
      if (context.hxLook.tintedCards)
        // One block: the date stays put and the week slides inside it.
        _DateBlock(
          navigator: navigator,
          week: ClipRect(
            child: _DaySlide(
              animation: _daySlide,
              from: _slideFrom,
              child: week,
            ),
          ),
        )
      else ...[
        navigator,
        const SizedBox(height: HxSpace.x2),
        week,
      ],
      const SizedBox(height: HxSpace.x4),
      SleepCheckInCard(
        night: night.iso,
        ask: night.isToday,
        showAnswer: true,
        score:
            night.record?.dateIso == night.iso &&
                night.record?.isManual == false
            ? night.score
            : null,
      ),
      const HealthReconnectCard(),
    ];

    final groups = [
      if (tonightFirst) SleepCardGroup.tonight,
      for (final group in SleepCardGroup.values)
        if (!tonightFirst || group != SleepCardGroup.tonight) group,
    ];
    for (final group in groups) {
      final tonight = group == SleepCardGroup.tonight;
      if (tonight && !night.isToday) continue;
      final cards = <Widget>[
        if (tonight)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => context.push(AppRoutes.sleepWindDown),
              child: const Text('Wind down'),
            ),
          ),
        for (final card in layout.visibleIn(group))
          if (_card(card, night, layout) case final widget?)
            _onTile(sleepCardBlock(card), widget),
        if (tonight)
          if (_wakeAlarm(night) case final alarm?)
            _onTile(HxBlock.sleep, alarm),
      ];
      if (cards.isEmpty) continue;
      final earlierNight = group == SleepCardGroup.lastNight && !night.isToday;
      final lead = night.isToday && group == groups.first;
      final label = earlierNight ? 'That night' : group.label;
      children.add(
        lead
            ? _SectionSwitch(section: group, child: _GroupTitle(label))
            : _GroupTitle(label),
      );
      for (final card in cards) {
        children
          ..add(
            lead && card == cards.first
                ? _SectionSwitch(section: group, child: card)
                : card,
          )
          ..add(const SizedBox(height: HxSpace.x4));
      }
      children.add(const SizedBox(height: HxSpace.x2));
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) {
        _horizontalDragDistance += details.primaryDelta ?? 0;
      },
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (_horizontalDragDistance > 50 || velocity > 200) {
          previous();
        } else if (_horizontalDragDistance < -50 || velocity < -200) {
          next();
        }
        _horizontalDragDistance = 0;
      },
      onHorizontalDragCancel: () {
        _horizontalDragDistance = 0;
      },
      child: HxScreenShell(
        title: 'Sleep & Recovery',
        pinnedBottom: night.isToday
            ? null
            : Padding(
                padding: EdgeInsets.only(bottom: HxNavBar.clearanceOf(context)),
                child: Center(
                  heightFactor: 1,
                  child: _HistoryPill(
                    date: night.date,
                    onToday: _backToLastNight,
                  ),
                ),
              ),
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
            onPressed: () => ManualSleepEntrySheet.show(
              context,
              initialRecord: night.record,
              dateIso: night.iso,
            ),
          ),
        ],
        children: [
          // The date stays put; the day under it slides.
          children.first,
          for (final child in children.skip(1))
            if (child is _SectionSwitch)
              child
            else
              _DaySlide(
                key: child.key,
                animation: _daySlide,
                from: _slideFrom,
                child: child,
              ),
          Center(
            child: OutlinedButton.icon(
              onPressed: () => SleepLayoutSheet.show(context),
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Adjust cards'),
            ),
          ),
          const SizedBox(height: HxSpace.x4),
          Text(
            "Herculex compares you with your own history. It's coaching, not "
            'a medical device.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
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

  /// [card] on its area's tile. The key moves to the wrapper, which is what
  /// the list and the day slide tell the cards apart by.
  Widget _onTile(HxBlock block, Widget card) =>
      HxTint(key: card.key, block: block, child: card);

  // The layout switch hides only the outlook. The two actions work without it.
  Widget? _wakeAlarm(_Night night) {
    final kind = ref.watch(alarmKindProvider).valueOrNull;
    if (kind == null || kind == AlarmKind.none) return null;
    // Keep an unsaved pick across same-night swipes, never across wake dates.
    return Column(
      key: ValueKey('wake-${night.iso}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (night.sleepDay.isMorning)
          Padding(
            padding: const EdgeInsets.only(bottom: HxSpace.x2),
            child: Text(
              'Wake times count from now and can fall later today.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.hx.onSurfaceVariant,
              ),
            ),
          ),
        SleepWakeAlarmCard(kind: kind),
      ],
    );
  }

  Widget? _outlook(_Night night) {
    final outlook = night.report?.outlook;
    if (outlook == null || !SleepTonightOutlookCard.hasContent(outlook)) {
      return null;
    }
    return SleepTonightOutlookCard(
      outlook: outlook,
      use24h: night.use24h,
      onTry: night.canTry ? _tryPattern : null,
    );
  }

  /// The card for [card], or null when this night has nothing to put in it.
  Widget? _card(SleepCard card, _Night night, SleepCardLayout layout) =>
      switch (card.group) {
        SleepCardGroup.lastNight => _lastNightCard(card, night, layout),
        SleepCardGroup.tonight => _outlook(night),
        SleepCardGroup.body => _bodyCard(card, night),
        SleepCardGroup.week => _weekCard(card, night),
        SleepCardGroup.affects => _affectsCard(card, night, layout),
      };
}
