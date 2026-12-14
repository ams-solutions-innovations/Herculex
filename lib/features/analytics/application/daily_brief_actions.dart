/// What the buttons on Insights change: the plan, after the user confirmed
/// the list, and tonight's reminder.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/clock_text.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/domain/day_swap_planner.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';

final dailyBriefActionsProvider = Provider<DailyBriefActions>(
  DailyBriefActions.new,
);

class DailyBriefActions {
  DailyBriefActions(this._ref);

  final Ref _ref;

  /// Moves every session in [plan], or none: false when the schedule changed
  /// since the list was shown.
  Future<bool> applySwap(DaySwapPlan plan) async {
    final today = _ref.read(clockProvider).now().dateOnly;
    final moved = await _ref
        .read(programsRepositoryProvider)
        .applyUpperDaySwap(plan, today: today);
    if (!moved) return false;
    _ref.read(swappedTodayProvider.notifier).state = today;
    if (_ref.read(calendarSyncEnabledProvider)) {
      for (final m in plan.moves) {
        unawaited(
          _ref
              .read(calendarServiceProvider)
              .syncWorkoutNow(
                m.id,
                targetCalendarId: _ref.read(selectedCalendarIdProvider),
              ),
        );
      }
    }
    return true;
  }

  /// Asks for notification permission if needed and sets tonight's reminder.
  Future<bool> setBedtimeReminder(RemindBedtime action) async {
    await WorkoutNotificationService.instance.ensurePermission();
    final bedBy = clockText(
      action.bedBy,
      use24h: _ref.read(use24HourClockProvider),
    );
    final set = await _ref
        .read(bedtimeReminderSchedulerProvider)
        .schedule(at: action.at, body: 'Bed by $bedBy tonight.');
    _ref.invalidate(bedtimeReminderSetProvider);
    return set;
  }
}
