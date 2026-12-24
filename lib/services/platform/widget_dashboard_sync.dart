import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart' show localDayProvider;
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/domain/calendar_day_summary.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/health/domain/cycle_adjuster.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/presentation/widgets/macro_chart.dart';
import 'package:herculex/features/physique/application/goal_target_provider.dart';
import 'package:herculex/features/recovery/application/recovery_providers.dart';
import 'package:herculex/features/recovery/domain/training_suggestion.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/steps/application/steps_providers.dart';
import 'package:herculex/features/supplements/application/supplement_providers.dart';
import 'package:herculex/features/supplements/domain/supplement.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/services/platform/widget_sync_service.dart';
import 'package:intl/intl.dart';

// Feeds the training, body and habit home-screen widgets (design "2a") from
// the same providers as their dashboard cards. Each controller rebuilds when
// its sources change and pushes a display-ready payload; WidgetSyncService
// drops payloads that haven't changed.

final _widgetSyncProvider = Provider<WidgetSyncService>(
  (ref) => WidgetSyncService(),
);

/// Watches every 2a widget controller; watched once from the app root.
final widgetDashboardSyncControllerProvider = Provider<void>((ref) {
  ref.watch(_planSync);
  ref.watch(_weekSync);
  ref.watch(_bodyweightSync);
  ref.watch(_streakSync);
  ref.watch(_prsSync);
  ref.watch(_volumeSync);
  ref.watch(_nextFocusSync);
  ref.watch(_supplementsSync);
  ref.watch(_miniWorkoutSync);
  ref.watch(_intakeSync);
  ref.watch(_cycleSync);
  ref.watch(_sleepSync);
  ref.watch(_stepsSync);
});

int _localEpochDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

final _sleepSync = Provider<void>((ref) {
  final sleepAsync = ref.watch(todaySleepProvider);
  if (!sleepAsync.hasValue) {
    return;
  }
  final record = sleepAsync.value;
  if (record == null) {
    ref.read(_widgetSyncProvider).syncWidgetData('sleep', null);
    return;
  }
  final now = ref.watch(clockProvider).now();
  final target = ref.watch(sleepTargetHoursProvider);
  final hoursFormat = NumberFormat('0.##');
  ref.read(_widgetSyncProvider).syncWidgetData('sleep', {
    'epochDay': _localEpochDay(now),
    'value': NumberFormat('0.0').format(record.totalHours),
    'unit': 'h / ${hoursFormat.format(target)} h',
    'description':
        '${NumberFormat('0.0').format(record.totalHours)} hours of ${hoursFormat.format(target)} hour goal',
  });
});

final _stepsSync = Provider<void>((ref) {
  final stepsAsync = ref.watch(todayStepsProvider);
  if (!stepsAsync.hasValue) {
    return;
  }
  final record = stepsAsync.value;
  if (record == null) {
    ref.read(_widgetSyncProvider).syncWidgetData('steps', null);
    return;
  }
  final now = ref.watch(clockProvider).now();
  final countFormat = NumberFormat.decimalPattern();
  ref.read(_widgetSyncProvider).syncWidgetData('steps', {
    'epochDay': _localEpochDay(now),
    'value': countFormat.format(record.stepCount),
    'unit': 'of ${NumberFormat.compact().format(record.goal)}',
    'description':
        '${countFormat.format(record.stepCount)} steps of ${countFormat.format(record.goal)} goal',
  });
});

String _categoryLabel(MuscleCategory c) => switch (c) {
  MuscleCategory.push => 'Push',
  MuscleCategory.pull => 'Pull',
  MuscleCategory.legs => 'Legs',
  MuscleCategory.core => 'Core',
};

/// The split a program day trains, guessed from its name ("Leg Day",
/// "Push A"), so its readiness can be badged. Null when the name says nothing.
MuscleCategory? _categoryForDay(String name) {
  final n = name.toLowerCase();
  if (n.contains('leg') || n.contains('lower')) {
    return MuscleCategory.legs;
  }
  if (n.contains('push')) {
    return MuscleCategory.push;
  }
  if (n.contains('pull')) {
    return MuscleCategory.pull;
  }
  if (n.contains('core') || n.contains('abs')) {
    return MuscleCategory.core;
  }
  return null;
}

