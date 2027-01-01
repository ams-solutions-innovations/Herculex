import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/domain/schedule_status.dart';
import 'package:herculex/features/programs/domain/scheduled_workout_row.dart';
import 'package:herculex/features/workout_report/data/workout_report_journal.dart';
import 'package:herculex/features/workouts/data/planned_session_resolver.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';

/// Today's scheduled workout resolved with its program-day name and exercise
/// count, for the dashboard smart launcher (§18).
class TodaysScheduledWorkout {
  final ScheduledWorkoutData schedule;
  final ProgramDayData? programDay;
  final int exerciseCount;

  /// The template the session will be built from, if the day links one.
  final WorkoutTemplateData? template;

  const TodaysScheduledWorkout({
    required this.schedule,
    required this.programDay,
    required this.exerciseCount,
    this.template,
  });

  /// Only a finished session counts as done. Starting a workout marks the
  /// schedule [isInProgress]; it becomes done when the session ends.
  bool get isDone => schedule.status == ScheduleStatus.done;

  bool get isInProgress => schedule.status == ScheduleStatus.inProgress;

  /// A session exists for this schedule, whether or not it has ended.
  bool get isStarted => schedule.completedSessionId != null;

  String get title {
    if (schedule.isOwnWorkout && template != null) return template!.name;
    final slot = programDay?.slotLabel?.trim();
    if (slot != null && slot.isNotEmpty) {
      return slot;
    }
    if (schedule.oneOffPlanJson != null)
      return (jsonDecode(schedule.oneOffPlanJson!) as Map)['name'] as String;
    return programDay?.name ?? 'Optional workout';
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
              WorkoutIconGenerator.normalizeIcon(programDay?.icon))
        : (WorkoutIconGenerator.normalizeIcon(programDay?.icon) ??
              WorkoutIconGenerator.normalizeIcon(template?.icon));
    return stored ?? WorkoutIconGenerator.resolveProgramDayIcon(dayName: title);
  }
}

/// Smart workout launcher (§18): reads the day's scheduled workout and starts a
/// real session pre-populated from whatever the program day resolves to — its
/// linked template, or its own inline prescribed exercises.
class ScheduledWorkoutService {
  final AppDatabase _db;
  final Clock _clock;
  final ProgramsRepository _programs;

  ScheduledWorkoutService(
    this._db,
    this._clock,
    this._programs,
    TemplatesRepository _,
  );

  static String _dateIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Every workout scheduled for today, in its display order.
  ///
  /// The dashboard still presents the first item as its compact smart
  /// launcher, but calendar actions must resolve their own [scheduleId]. In
  /// particular, querying with `limit(1)` here used to make a tap on a second
  /// same-day workout accidentally operate on the first one.
  Future<List<TodaysScheduledWorkout>> todaysWorkouts() =>
      _workoutsForDay(_clock.now());

  /// Every source that can change the resolved plan participates in invalidation.
  Stream<List<TodaysScheduledWorkout>> watchWorkoutsForDay(DateTime day) => _db
      .customSelect(
        'SELECT id FROM scheduled_workouts WHERE date_iso = ?',
        variables: [Variable.withString(_dateIso(day))],
        readsFrom: {
          _db.scheduledWorkouts,
          _db.programDays,
          _db.programs,
          _db.programWeeks,
          _db.programDayExercises,
          _db.workoutTemplates,
          _db.templateExercises,
          _db.templateSets,
          _db.rotationAssignments,
          _db.adaptationOverrides,
          _db.adaptationProposals,
          _db.programExerciseSlots,
          _db.programSlotPoolMembers,
          _db.prescriptionTemplates,
        },
      )
      .watch()
      .asyncMap((_) => _workoutsForDay(day));

  bool _isRepairing = false;

