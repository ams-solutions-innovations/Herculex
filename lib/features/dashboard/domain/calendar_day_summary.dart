import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';

/// One scheduled session on a calendar day, with the name it is shown by.
class CalendarScheduleEntry {
  const CalendarScheduleEntry({
    required this.schedule,
    required this.title,
    this.icon,
  });

  final ScheduledWorkoutData schedule;

  /// The program day's slot label or name, or a one-off plan's name.
  final String title;
  final String? icon;

  int get id => schedule.id;
  String get status => schedule.status;
  bool get isSkipped => status == ScheduleStatus.skipped;
  bool get isDone => status == ScheduleStatus.done;
  bool get isInProgress => status == ScheduleStatus.inProgress;

  /// Still to be trained: planned, moved onto this day, or in progress.
  bool get isOpen => ScheduleStatus.isOpen(status);
}

/// What the workout calendar (the dashboard card and the "This Week" home
/// screen widget) shows for one day.
class CalendarDaySummary {
  CalendarDaySummary({
    required this.date,
    required this.dateIso,
    required this.isToday,
    required this.scheduled,
    required this.completedSessions,
  });

  final DateTime date;
  final String dateIso;
  final bool isToday;

  /// Every live scheduled session on the day, skipped ones included so the
  /// day can say it was skipped. Deleted rows and sessions of archived
  /// programs never get here.
  final List<CalendarScheduleEntry> scheduled;

  /// Sessions that were started — and finished — on this day.
  final List<WorkoutSessionData> completedSessions;

  /// Something was trained: a finished session that day, or a scheduled
  /// session marked done (possibly trained on another day).
  bool get hasCompleted =>
      completedSessions.isNotEmpty || scheduled.any((e) => e.isDone);

  /// A session is still waiting to be trained. Skipped sessions are not: a
  /// skipped workout must not leave the day looking like a training day.
  bool get hasOpen => scheduled.any((e) => e.isOpen);

  /// Something was scheduled, every session of it was skipped, and nothing
  /// was trained instead.
  bool get isSkipped =>
      scheduled.isNotEmpty &&
      scheduled.every((e) => e.isSkipped) &&
      completedSessions.isEmpty;

  /// Nothing scheduled and nothing trained.
  bool get isRestDay => scheduled.isEmpty && completedSessions.isEmpty;

  /// The dot under the day in the week strip.
  CalendarDayMark get mark {
    if (hasCompleted) return CalendarDayMark.done;
    if (hasOpen) return CalendarDayMark.planned;
    if (isSkipped) return CalendarDayMark.skipped;
    return CalendarDayMark.none;
  }
}

/// How a day is marked in a week strip, most important first.
enum CalendarDayMark { done, planned, skipped, none }
