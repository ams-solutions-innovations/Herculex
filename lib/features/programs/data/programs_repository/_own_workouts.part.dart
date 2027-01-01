part of '../programs_repository.dart';

/// Workouts the member puts on days themselves, outside any block.
///
/// Each row carries both the template, so later edits reach it, and a copy of
/// it, so the day keeps its plan when the template is deleted.
extension OwnScheduledWorkouts on ProgramsRepository {
  /// Puts [templateId] on [date], and on the same weekday of the following
  /// weeks up to [weeks] in total.
  Future<void> addOwnWorkout({
    required int templateId,
    required DateTime date,
    int weeks = 1,
  }) => _db.transaction(() async {
    final planJson = await _templateCopy(templateId);
    for (var week = 0; week < weeks; week++) {
      final dateIso = _formatDateIso(date.addDays(week * 7));
      final onDay = await (_db.select(
        _db.scheduledWorkouts,
      )..where((t) => t.dateIso.equals(dateIso) & t.deletedAt.isNull())).get();
      final alreadyThere = onDay.any(
        (row) =>
            row.isOwnWorkout &&
            row.templateIdOverride == templateId &&
            ScheduleStatus.isOpen(row.status),
      );
      // Repeating a workout that is already on some of the days fills in the
      // rest.
      if (weeks > 1 && alreadyThere) continue;
      await _db
          .into(_db.scheduledWorkouts)
          .insert(
            ScheduledWorkoutsCompanion.insert(
              dateIso: dateIso,
              templateIdOverride: Value(templateId),
              oneOffPlanJson: Value(planJson),
              orderIndex: Value(onDay.length),
            ),
          );
    }
  });

  /// The same own workout on later weeks, still untouched.
  Future<List<ScheduledWorkoutData>> laterOwnWorkouts(int scheduleId) async {
    final row = await (_db.select(
      _db.scheduledWorkouts,
    )..where((t) => t.id.equals(scheduleId))).getSingleOrNull();
    if (row == null || !row.isOwnWorkout || _workoutSeriesId(row) != null) {
      return const [];
    }
    final later =
        await (_db.select(_db.scheduledWorkouts)..where(
              (t) =>
                  t.templateIdOverride.equals(row.templateIdOverride!) &
                  t.dateIso.isBiggerThanValue(row.dateIso) &
                  t.status.equals(ScheduleStatus.planned) &
                  t.deletedAt.isNull(),
            ))
            .get();
    final weekday = DateTime.parse(row.dateIso).weekday;
    return [
      for (final other in later)
        if (other.isOwnWorkout &&
            _workoutSeriesId(other) == null &&
            DateTime.parse(other.dateIso).weekday == weekday)
          other,
    ];
  }

  Future<String> _templateCopy(int templateId) async => PortableWorkoutPlan(
    _db,
  ).encode(await PlannedSessionResolver(_db).resolveTemplate(templateId));
}