  /// Watches either today's active/planned workout, or the nearest upcoming
  /// scheduled workout if today has none (or if today's workout is done).
  ///
  /// Runs [autoRepairDriftedSchedules] at most once before subscribing, then
  /// uses pure read-only queries on table invalidations so reactive stream
  /// emissions can never trigger a self-feeding SQLite write loop.
  Stream<TodaysScheduledWorkout?> watchNextWorkout(DateTime day) async* {
    await autoRepairDriftedSchedules(day);
    final dayIso = _dateIso(day);
    yield* _db
        .customSelect(
          'SELECT id FROM scheduled_workouts WHERE date_iso >= ? AND deleted_at IS NULL '
          'AND status IN (?, ?, ?, ?) ORDER BY date_iso ASC, order_index ASC, id ASC LIMIT 10',
          variables: [
            Variable.withString(dayIso),
            Variable.withString(ScheduleStatus.inProgress),
            Variable.withString(ScheduleStatus.planned),
            Variable.withString(ScheduleStatus.moved),
            Variable.withString(ScheduleStatus.done),
          ],
          readsFrom: {
            _db.scheduledWorkouts,
            _db.programDays,
            _db.programs,
            _db.programWeeks,
            _db.programDayExercises,
            _db.workoutTemplates,
            _db.templateExercises,
            _db.templateSets,
            _db.rotationAssignments,
            _db.adaptationOverrides,
            _db.adaptationProposals,
            _db.programExerciseSlots,
            _db.programSlotPoolMembers,
            _db.prescriptionTemplates,
          },
        )
        .watch()
        .asyncMap((_) => _nextWorkoutWithoutRepair(day));
  }

  Future<TodaysScheduledWorkout?> nextWorkout([DateTime? asOf]) async {
    final day = asOf ?? _clock.now();
    await autoRepairDriftedSchedules(day);
    return _nextWorkoutWithoutRepair(day);
  }

