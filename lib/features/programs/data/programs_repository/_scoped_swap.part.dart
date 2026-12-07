part of '../programs_repository.dart';

/// The run of weeks "this wave" would cover for an in-workout swap.
class SwapWave {
  const SwapWave({
    required this.startWeek,
    required this.endWeek,
    required this.hasLaterWeeks,
  });

  /// 0-based first and last week index (inclusive).
  final int startWeek;
  final int endWeek;

  /// False in the last wave, where "this and future waves" adds nothing.
  final bool hasLaterWeeks;

  /// "Weeks 1–3", or "Week 4" for a single week.
  String get weeksLabel => startWeek == endWeek
      ? 'Week ${startWeek + 1}'
      : 'Weeks ${startWeek + 1}–${endWeek + 1}';
}

/// Writing an in-workout swap back to the program.
extension ProgramScopedSwap on ProgramsRepository {
  /// Where a running workout exercise came from, so an in-workout swap can
  /// reach past today. Null when there is nothing to write back to: a
  /// freestyle workout, or an exercise the program day does not hold.
  ///
  /// Call this *before* the workout exercise itself is substituted: without a
  /// slot the program row is matched on the exercise the session started with.
  Future<ProgramSwapSource?> programSourceForWorkoutExercise(
    int workoutExerciseId,
  ) async {
    final we = await (_db.select(
      _db.workoutExercises,
    )..where((t) => t.id.equals(workoutExerciseId))).getSingleOrNull();
    if (we == null) return null;
    final schedule =
        await (_db.select(_db.scheduledWorkouts)
              ..where((t) => t.completedSessionId.equals(we.sessionId)))
            .getSingleOrNull();
    if (schedule == null) return null;
    final day =
        await (_db.select(_db.programDays)
              ..where((t) => t.id.equals(schedule.programDayId ?? -1)))
            .getSingleOrNull();
    if (day == null) return null;
    final week = await (_db.select(
      _db.programWeeks,
    )..where((t) => t.id.equals(day.programWeekId))).getSingleOrNull();
    if (week == null) return null;
    // Position only identifies an already-swapped exercise when the session
    // was built from this day's own content, not from a one-off override.
    final matchByPosition = schedule.templateIdOverride == null;

    final templateId = day.templateId;
    if (templateId != null) {
      final rows = await (_db.select(
        _db.templateExercises,
      )..where((t) => t.templateId.equals(templateId))).get();
      final row =
          rows.where((r) => r.exerciseId == we.exerciseId).firstOrNull ??
          (matchByPosition
              ? rows.where((r) => r.orderIndex == we.orderIndex).firstOrNull
              : null);
      if (row == null) return null;
      return ProgramSwapSource(
        programId: week.programId,
        programDayId: day.id,
        plannedExerciseId: row.exerciseId,
      );
    }

    final slotId = we.programExerciseSlotId;
    final dayRows = await getExercisesForDay(day.id);
    final row =
        dayRows
            .where(
              (r) => slotId != null
                  ? r.programExerciseSlotId == slotId
                  : r.exerciseId == we.exerciseId,
            )
            .firstOrNull ??
        // Already swapped earlier today: the session no longer holds the
        // planned exercise, so fall back to its position in the day.
        (slotId == null && matchByPosition
            ? dayRows.where((r) => r.orderIndex == we.orderIndex).firstOrNull
            : null);
    if (row == null) return null;
    return ProgramSwapSource(
      programId: week.programId,
      programDayId: day.id,
      plannedExerciseId: row.exerciseId,
      programDayExerciseId: row.id,
      hasSlot: row.programExerciseSlotId != null,
    );
  }

