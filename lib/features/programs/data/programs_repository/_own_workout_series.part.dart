part of '../programs_repository.dart';

const _seriesKey = 'workoutSeriesId';
const _ruleKey = 'workoutSeriesRule';
const _originalDateKey = 'workoutOriginalDate';

/// Recurrence metadata travels with the portable plan. Existing clients can
/// still read and start each materialized occurrence.
extension OwnWorkoutSeries on ProgramsRepository {
  Future<DateTime> scheduleOwnWorkout({
    required int templateId,
    required DateTime date,
    int? startTimeMinutes,
    WorkoutRecurrence? repeat,
  }) => _db.transaction(() async {
    final plan =
        jsonDecode(await _templateCopy(templateId)) as Map<String, dynamic>;
    if (repeat == null) {
      await _insertOccurrence(date, templateId, startTimeMinutes, plan);
      return date;
    }
    final first = repeat.dates(date).firstOrNull;
    if (first == null) throw ArgumentError('The repeat rule has no dates');
    final template = await (_db.select(
      _db.workoutTemplates,
    )..where((t) => t.id.equals(templateId))).getSingle();
    final series = const Uuid().v4();
    final rule = _WorkoutSeries(
      id: series,
      start: date,
      repeat: repeat,
      minutes: startTimeMinutes,
      plan: plan,
      templateUuid: template.syncUuid,
    );
    await _insertOccurrence(first, templateId, startTimeMinutes, {
      ...plan,
      ...rule.metadata(first),
      _ruleKey: rule.toJson(),
    }, uuid: rule.occurrenceId(first));
    await _fillSeries(
      rule,
      first,
      first.addDays(42),
      templateId: templateId,
      enqueue: true,
    );
    return first;
  });

  /// Draw schedules on demand, so a series without an end keeps working
  /// without generating years of rows. Recording a deletion or a move keeps
  /// the occurrence UUID, which makes the next read idempotent on any device.
  Future<void> ensureOwnWorkouts(
    DateTime from,
    DateTime through, {
    bool includeNext = false,
  }) async {
    final anchors =
        await (_db.select(_db.scheduledWorkouts)..where(
              (t) =>
                  t.programId.isNull() &
                  t.programDayId.isNull() &
                  t.oneOffPlanJson.like('%"$_ruleKey"%'),
            ))
            .get();
    if (anchors.isEmpty) return;
    await _db.transaction(() async {
      for (final anchor in anchors) {
        // A delete or template edit can land between the initial read and the
        // transaction. Resolve the persisted rule again under the write lock.
        final current = await (_db.select(
          _db.scheduledWorkouts,
        )..where((t) => t.id.equals(anchor.id))).getSingleOrNull();
        final rule = current == null ? null : _WorkoutSeries.fromRow(current);
        if (rule == null) continue;
        final stop = rule.stopBefore;
        if (stop != null) await _deleteSeriesTail(rule.id, stop);
        await _fillSeries(
          rule,
          from.dateOnly,
          through.dateOnly,
          includeNext: includeNext,
        );
      }
    });
  }

  Future<bool> hasFollowingOwnOccurrence(ScheduledWorkoutData row) async {
    final id = _workoutSeriesId(row);
    if (id == null) return false;
    final anchor = await _seriesAnchor(id);
    final rule = anchor == null ? null : _WorkoutSeries.fromRow(anchor);
    return rule?.dates.any(
          (day) =>
              _formatDateIso(day).compareTo(_originalOccurrenceDate(row)) > 0,
        ) ??
        false;
  }

