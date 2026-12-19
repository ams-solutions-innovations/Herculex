part of '../weekly_adaptation_repository.dart';

/// Reading, summarising and taking back a recovery adjustment, for a screen
/// that offers one outside the start-workout moment.
extension RecoveryAdjustments on WeeklyAdaptationRepository {
  /// Today's session as the recovery layer sees it, or null when the schedule
  /// is gone or belongs to no program (a one-off template session has no plan
  /// layer to adjust).
  Future<RecoveryAdjustmentState?> recoveryAdjustmentState(
    int scheduleId,
  ) async {
    final schedule =
        await (_db.select(_db.scheduledWorkouts)
              ..where((s) => s.id.equals(scheduleId) & s.deletedAt.isNull()))
            .getSingleOrNull();
    if (schedule == null || schedule.programId == null) return null;
    final plan = await PlannedSessionResolver(
      _db,
    ).resolveScheduledWorkout(schedule);
    final applied = await _liveRecoveryProposal(scheduleId);
    final open =
        const [
          ScheduleStatus.planned,
          ScheduleStatus.moved,
        ].contains(schedule.status) &&
        schedule.completedSessionId == null;
    return RecoveryAdjustmentState(
      scheduleId: scheduleId,
      sessionName: plan.name,
      workingSets: plan.exercises.fold(
        0,
        (total, e) => total + e.sets.where((s) => !s.isWarmup).length,
      ),
      canAdjust: open,
      appliedProposalId: applied?.id,
    );
  }

  /// Which exercises lose sets if [proposal] is accepted, read against the
  /// plan the session has right now.
  Future<List<AdaptationRowChange>> rowChanges(
    StoredAdaptationProposal proposal,
  ) async {
    final schedule = await (_db.select(
      _db.scheduledWorkouts,
    )..where((s) => s.id.equals(proposal.sourceScheduleId))).getSingleOrNull();
    if (schedule == null) return const [];
    final current = await PlannedSessionResolver(
      _db,
    ).resolveScheduledWorkout(schedule);
    final after = proposal.proposal.changes
        .firstWhere((c) => c.scheduleId == proposal.sourceScheduleId)
        .plan;
    final names = {
      for (final e in await _db.select(_db.exerciseCatalog).get()) e.id: e.name,
    };
    final changes = <AdaptationRowChange>[];
    for (var i = 0; i < current.exercises.length; i++) {
      if (i >= after.exercises.length) break;
      final before = current.exercises[i].sets.where((s) => !s.isWarmup).length;
      final now = after.exercises[i].workingSetCount;
      if (now == before) continue;
      changes.add(
        AdaptationRowChange(
          name: names[current.exercises[i].exerciseId] ?? 'Exercise',
          before: before,
          after: now,
        ),
      );
    }
    return changes;
  }

  /// Takes an accepted recovery adjustment back, so the session reads from its
  /// program again. One transaction. A session that has been started is left
  /// alone: its sets are already copied.
  Future<void> undoRecoveryAdjustment(int proposalId) =>
      _db.transaction(() async {
        final row = await (_db.select(
          _db.adaptationProposals,
        )..where((p) => p.id.equals(proposalId))).getSingle();
        if (row.decision != AdaptationDecision.accepted.name) {
          return;
        }
        final overrides =
            await (_db.select(_db.adaptationOverrides)..where(
                  (o) => o.proposalId.equals(proposalId) & o.deletedAt.isNull(),
                ))
                .get();
        for (final override in overrides) {
          final target = await (_db.select(
            _db.scheduledWorkouts,
          )..where((s) => s.id.equals(override.scheduleId))).getSingleOrNull();
          if (target != null && target.completedSessionId != null) {
            throw const AdaptationStaleException();
          }
        }
        final now = _clock.now();
        await (_db.update(_db.adaptationOverrides)..where(
              (o) => o.proposalId.equals(proposalId) & o.deletedAt.isNull(),
            ))
            .write(AdaptationOverridesCompanion(deletedAt: Value(now)));
        await (_db.update(
          _db.adaptationProposals,
        )..where((p) => p.id.equals(proposalId))).write(
          AdaptationProposalsCompanion(
            decision: Value(AdaptationDecision.expired.name),
            decidedAt: Value(now),
          ),
        );
      });

  Future<AdaptationProposalData?> _liveRecoveryProposal(int scheduleId) =>
      (_db.select(_db.adaptationProposals).join([
              innerJoin(
                _db.adaptationOverrides,
                _db.adaptationOverrides.proposalId.equalsExp(
                  _db.adaptationProposals.id,
                ),
              ),
            ])
            ..where(
              _db.adaptationProposals.sourceScheduleId.equals(scheduleId) &
                  _db.adaptationProposals.trigger.equals(
                    AdaptationTrigger.lowRecovery.name,
                  ) &
                  _db.adaptationProposals.decision.equals(
                    AdaptationDecision.accepted.name,
                  ) &
                  _db.adaptationProposals.deletedAt.isNull() &
                  _db.adaptationOverrides.deletedAt.isNull(),
            )
            ..orderBy([OrderingTerm.desc(_db.adaptationProposals.id)])
            ..limit(1))
          .map((r) => r.readTable(_db.adaptationProposals))
          .getSingleOrNull();
}
