part of '../wear_workout_sync_service.dart';

/// What only the Apple Watch app uses: the fields its screens draw from, and
/// the choices it sends back.
extension _AppleWatchExtras on WearWorkoutSyncService {
  /// Not sent to Wear OS: its workouts list travels as one DataItem capped at
  /// 100 KB, and it reads none of these.
  bool get _sendsWatchFields =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<Map<String, dynamic>> _watchExerciseFields(
    ExerciseCatalogData? item, {
    String? variant,
    int? restSeconds,
  }) async {
    if (!_sendsWatchFields || item == null) return const {};
    final lift = await WatchLiftHistory(_db, _prefs).of(item);
    return {
      'equipment': watchEquipment(item, variant),
      'restSeconds': restSeconds ?? item.defaultRestSeconds,
      ...?lift?.toWatchJson(),
    };
  }

  /// Every swap made in the session, for the watch's "Keep in routine".
  Future<List<Map<String, dynamic>>> _watchSwaps(
    int sessionId,
    List<ExerciseCatalogData> catalog,
  ) async {
    final events =
        await (_db.select(_db.workoutReportEvents)..where(
              (e) =>
                  e.sessionId.equals(sessionId) & e.kind.equals('substitute'),
            ))
            .get();
    if (events.isEmpty) return const [];
    final byId = {for (final item in catalog) item.id: item};
    return [
      for (final event in events)
        if (jsonDecode(event.detailJson) case {
          'exerciseId': final int from,
          'newExerciseId': final int to,
        } when byId.containsKey(from) && byId.containsKey(to))
          {'from': _templateJson(byId[from]), 'to': _templateJson(byId[to])},
    ];
  }

  /// A rest changed or skipped on the watch moves the phone's timer too.
  Future<void> _adoptWatchRest(WearSyncEnvelope envelope) async {
    final rest = envelope.payload['rest'];
    if (rest is! Map) return;
    final changed = (rest['changedAtEpochMs'] as num?)?.toInt() ?? 0;
    final ends = (rest['endsAtEpochMs'] as num?)?.toInt() ?? 0;
    final active = await _workoutsRepository.watchActiveSession().first;
    if (changed <= 0 || active?.sessionUuid != envelope.entityId) return;
    _ref
        .read(restTimerProvider.notifier)
        .adopt(
          endsAt: ends > 0 ? DateTime.fromMillisecondsSinceEpoch(ends) : null,
          totalSeconds: (rest['totalSeconds'] as num?)?.toInt() ?? 0,
          changedAt: DateTime.fromMillisecondsSinceEpoch(changed),
        );
  }

  Map<String, dynamic> _watchSettingsFields() => _sendsWatchFields
      ? {'rpeEnabled': _ref.read(rpeEnabledProvider)}
      : const {};

  /// Seeded accessory kinds on a set, for the watch's Tools option.
  Future<List<String>> _watchTools(int setId) async {
    if (!_sendsWatchFields) return const [];
    final attached = await _workoutsRepository.accessoriesForSet(setId);
    if (attached.isEmpty) return const [];
    final ids = {for (final row in attached) row.accessoryId};
    final seeded = await (_db.select(
      _db.accessories,
    )..where((t) => t.isCustom.equals(false) & t.id.isIn(ids))).get();
    return [for (final accessory in seeded) accessory.kind];
  }

  /// Makes the set's seeded accessories match the watch's list. Custom ones
  /// are the phone's business and stay.
  Future<void> _applyWatchTools(int setId, List<dynamic> tools) async {
    final wanted = tools.whereType<String>().toSet();
    final seeded = await (_db.select(
      _db.accessories,
    )..where((t) => t.isCustom.equals(false))).get();
    final attached = {
      for (final row in await _workoutsRepository.accessoriesForSet(setId))
        row.accessoryId,
    };
    final accessories = AccessoriesRepository(_db);
    for (final accessory in seeded) {
      if (wanted.contains(accessory.kind) != attached.contains(accessory.id)) {
        await accessories.toggleSetAccessory(
          setEntryId: setId,
          accessoryId: accessory.id,
        );
      }
    }
  }