  /// End a series at one occurrence and remove its remaining planned rows.
  Future<List<int>> endOwnWorkoutSeries(ScheduledWorkoutData row) =>
      _db.transaction(() async {
        final id = _workoutSeriesId(row);
        final anchor = id == null ? null : await _seriesAnchor(id);
        final rule = anchor == null ? null : _WorkoutSeries.fromRow(anchor);
        if (rule == null || anchor == null) return const [];
        final date = _originalOccurrenceDate(row);
        final oldEnd = rule.stopBefore;
        if (oldEnd == null || date.compareTo(oldEnd) < 0) {
          await (_db.update(
            _db.scheduledWorkouts,
          )..where((t) => t.id.equals(anchor.id))).write(
            ScheduledWorkoutsCompanion(
              oneOffPlanJson: Value(
                jsonEncode({
                  ..._workoutPlanFields(anchor),
                  _ruleKey: {...rule.toJson(), 'stopBefore': date},
                }),
              ),
            ),
          );
        }
        final later = await _deleteSeriesTail(rule.id, date, selected: row);
        return later.map((item) => item.id).toList();
      });

  Future<ScheduledWorkoutData?> _seriesAnchor(String id) async =>
      (await (_db.select(_db.scheduledWorkouts)..where(
                (t) =>
                    t.oneOffPlanJson.like('%"$_seriesKey":"$id"%') &
                    t.oneOffPlanJson.like('%"$_ruleKey"%'),
              ))
              .get())
          .firstOrNull;

  Future<List<ScheduledWorkoutData>> _deleteSeriesTail(
    String id,
    String from, {
    ScheduledWorkoutData? selected,
  }) async {
    final rows =
        await (_db.select(_db.scheduledWorkouts)..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.oneOffPlanJson.like('%"$_seriesKey":"$id"%'),
            ))
            .get();
    final removed = rows
        .where(
          (row) =>
              row.id == selected?.id ||
              ((row.status == ScheduleStatus.planned ||
                      row.status == ScheduleStatus.moved) &&
                  _originalOccurrenceDate(row).compareTo(from) >= 0),
        )
        .toList();
    await _removeSeriesRows(removed);
    for (final day in removed.map((row) => row.dateIso).toSet()) {
      await _reindexDate(day);
    }
    return removed;
  }

  Future<void> _removeSeriesRows(List<ScheduledWorkoutData> rows) async {
    if (rows.isEmpty) return;
    await (_db.update(
      _db.scheduledWorkouts,
    )..where((t) => t.id.isIn(rows.map((r) => r.id)))).write(
      ScheduledWorkoutsCompanion(deletedAt: Value(DateTime.timestamp())),
    );
  }

  Future<void> _fillSeries(
    _WorkoutSeries rule,
    DateTime from,
    DateTime through, {
    int? templateId,
    bool includeNext = false,
    bool enqueue = false,
  }) async {
    final days = <DateTime>[];
    for (final day in rule.dates.skipWhile((day) => day.isBefore(from))) {
      if (day.isAfter(through)) {
        if (includeNext) days.add(day);
        break;
      }
      days.add(day);
    }
    if (days.isEmpty) return;
    final ids = {for (final day in days) rule.occurrenceId(day): day};
    final present = await (_db.select(
      _db.scheduledWorkouts,
    )..where((t) => t.syncUuid.isIn(ids.keys))).get();
    for (final row in present) {
      ids.remove(row.syncUuid);
    }
    if (ids.isEmpty) return;
    final templateUuid = rule.templateUuid;
    if (templateId == null && templateUuid != null) {
      templateId =
          (await (_db.select(_db.workoutTemplates)..where(
                    (t) =>
                        t.syncUuid.equals(templateUuid) & t.deletedAt.isNull(),
                  ))
                  .getSingleOrNull())
              ?.id;
    }
    for (final entry in ids.entries) {
      await _insertOccurrence(entry.value, templateId, rule.minutes, {
        ...rule.plan,
        ...rule.metadata(entry.value),
      }, uuid: entry.key);
    }
    if (!enqueue) {
      // These inserts are projections of the synced anchor. Only explicit
      // edits should compete with another device's changes to an occurrence.
      await (_db.delete(_db.pendingSyncOps)..where(
            (t) =>
                t.entityType.equals('scheduled_workouts') &
                t.entityId.isIn(ids.keys),
          ))
          .go();
    }
  }

  Future<void> _insertOccurrence(
    DateTime date,
    int? templateId,
    int? minutes,
    Map<String, dynamic> plan, {
    String? uuid,
  }) async {
    final iso = _formatDateIso(date);
    final sw = _db.scheduledWorkouts;
    final last =
        await (_db.select(sw)
              ..where((t) => t.dateIso.equals(iso) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.desc(t.orderIndex)])
              ..limit(1))
            .getSingleOrNull();
    await _db
        .into(sw)
        .insert(
          ScheduledWorkoutsCompanion.insert(
            syncUuid: uuid == null ? const Value.absent() : Value(uuid),
            dateIso: iso,
            templateIdOverride: Value(templateId),
            oneOffPlanJson: Value(jsonEncode(plan)),
            startTimeMinutes: Value(minutes),
            orderIndex: Value((last?.orderIndex ?? -1) + 1),
          ),
        );
  }
}