final _planSync = Provider<void>((ref) {
  final async = ref.watch(todaysScheduledWorkoutProvider);
  if (!async.hasValue) {
    return;
  }
  final workout = async.value;
  final suggestion = ref
      .watch(nextWorkoutTrainingSuggestionProvider)
      .valueOrNull;

  final Map<String, Object?> data;
  if (workout == null) {
    // A skipped workout is not a workout: say so instead of offering it.
    final todaySummary = ref
        .watch(weekCalendarSummaryProvider(ref.watch(localDayProvider)))
        .valueOrNull
        ?.where((d) => d.isToday)
        .firstOrNull;
    data = {
      'state': 'none',
      'title': 'Rest day',
      'subtitle': todaySummary?.isSkipped ?? false
          ? 'Workout skipped'
          : 'No workout scheduled',
      'badge': null,
      'button': 'Open workouts',
    };
  } else {
    final name = workout.title;
    final count = workout.exerciseCount;
    final exercises = '$count ${count == 1 ? 'exercise' : 'exercises'}';
    final category = _categoryForDay(name);
    final readiness = category == null
        ? null
        : suggestion?.allCategoryScores[category];
    data = workout.isDone
        ? {
            'state': 'done',
            'title': name,
            'subtitle': 'Completed today',
            'badge': null,
            'button': 'View workouts',
          }
        : workout.isInProgress
        ? {
            'state': 'active',
            'title': name,
            'subtitle': '$exercises · in progress',
            'badge': null,
            'button': 'Resume workout',
          }
        : {
            'state': 'ready',
            'title': name,
            'subtitle': '$exercises planned',
            'badge': readiness == null || readiness <= 0
                ? null
                : '${_categoryLabel(category!)} ${readiness.round()}% ready',
            'button': 'Start $name',
          };
  }
  ref.read(_widgetSyncProvider).syncWidgetData('plan', data);
});

final _weekSync = Provider<void>((ref) {
  // The local day, so the widget moves on at midnight on its own.
  final today = ref.watch(localDayProvider);
  final days = ref.watch(weekCalendarSummaryProvider(today)).valueOrNull;
  if (days == null) {
    return;
  }
  const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  ref.read(_widgetSyncProvider).syncWidgetData('week', {
    'days': [
      for (final d in days)
        {
          'label': labels[d.date.weekday - 1],
          'day': d.date.day,
          'today': d.isToday,
          'done': d.mark == CalendarDayMark.done,
          // Only a session still to train counts as planned — a skipped one
          // used to keep the day marked as a workout day.
          'scheduled': d.mark == CalendarDayMark.planned,
          'skipped': d.mark == CalendarDayMark.skipped,
        },
    ],
  });
});

final _bodyweightSync = Provider<void>((ref) {
  final history = ref.watch(bodyweightHistoryProvider).valueOrNull;
  if (history == null) {
    return;
  }
  final fmt = ref.watch(weightFormatProvider);
  final targetKg = ref.watch(goalTargetProvider).targetKg;
  if (history.isEmpty) {
    ref.read(_widgetSyncProvider).syncWidgetData('bodyweight', null);
    return;
  }
  final latest = history.last;
  final date = DateTime.tryParse(latest.dateIso);
  final recent = history.length > 8
      ? history.sublist(history.length - 8)
      : history;
  ref.read(_widgetSyncProvider).syncWidgetData('bodyweight', {
    'value': fmt.formatValue(latest.value),
    'unit': date == null
        ? fmt.suffix
        : '${fmt.suffix} · ${DateFormat.MMMd().format(date)}',
    // Shape only: series and target stay in kg so they share one scale.
    'series': [for (final r in recent) r.value],
    'target': targetKg,
  });
});

final _streakSync = Provider<void>((ref) {
  final workouts = ref.watch(workoutStreakProvider);
  final logging = ref.watch(nutritionStreakProvider);
  final sync = ref.read(_widgetSyncProvider);
  sync.syncWidgetData('streak_workouts', {
    'current': workouts.current,
    'unit': workouts.current == 1 ? 'week' : 'weeks',
    'activeToday': workouts.activeToday,
  });
  sync.syncWidgetData('streak_logging', {
    'current': logging.current,
    'unit': logging.current == 1 ? 'day' : 'days',
    'activeToday': logging.activeToday,
  });
});

final _prsSync = Provider<void>((ref) {
  final prs = ref.watch(topOneRmsProvider).valueOrNull;
  if (prs == null) {
    return;
  }
  final fmt = ref.watch(weightFormatProvider);
  ref.read(_widgetSyncProvider).syncWidgetData('prs', {
    'unit': fmt.suffix,
    'items': [
      for (final pr in prs.take(3))
        {
          'name': pr.exerciseName,
          'value': fmt.formatValue(pr.estimatedOneRmKg, decimals: 0),
        },
    ],
  });
});

final _volumeSync = Provider<void>((ref) {
  final volume = ref.watch(weeklyMuscleVolumeProvider).valueOrNull;
  if (volume == null) {
    return;
  }
  ref.read(_widgetSyncProvider).syncWidgetData('volume', {
    'sets': volume.totalSets,
  });
});