  Future<TodaysScheduledWorkout?> _nextWorkoutWithoutRepair(
    DateTime day,
  ) async {
    await _programs.ensureOwnWorkouts(day, day, includeNext: true);
    final dayIso = _dateIso(day);

    // 1. Check workouts for today.
    final todayWorkouts = await _workoutsForDay(day);
    for (final w in todayWorkouts) {
      if (w.isInProgress) return w;
    }
    for (final w in todayWorkouts) {
      if (!w.isDone) return w;
    }

    if (todayWorkouts.isNotEmpty) {
      return todayWorkouts.last;
    }

    // 2. Today has no workout scheduled. Find next upcoming workout.
    final nextSchedules =
        await (_db.select(_db.scheduledWorkouts)
              ..where(
                (t) =>
                    t.dateIso.isBiggerThanValue(dayIso) &
                    _belongsToLiveProgram &
                    t.deletedAt.isNull() &
                    t.status.isIn([
                      ScheduleStatus.planned,
                      ScheduleStatus.moved,
                      ScheduleStatus.inProgress,
                    ]),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.dateIso),
                (t) => OrderingTerm.asc(t.orderIndex),
                (t) => OrderingTerm.asc(t.id),
              ])
              ..limit(1))
            .get();

    if (nextSchedules.isEmpty) return null;
    return _resolveSchedule(nextSchedules.first);
  }

  /// Self-heals upcoming schedules (`date_iso >= today`) if DST date shifts
  /// caused weekly program occurrences to land on the wrong weekday.
  Future<void> autoRepairDriftedSchedules([DateTime? asOf]) async {
    if (_isRepairing) return;
    _isRepairing = true;
    try {
      final targetDay = asOf ?? _clock.now();
      final todayIso = _dateIso(targetDay);

      final activeProgram =
          await (_db.select(_db.programs)..where(
                (t) => t.isActive.equals(true) & t.archived.equals(false),
              ))
              .getSingleOrNull();
      if (activeProgram == null || activeProgram.scheduleMode != 'weekly') {
        return;
      }

      final startIso = activeProgram.startDateIso;
      if (startIso == null) return;

      final rows = await (_db.customSelect(
        'SELECT s.id, s.date_iso, d.day_of_week '
        'FROM scheduled_workouts s '
        'JOIN program_days d ON s.program_day_id = d.id '
        'WHERE s.program_id = ? AND s.date_iso >= ? AND s.status = ? '
        'AND s.deleted_at IS NULL AND s.completed_session_id IS NULL '
        'ORDER BY s.date_iso ASC LIMIT 20',
        variables: [
          Variable.withInt(activeProgram.id),
          Variable.withString(todayIso),
          Variable.withString(ScheduleStatus.planned),
        ],
      )).get();

      bool hasDrift = false;
      for (final row in rows) {
        final dateIso = row.read<String>('date_iso');
        final expectedDayOfWeek = row.read<int>('day_of_week');
        final actualWeekday = DateTime.parse(dateIso).weekday;
        if (actualWeekday != expectedDayOfWeek) {
          hasDrift = true;
          break;
        }
      }

      if (hasDrift) {
        final start = DateTime.parse(startIso);
        await _programs.materializeProgram(
          activeProgram.id,
          start,
          from: targetDay,
        );
      }
    } catch (_) {
      // Non-fatal self-healing attempt
    } finally {
      _isRepairing = false;
    }
  }

  /// Schedules that belong to an archived (or vanished) program are not part of
  /// any live plan: archiving keeps the rows so it can be undone, but they must
  /// not surface as "today's plan" or "next workout".
  static final Expression<bool> _belongsToLiveProgram = CustomExpression<bool>(
    'scheduled_workouts.program_id IS NULL OR scheduled_workouts.program_id IN '
    '(SELECT id FROM programs WHERE archived = 0)',
  );

  Future<List<TodaysScheduledWorkout>> _workoutsForDay(DateTime day) async {
    await _programs.ensureOwnWorkouts(day, day);
    final schedules =
        await (_db.select(_db.scheduledWorkouts)
              ..where(
                (t) =>
                    t.dateIso.equals(_dateIso(day)) &
                    _belongsToLiveProgram &
                    t.deletedAt.isNull() &
                    t.status.isIn([
                      ScheduleStatus.planned,
                      ScheduleStatus.moved,
                      ScheduleStatus.inProgress,
                      ScheduleStatus.done,
                    ]),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.orderIndex),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    final workouts = <TodaysScheduledWorkout>[];
    for (final schedule in schedules) {
      final workout = await _resolveSchedule(schedule);
      if (workout != null) {
        workouts.add(workout);
      }
    }
    return workouts;
  }

  static TodaysScheduledWorkout? primaryWorkout(
    List<TodaysScheduledWorkout> workouts,
  ) {
    for (final w in workouts) {
      if (w.isInProgress) {
        return w;
      }
    }
    for (final w in workouts) {
      if (!w.isDone) {
        return w;
      }
    }
    return workouts.isEmpty ? null : workouts.last;
  }

  /// The first workout scheduled for today, for the dashboard's compact smart
  /// launcher. Calendar callers should use [workoutForSchedule] instead.
  Future<TodaysScheduledWorkout?> todaysWorkout() async {
    final workouts = await todaysWorkouts();
    return primaryWorkout(workouts);
  }

  /// Resolves exactly one scheduled occurrence. This is intentionally keyed by
  /// [scheduleId], not date, so two sessions on the same day cannot cross over.
  Future<TodaysScheduledWorkout?> workoutForSchedule(int scheduleId) async {
    final schedule = await (_db.select(
      _db.scheduledWorkouts,
    )..where((t) => t.id.equals(scheduleId))).getSingleOrNull();
    return schedule == null ? null : _resolveSchedule(schedule);
  }

  Future<TodaysScheduledWorkout?> _resolveSchedule(
    ScheduledWorkoutData schedule,
  ) async {
    final day = schedule.programDayId == null
        ? null
        : await (_db.select(_db.programDays)
                ..where((t) => t.id.equals(schedule.programDayId!)))
              .getSingleOrNull();
    if ((day == null && schedule.oneOffPlanJson == null) ||
        day?.deletedAt != null) {
      return null;
    }

    final templateId = schedule.templateIdOverride ?? day?.templateId;
    final template = templateId == null
        ? null
        : await (_db.select(
            _db.workoutTemplates,
          )..where((t) => t.id.equals(templateId))).getSingleOrNull();

    // Resolved, not read straight from ProgramDayExercises — a template-linked
    // day has no inline rows and would otherwise report "0 exercises".
    final exerciseCount = (await PlannedSessionResolver(
      _db,
    ).resolveScheduledWorkout(schedule)).exercises.length;

    return TodaysScheduledWorkout(
      schedule: schedule,
      programDay: day,
      exerciseCount: exerciseCount,
      template: template,
    );
  }

  /// Resolves the current planned content without creating a workout session.
  /// This keeps the calendar's “View workout” action safely read-only.
  Future<PlannedSessionSnapshot?> previewScheduledWorkout(
    int scheduleId,
  ) async {
    final workout = await workoutForSchedule(scheduleId);
    if (workout == null) {
      return null;
    }
    final resolver = PlannedSessionResolver(_db, clock: _clock);
    return resolver.prepare(
      await resolver.resolveScheduledWorkout(workout.schedule),
      at: _clock.now(),
    );
  }

  /// Starts a session pre-populated from the scheduled day and links it back to
  /// the schedule. Returns the new session id. [gymId] tags the session like a
  /// normal start.
  Future<int> startScheduledWorkout(
    TodaysScheduledWorkout today, {
    int? gymId,
  }) => startScheduledWorkoutById(today.schedule.id, gymId: gymId);

  /// Starts the exact scheduled occurrence, or returns its existing open
  /// session when the user taps Resume. The existing link is never replaced;
  /// that protects in-progress logging from a duplicate materialization.
  Future<int> startScheduledWorkoutById(int scheduleId, {int? gymId}) async {
    final today = await workoutForSchedule(scheduleId);
    if (today == null) {
      throw StateError('This scheduled workout no longer exists.');
    }
    if (today.schedule.deletedAt != null ||
        !ScheduleStatus.isOpen(today.schedule.status)) {
      throw StateError(
        'This scheduled workout is no longer available to start.',
      );
    }
    // Keep the planned date: the linked session records when the workout was
    // actually performed, and finishing it completes this exact occurrence.
    final linkedSessionId = today.schedule.completedSessionId;
    if (linkedSessionId != null) {
      final linked = await (_db.select(
        _db.workoutSessions,
      )..where((t) => t.id.equals(linkedSessionId))).getSingleOrNull();
      if (linked != null && linked.endedAt == null) {
        return linked.id;
      }
      throw StateError('This scheduled workout has already been completed.');
    }

    final resolver = PlannedSessionResolver(_db, clock: _clock);
    final plan = await resolver.resolveScheduledWorkout(today.schedule);

    return _db.transaction(() async {
      final sessionId = await resolver.materialize(
        plan,
        startedAt: _clock.now(),
        gymId: gymId,
        notes: today.title,
      );

      await (_db.update(
        _db.scheduledWorkouts,
      )..where((t) => t.id.equals(today.schedule.id))).write(
        ScheduledWorkoutsCompanion(
          completedSessionId: Value(sessionId),
          // Starting is not finishing — `markScheduleCompleted` flips this to
          // done when the session actually ends.
          status: const Value(ScheduleStatus.inProgress),
        ),
      );

      final accepted =
          await (_db.select(_db.adaptationOverrides)..where(
                (o) =>
                    o.scheduleId.equals(today.schedule.id) &
                    o.deletedAt.isNull(),
              ))
              .get();
      if (accepted.isNotEmpty && today.schedule.programDayId != null) {
        final original = await resolver.resolveProgramDay(
          today.schedule.programDayId!,
          templateOverride: today.schedule.templateIdOverride,
        );
        final originalCount = original.exercises.fold<int>(
          0,
          (n, e) => n + e.sets.where((s) => !s.isWarmup).length,
        );
        final catalog =
            await (_db.select(_db.exerciseCatalog)..where(
                  (e) => e.id.isIn(original.exercises.map((e) => e.exerciseId)),
                ))
                .get();
        final muscles = {for (final e in catalog) e.id: e.primaryMuscle};
        final counts = <String, int>{};
        for (final e in original.exercises) {
          counts.update(
            muscles[e.exerciseId] ?? 'Unknown',
            (n) => n + e.sets.where((s) => !s.isWarmup).length,
            ifAbsent: () => e.sets.where((s) => !s.isWarmup).length,
          );
        }
        final captured = await (_db.select(
          _db.workoutReportPlans,
        )..where((p) => p.sessionId.equals(sessionId))).getSingle();
        final baseline = jsonDecode(captured.planJson) as Map<String, dynamic>;
        baseline['originalSets'] = originalCount;
        baseline['originalMuscles'] = counts;
        await (_db.update(
          _db.workoutReportPlans,
        )..where((p) => p.sessionId.equals(sessionId))).write(
          WorkoutReportPlansCompanion(planJson: Value(jsonEncode(baseline))),
        );
        await WorkoutReportJournal(
          _db,
          _clock,
        ).record(sessionId, 'adapted_plan', {'originalSets': originalCount});
      }
      return sessionId;
    });
  }
}