  /// Notes and "Keep in routine" from the watch's final message.
  Future<void> _applyWatchChoices(
    Map<String, dynamic> data,
    int sessionId,
  ) async {
    final notes = (data['notes'] as List?)?.whereType<String>().toList();
    if (notes != null && notes.isNotEmpty) {
      final session = await (_db.select(
        _db.workoutSessions,
      )..where((t) => t.id.equals(sessionId))).getSingle();
      final lines = [...?session.notes?.split('\n')];
      lines.addAll(notes.where((note) => !lines.contains(note)));
      await (_db.update(_db.workoutSessions)
            ..where((t) => t.id.equals(sessionId)))
          .write(WorkoutSessionsCompanion(notes: Value(lines.join('\n'))));
    }
    final routineId = (data['routineId'] as num?)?.toInt();
    if (data['keepInRoutine'] != true || routineId == null) return;
    final keep = await _routineKeep(data);
    if (keep.isEmpty) return;
    await _ref
        .read(templatesRepositoryProvider)
        .keepSessionChanges(templateId: routineId, keep: keep);
  }

  /// The watch names exercises; the routine needs catalogue ids. Anything that
  /// no longer resolves is skipped.
  Future<RoutineKeep> _routineKeep(Map<String, dynamic> data) async {
    final resolver = await _buildResolver(
      await _db.select(_db.exerciseCatalog).get(),
    );
    int? idOf(Object? exercise) => exercise is! Map
        ? null
        : resolver
              .resolve(
                catalogExerciseId: (exercise['catalogExerciseId'] as num?)
                    ?.toInt(),
                slug: exercise['slug'] as String?,
                name: exercise['name'] as String?,
              )
              ?.exerciseId;
    String? variantOf(Object? exercise) {
      final variant = exercise is Map
          ? exercise['equipmentVariant'] as String?
          : null;
      return variant != null && isKnownEquipmentVariant(variant)
          ? variant
          : null;
    }

    final edits = data['routineEdits'] as Map? ?? const {};
    final logged = [...?(data['exercises'] as List?)?.whereType<Map>()];
    List<KeptSet> setsOf(int exerciseId) => [
      for (final row in logged.where((e) => idOf(e['template']) == exerciseId))
        for (final set in (row['sets'] as List? ?? const []).whereType<Map>())
          KeptSet(
            weightKg: (set['weight'] as num?)?.toDouble() ?? 0,
            reps: (set['reps'] as num?)?.toInt() ?? 0,
            setType: normalizeWearSetType(set['setType'] as String?),
            isWarmup: set['isWarmup'] == true,
          ),
    ];

    final added = <KeptExercise>[];
    for (final exercise in edits['added'] as List? ?? const []) {
      final id = idOf(exercise);
      if (id == null) continue;
      added.add(
        KeptExercise(
          exerciseId: id,
          equipmentVariant: variantOf(exercise),
          sets: setsOf(id),
        ),
      );
    }
    final swapped = <KeptSwap>[];
    for (final row
        in (edits['swapped'] as List? ?? const []).whereType<Map>()) {
      final from = idOf(row['from']);
      final to = idOf(row['to']);
      if (from == null || to == null || from == to) continue;
      swapped.add(
        KeptSwap(from: from, to: to, equipmentVariant: variantOf(row['to'])),
      );
    }
    final extra = <int, int>{};
    for (final row
        in (edits['extraSets'] as List? ?? const []).whereType<Map>()) {
      final id = idOf(row['exercise']);
      final count = (row['count'] as num?)?.toInt() ?? 0;
      if (id != null && count > 0) extra[id] = count;
    }
    return RoutineKeep(added: added, swapped: swapped, extraSets: extra);
  }

  /// Stores the heart rate of a workout that had already ended, typically
  /// because it was finished on the phone. Only that field of the kept message
  /// changes. Heart rate is never logged.
  Future<void> _storeWatchHeartRate(
    WearSyncEnvelope envelope,
    List<QueryRow> previous,
    int sessionId, {
    required bool terminal,
  }) async {
    final heart = envelope.payload['heartRate'];
    if (heart is! Map) return;
    var message = envelope.encode();
    if (previous.isNotEmpty) {
      final stored =
          jsonDecode(previous.single.data['payload_json'] as String)
              as Map<String, dynamic>;
      (stored['payload'] as Map)['heartRate'] = heart;
      message = jsonEncode(stored);
    }
    await _db.customStatement(
      'INSERT INTO apple_watch_sessions (entity_id, revision, terminal, payload_json, session_id) '
      'VALUES (?, ?, ?, ?, ?) ON CONFLICT(entity_id) DO UPDATE SET '
      'terminal=MAX(terminal, excluded.terminal), payload_json=excluded.payload_json, session_id=excluded.session_id',
      [
        envelope.entityId,
        envelope.revision,
        terminal ? 1 : 0,
        message,
        sessionId,
      ],
    );
    _db.notifyUpdates({const TableUpdate(WorkoutHeartRepository.table)});
  }
}