  /// The wave a swap at [source] could be limited to, or null when it would
  /// span the whole program and so is no separate choice.
  Future<SwapWave?> waveForSwap(ProgramSwapSource source) async {
    final day = await (_db.select(
      _db.programDays,
    )..where((t) => t.id.equals(source.programDayId))).getSingleOrNull();
    if (day == null) return null;
    final week = await (_db.select(
      _db.programWeeks,
    )..where((t) => t.id.equals(day.programWeekId))).getSingleOrNull();
    if (week == null) return null;
    final weeks = await getProgramWeeks(week.programId);
    if (weeks.length <= 1) return null;
    final indices = weeks.map((w) => w.weekIndex).toList()..sort();

    final int start;
    final int end;
    final rowId = source.programDayExerciseId;
    if (rowId == null) {
      final wave = await waveForProgramDay(day.id);
      if (wave == null) return null;
      start = wave.current.startWeek;
      end = wave.current.endWeek;
    } else {
      // Must match what replaceProgramExerciseSlot will actually change.
      final row = await (_db.select(
        _db.programDayExercises,
      )..where((t) => t.id.equals(rowId))).getSingleOrNull();
      if (row == null) return null;
      final slotId = row.programExerciseSlotId;
      if (slotId == null) {
        final byWeek = await _slotlessRowsByWeek(
          _db,
          original: row,
          originalDay: day,
          originalWeek: week,
        );
        (start, end) = _contiguousRun(week.weekIndex, byWeek.containsKey);
      } else {
        final assignments = await (_db.select(
          _db.rotationAssignments,
        )..where((t) => t.slotId.equals(slotId))).get();
        final byWeek = {for (final a in assignments) a.weekIndex: a.exerciseId};
        final active = byWeek[week.weekIndex] ?? row.exerciseId;
        (start, end) = _contiguousRun(
          week.weekIndex,
          (index) => byWeek[index] == active,
        );
      }
    }
    if (start <= indices.first && end >= indices.last) return null;
    return SwapWave(
      startWeek: start,
      endWeek: end,
      hasLaterWeeks: end < indices.last,
    );
  }

  /// Makes an in-workout swap stick for [scope]. The caller rematerializes.
  Future<void> applyInWorkoutSwap({
    required ProgramSwapSource source,
    required int replacementExerciseId,
    required ProgramExerciseReplacementScope scope,
  }) async {
    final rowId = source.programDayExerciseId;
    if (rowId != null) {
      await replaceProgramExerciseSlot(
        programDayExerciseId: rowId,
        replacementExerciseId: replacementExerciseId,
        scope: scope,
      );
      return;
    }
    if (source.plannedExerciseId == replacementExerciseId) return;
    final day = await (_db.select(
      _db.programDays,
    )..where((t) => t.id.equals(source.programDayId))).getSingleOrNull();
    if (day == null) return;
    final week = await (_db.select(
      _db.programWeeks,
    )..where((t) => t.id.equals(day.programWeekId))).getSingleOrNull();
    if (week == null) return;
    final weeks = await getProgramWeeks(week.programId);
    final wave = await waveForSwap(source);
    final first = scope == ProgramExerciseReplacementScope.entireBlock
        ? null
        : wave?.startWeek;
    final last = scope == ProgramExerciseReplacementScope.thisWave
        ? wave?.endWeek
        : null;
    await _db.transaction(() async {
      final dayIds = await _swapSiblingDays(
        _db,
        anchor: day,
        weeks: [
          for (final w in weeks)
            if ((first == null || w.weekIndex >= first) &&
                (last == null || w.weekIndex <= last))
              w,
        ],
        fromExerciseId: source.plannedExerciseId,
        toExerciseId: replacementExerciseId,
        includeBlueprint: true,
      );
      await _patchAdaptationOverrides(
        _db,
        dayIds: dayIds,
        fromExerciseId: source.plannedExerciseId,
        toExerciseId: replacementExerciseId,
      );
    });
  }
}

/// First and last index of the unbroken run around [current] matching [holds].
(int, int) _contiguousRun(int current, bool Function(int weekIndex) holds) {
  var start = current;
  var end = current;
  while (holds(start - 1)) {
    start--;
  }
  while (holds(end + 1)) {
    end++;
  }
  return (start, end);
}