class _WorkoutSeries {
  const _WorkoutSeries({
    required this.id,
    required this.start,
    required this.repeat,
    required this.minutes,
    required this.plan,
    required this.templateUuid,
    this.stopBefore,
  });

  final String id;
  final DateTime start;
  final WorkoutRecurrence repeat;
  final int? minutes;
  final Map<String, dynamic> plan;
  final String? templateUuid;
  final String? stopBefore;

  Iterable<DateTime> get dates => repeat
      .dates(start)
      .takeWhile(
        (day) =>
            stopBefore == null ||
            _seriesDateIso(day).compareTo(stopBefore!) < 0,
      );

  String occurrenceId(DateTime date) =>
      const Uuid().v5(id, _seriesDateIso(date));

  Map<String, String> metadata(DateTime date) => {
    _seriesKey: id,
    _originalDateKey: _seriesDateIso(date),
  };

  Map<String, Object?> toJson() => {
    'start': _seriesDateIso(start),
    'repeat': repeat.toJson(),
    'minutes': minutes,
    'plan': plan,
    'templateUuid': templateUuid,
    if (stopBefore != null) 'stopBefore': stopBefore,
  };

  static _WorkoutSeries? fromRow(ScheduledWorkoutData row) {
    final fields = _workoutPlanFields(row);
    final id = fields[_seriesKey];
    final rule = fields[_ruleKey];
    if (id is! String || rule is! Map<String, dynamic>) return null;
    final start = rule['start'];
    final date = start is String ? DateTime.tryParse(start) : null;
    final repeat = WorkoutRecurrence.fromJson(rule['repeat']);
    final plan = rule['plan'];
    if (date == null || repeat == null || plan is! Map<String, dynamic>) {
      return null;
    }
    return _WorkoutSeries(
      id: id,
      start: date,
      repeat: repeat,
      minutes: rule['minutes'] as int?,
      plan: plan,
      templateUuid: rule['templateUuid'] as String?,
      stopBefore: rule['stopBefore'] as String?,
    );
  }
}

String _seriesDateIso(DateTime date) => date.toIso8601String().split('T').first;

Map<String, dynamic> _workoutPlanFields(ScheduledWorkoutData row) {
  final raw = row.oneOffPlanJson;
  if (raw == null) return const {};
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : const {};
  } on FormatException {
    return const {};
  }
}

String? _workoutSeriesId(ScheduledWorkoutData row) =>
    _workoutPlanFields(row)[_seriesKey] as String?;

String _originalOccurrenceDate(ScheduledWorkoutData row) =>
    _workoutPlanFields(row)[_originalDateKey] as String? ?? row.dateIso;

String _keepWorkoutSeries(ScheduledWorkoutData row, String newPlan) {
  final previous = _workoutPlanFields(row);
  if (previous[_seriesKey] == null) return newPlan;
  return jsonEncode({
    ...(jsonDecode(newPlan) as Map<String, dynamic>),
    for (final key in [_seriesKey, _originalDateKey, _ruleKey])
      if (previous.containsKey(key)) key: previous[key],
  });
}
