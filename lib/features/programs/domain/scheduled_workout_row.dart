import 'dart:convert';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/domain/periodization.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';

extension OwnWorkout on ScheduledWorkoutData {
  /// Put on this day by the member, from one of their templates and outside
  /// any block.
  bool get isOwnWorkout =>
      programId == null && programDayId == null && templateIdOverride != null;
}

/// One scheduled session with everything the UI needs to render it, resolved in
/// a single join rather than a query per row.
class ScheduledWorkoutRow {
  const ScheduledWorkoutRow({
    required this.schedule,
    required this.day,
    required this.week,
    required this.program,
    this.template,
    this.exerciseCount = 0,
  });

  final ScheduledWorkoutData schedule;
  final ProgramDayData? day;
  final ProgramWeekData? week;
  final ProgramData? program;

  /// The template this session will be built from — the schedule's one-off
  /// override if set, otherwise the program day's live link. Null means the
  /// day's inline [ProgramDayExercises] are used instead.
  final WorkoutTemplateData? template;

  /// Number of exercises the session will start with, from whichever source
  /// [template] resolves to.
  final int exerciseCount;

  int get id => schedule.id;
  String get dateIso => schedule.dateIso;
  DateTime get date => DateTime.parse(schedule.dateIso);
  String get status => schedule.status;
  int get orderIndex => schedule.orderIndex;

  /// The real session this occurrence started, set at start time (not
  /// completion) by `ScheduledWorkoutService.startScheduledWorkoutById` — so
  /// it is already populated for both `in_progress` and `done` rows.
  int? get completedSessionId => schedule.completedSessionId;

  /// Minutes since midnight this occurrence is scheduled to start, or null
  /// for "no particular time" (v28).
  int? get startTimeMinutes => schedule.startTimeMinutes;
  bool get hasStartTime => startTimeMinutes != null;

  /// The start as a 24-hour "07:30", or null when [hasStartTime] is false. The
  /// screens show it on the app's clock with `formatMinuteOfDay` instead.
  String? get startTimeLabel {
    final minutes = startTimeMinutes;
    if (minutes == null) return null;
    final hour = (minutes ~/ 60) % 24;
    final minute = minutes % 60;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  bool get isRestDay => day?.isRest ?? false;
  bool get isDone => schedule.status == ScheduleStatus.done;
  bool get isInProgress => schedule.status == ScheduleStatus.inProgress;
  bool get isSkipped => schedule.status == ScheduleStatus.skipped;
  bool get isMoved => schedule.status == ScheduleStatus.moved;

  /// True when this session was swapped for this occurrence only.
  bool get hasTemplateOverride => schedule.templateIdOverride != null;

  /// Whether the content comes from a template rather than inline exercises.
  bool get isTemplateBacked => template != null;

  bool get isEmpty => exerciseCount == 0;

  bool get isPlannedDeload =>
      program != null &&
      week != null &&
      Periodization.isPlannedDeload(
        model: PeriodizationModel.fromId(program!.periodizationModel),
        totalWeeks: program!.weeks,
        weekIndex: week!.weekIndex,
      );

  String get title {
    if (schedule.isOwnWorkout && template != null) return template!.name;
    final slot = day?.slotLabel?.trim();
    if (slot != null && slot.isNotEmpty) return slot;
    if (schedule.oneOffPlanJson != null)
      return (jsonDecode(schedule.oneOffPlanJson!) as Map)['name'] as String;
    final name = day?.name.trim() ?? '';
    return name.isEmpty ? 'Training session' : name;
  }

  String get icon {
    if (schedule.oneOffPlanJson != null &&
        schedule.templateIdOverride == null) {
      try {
        final decoded = jsonDecode(schedule.oneOffPlanJson!);
        if (decoded is Map) {
          final oneOffIcon = WorkoutIconGenerator.normalizeIcon(
            decoded['icon'] as String?,
          );
          if (oneOffIcon != null) return oneOffIcon;
        }
      } catch (_) {}
    }
    final stored = schedule.templateIdOverride != null
        ? (WorkoutIconGenerator.normalizeIcon(template?.icon) ??
              WorkoutIconGenerator.normalizeIcon(day?.icon))
        : (WorkoutIconGenerator.normalizeIcon(day?.icon) ??
              WorkoutIconGenerator.normalizeIcon(template?.icon));
    return stored ?? WorkoutIconGenerator.resolveProgramDayIcon(dayName: title);
  }

  String get programIcon => WorkoutIconGenerator.resolveProgramIcon(
    storedIcon: program?.icon,
    programName: program?.name,
  );

  String get statusLabel => ScheduleStatus.label(schedule.status);

  /// The periodization phase of the week this session falls in, or a deload
  /// label for an explicitly prescribed deload.
  String get phaseLabel {
    if (schedule.isOwnWorkout) return 'Your own';
    if (schedule.oneOffPlanJson != null) return 'Optional';
    if (isPlannedDeload) return 'Deload';
    final phase = week?.blockPhase;
    return switch (phase) {
      'accumulation' => 'Accumulation',
      'transmutation' => 'Transmutation',
      'realization' => 'Realization',
      _ => 'Week ${week!.weekIndex + 1}',
    };
  }
}

/// Chronological-first ordering for read-only session lists: timed sessions
/// by [ScheduledWorkoutRow.startTimeMinutes] ascending, untimed ones after
/// them, [ScheduledWorkoutRow.orderIndex] breaking ties in both groups.
///
/// Deliberately NOT used inside a drag-reorderable list — `orderIndex` is
/// the authoritative order there (dragging writes it via
/// `ProgramsRepository.reorderScheduledOnDate`), and a display-only re-sort
/// would desync a `ReorderableListView`'s `oldIndex`/`newIndex` from what
/// that write path assumes.
List<ScheduledWorkoutRow> sortedByStartTime(List<ScheduledWorkoutRow> rows) {
  final sorted = [...rows];
  sorted.sort((a, b) {
    final at = a.startTimeMinutes;
    final bt = b.startTimeMinutes;
    if (at == null && bt == null) return a.orderIndex.compareTo(b.orderIndex);
    if (at == null) return 1;
    if (bt == null) return -1;
    if (at != bt) return at.compareTo(bt);
    return a.orderIndex.compareTo(b.orderIndex);
  });
  return sorted;
}