/// Swaps the exercise in the days that play [anchor]'s role in [weeks].
///
/// A template-backed day takes its content from the template, so the template
/// is what changes. One that is also used outside these days is copied first:
/// other waves, programs and one-off sessions keep theirs. With
/// [includeBlueprint] the inline rows of the other sibling days follow too.
/// Returns the touched day ids.
Future<List<int>> _swapSiblingDays(
  AppDatabase db, {
  required ProgramDayData anchor,
  required List<ProgramWeekData> weeks,
  required int fromExerciseId,
  required int toExerciseId,
  required bool includeBlueprint,
}) async {
  final weekById = {for (final week in weeks) week.id: week};
  Object dayKey(ProgramDayData day) =>
      (day.cycleDayIndex ?? -day.dayOfWeek, day.orderIndex);
  final key = dayKey(anchor);
  final candidates = await (db.select(
    db.programDays,
  )..where((t) => t.programWeekId.isIn(weekById.keys))).get();

  final touched = <int>{};
  final daysByTemplate = <int, List<int>>{};
  for (final day in candidates.where((day) => dayKey(day) == key)) {
    final templateId = day.templateId;
    if (templateId != null) {
      daysByTemplate.putIfAbsent(templateId, () => []).add(day.id);
      continue;
    }
    if (!includeBlueprint) continue;
    final rows =
        await (db.select(db.programDayExercises)..where(
              (t) =>
                  t.programDayId.equals(day.id) &
                  t.exerciseId.equals(fromExerciseId),
            ))
            .get();
    for (final row in rows) {
      await (db.update(
        db.programDayExercises,
      )..where((t) => t.id.equals(row.id))).write(
        ProgramDayExercisesCompanion(
          exerciseId: Value(toExerciseId),
          equipmentVariant: const Value(null),
        ),
      );
      touched.add(day.id);
      final slotId = row.programExerciseSlotId;
      if (slotId == null) continue;
      // The resolver prefers the assignment over the row.
      await (db.update(db.rotationAssignments)..where(
            (t) =>
                t.slotId.equals(slotId) &
                t.weekIndex.equals(weekById[day.programWeekId]!.weekIndex) &
                t.exerciseId.equals(fromExerciseId),
          ))
          .write(
            RotationAssignmentsCompanion(
              exerciseId: Value(toExerciseId),
              source: const Value('user'),
              reason: const Value('Swapped during a workout.'),
            ),
          );
    }
  }

  for (final MapEntry(key: templateId, value: dayIds)
      in daysByTemplate.entries) {
    final holdsOriginal =
        await (db.select(db.templateExercises)..where(
              (t) =>
                  t.templateId.equals(templateId) &
                  t.exerciseId.equals(fromExerciseId),
            ))
            .get();
    if (holdsOriginal.isEmpty) continue;
    final otherDays =
        await (db.select(db.programDays)..where(
              (t) => t.templateId.equals(templateId) & t.id.isNotIn(dayIds),
            ))
            .get();
    final oneOffs =
        await (db.select(db.scheduledWorkouts)..where(
              (t) =>
                  t.templateIdOverride.equals(templateId) &
                  t.status.isIn(const [
                    ScheduleStatus.planned,
                    ScheduleStatus.moved,
                  ]),
            ))
            .get();
    var targetId = templateId;
    if (otherDays.isNotEmpty || oneOffs.isNotEmpty) {
      targetId = await _copyTemplate(db, templateId);
      await (db.update(db.programDays)..where((t) => t.id.isIn(dayIds))).write(
        ProgramDaysCompanion(templateId: Value(targetId)),
      );
    }
    await (db.update(db.templateExercises)..where(
          (t) =>
              t.templateId.equals(targetId) &
              t.exerciseId.equals(fromExerciseId),
        ))
        .write(TemplateExercisesCompanion(exerciseId: Value(toExerciseId)));
    touched.addAll(dayIds);
  }
  return touched.toList();
}

/// A deep copy of a template: its exercises and their prescribed sets.
Future<int> _copyTemplate(AppDatabase db, int templateId) async {
  final source = await (db.select(
    db.workoutTemplates,
  )..where((t) => t.id.equals(templateId))).getSingle();
  final copyId = await db
      .into(db.workoutTemplates)
      .insert(
        WorkoutTemplatesCompanion.insert(
          name: source.name,
          notes: Value(source.notes),
          icon: Value(source.icon),
          folderId: Value(source.folderId),
        ),
      );
  final exercises = await (db.select(
    db.templateExercises,
  )..where((t) => t.templateId.equals(templateId))).get();
  for (final exercise in exercises) {
    final exerciseCopyId = await db
        .into(db.templateExercises)
        .insert(
          TemplateExercisesCompanion.insert(
            templateId: copyId,
            exerciseId: exercise.exerciseId,
            orderIndex: exercise.orderIndex,
            targetSets: Value(exercise.targetSets),
            targetRepsMin: Value(exercise.targetRepsMin),
            targetRepsMax: Value(exercise.targetRepsMax),
            targetRestSeconds: Value(exercise.targetRestSeconds),
            supersetGroup: Value(exercise.supersetGroup),
          ),
        );
    final sets = await (db.select(
      db.templateSets,
    )..where((t) => t.templateExerciseId.equals(exercise.id))).get();
    for (final set in sets) {
      await db
          .into(db.templateSets)
          .insert(
            TemplateSetsCompanion.insert(
              templateExerciseId: exerciseCopyId,
              setOrder: set.setOrder,
              setType: Value(set.setType),
              setTypeMetaJson: Value(set.setTypeMetaJson),
              targetReps: Value(set.targetReps),
              targetRepsMin: Value(set.targetRepsMin),
              targetRepsMax: Value(set.targetRepsMax),
              targetWeightKg: Value(set.targetWeightKg),
              isWarmup: Value(set.isWarmup),
            ),
          );
    }
  }
  return copyId;
}