final _nextFocusSync = Provider<void>((ref) {
  final s = ref.watch(nextWorkoutTrainingSuggestionProvider).valueOrNull;
  if (s == null) {
    return;
  }
  // No logged training yet: every category scores 0, so there's no focus.
  final hasData = s.allCategoryScores.values.any((v) => v > 0);
  ref.read(_widgetSyncProvider).syncWidgetData('next_focus', {
    'category': hasData ? _categoryLabel(s.bestCategory) : null,
    'fresh': s.readyMuscles.length,
  });
});

final _supplementsSync = Provider<void>((ref) {
  final state = ref.watch(supplementDayStateProvider).valueOrNull;
  if (state == null) {
    return;
  }
  String detail(Supplement s) => switch (s.schedule) {
    SupplementSchedule.time => s.timeHHMM ?? '',
    SupplementSchedule.postWorkout => 'Post-wo',
    SupplementSchedule.none => s.doseLabel ?? '',
  };
  ref.read(_widgetSyncProvider).syncWidgetData('supplements', {
    'taken': state.takenCount,
    'total': state.totalCount,
    'items': [
      for (final s in state.supplements.take(6))
        {'name': s.name, 'detail': detail(s), 'taken': state.isTaken(s.id)},
    ],
  });
});

final _miniWorkoutSync = Provider<void>((ref) {
  final today = ref.watch(microWorkoutsTodayProvider).valueOrNull;
  if (today == null) {
    return;
  }
  if (today.isEmpty) {
    ref.read(_widgetSyncProvider).syncWidgetData('mini', null);
    return;
  }
  // The next one still to do; once all are done, the first shows "Done".
  final next = today.where((m) => !m.doneForToday).firstOrNull ?? today.first;
  ref.read(_widgetSyncProvider).syncWidgetData('mini', {
    'id': '${next.microWorkout.id}',
    'name': next.microWorkout.name,
    'done': next.completedToday,
    'total': next.microWorkout.timesPerDay,
  });
});

final _intakeSync = Provider<void>((ref) {
  final history = ref.watch(nutritionHistoryProvider).valueOrNull;
  if (history == null) {
    return;
  }
  final avg = ref.watch(averageWeeklyCaloriesProvider);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final targets =
      ref.watch(effectiveTargetsProvider(today)).valueOrNull ??
      ref.watch(baselineTargetsProvider);
  ref.read(_widgetSyncProvider).syncWidgetData('intake', {
    'value': avg == null
        ? null
        : NumberFormat.decimalPattern().format(avg.round()),
    'unit': 'kcal/day',
    // Same 7 days as the dashboard's trend preview, oldest first.
    'series': [
      for (var i = 6; i >= 0; i--)
        macroValueForTotals(
          history[DateFormat('yyyy-MM-dd').format(today.addDays(-i))] ??
              DailyTotals.empty,
          'kcal',
        ),
    ],
    'target': targets?.kcal,
  });
});

final _cycleSync = Provider<void>((ref) {
  final settings = ref.watch(cycleSettingsStreamProvider);
  if (!settings.hasValue) {
    return;
  }
  if (settings.value == null) {
    ref.read(_widgetSyncProvider).syncWidgetData('cycle', null);
    return;
  }
  final a = ref.watch(cycleAdjustmentProvider).valueOrNull;
  if (a == null) {
    return;
  }
  // Same phase colours as CycleFocusCard.
  final Color color = switch (a.phase) {
    // fixed-colour-start: cycle phase identity, read by the widget
    CyclePhase.menstrual => Colors.redAccent,
    CyclePhase.follicular => Colors.orangeAccent,
    CyclePhase.ovulatory => Colors.purpleAccent,
    // fixed-colour-end
    CyclePhase.luteal => AppColors.primary,
  };
  final pct = ((a.volumeFactor - 1) * 100).round();
  final tip = a.trainingRecommendation;
  final firstSentence = tip.contains('. ')
      ? '${tip.substring(0, tip.indexOf('. '))}.'
      : tip;
  ref.read(_widgetSyncProvider).syncWidgetData('cycle', {
    'phase': a.phase.id,
    'title': a.phase.title.replaceAll(' Phase', ''),
    'badge': a.isManualOverride ? 'OVERRIDE' : 'DAY ${a.dayOfCycle + 1}',
    'tip': firstSentence,
    'footer': pct > 0
        ? '+$pct% volume'
        : pct < 0
        ? '−${-pct}% volume'
        : a.phase.subtitle,
    'color': color.toARGB32(),
  });
});
