part of '../sync_service.dart';

/// Who the local database belongs to.
///
/// It is shared by whoever signs in on this device, and the SQLite outbox
/// triggers have no auth context, so an outbox drained after an account switch
/// would push the previous user's rows into the new user's cloud account.
/// Ownership is recorded in `sync_cursors` under a reserved key (no real table
/// is named this, and [SyncService.pullAll] only ever iterates
/// [syncTableOrder], so the row is inert to the rest of the sync path).
extension SyncServiceOwnership on SyncService {
  /// Claims the phone for [userId] without asking: unowned data is adopted and
  /// another account's is wiped through `wipeLocalUserData` (database, photos
  /// and preferences in the app). The web runs this, and a phone once
  /// [inspectLocalOwnership] has found nothing to ask about.
  Future<LocalOwnership> claimLocalDatabaseFor(String userId) async {
    final owner = await _readCursor(_ownerKey);
    if (owner == userId) {
      return LocalOwnership.owned;
    }

    if (owner == null) {
      await _writeCursor(_ownerKey, userId);
      return LocalOwnership.adopted;
    }

    _log(
      'local database owner changed ($owner -> $userId); '
      'wiping previous account local user data, outbox and cursors',
    );
    await switchLocalDataTo(userId);
    return LocalOwnership.switched;
  }

  /// Whose the data on this phone is, without changing anything.
  /// [hasProfile] because the profile lives outside the database.
  Future<LocalOwnershipState> inspectLocalOwnership(
    String userId, {
    required bool hasProfile,
  }) async {
    final owner = await _readCursor(_ownerKey);
    if (owner == userId) return LocalOwnershipState.thisAccount;
    final hasData = hasProfile || await hasLocalUserData(_db);
    if (owner == null) {
      return hasData
          ? LocalOwnershipState.unclaimedData
          : LocalOwnershipState.unclaimedEmpty;
    }
    return hasData
        ? LocalOwnershipState.otherAccountData
        : LocalOwnershipState.otherAccountEmpty;
  }

  /// Moves everything on the phone into [userId]'s account: new ids, a full
  /// re-upload, no wipe.
  ///
  /// Files and preferences are rewritten first, then the database in one
  /// transaction that also records the new owner. Cut off anywhere, the old
  /// owner is still recorded, so the person is asked again and a second run
  /// arrives at the same ids.
  Future<void> adoptLocalData(
    String userId, {
    Future<void> Function()? writePreferenceRows,
  }) async {
    final movedIds = await movedIdsFor(_db, userId);
    await _rewriteOutsideDatabase?.call(movedIds);
    await _db.transaction(() async {
      await applyMovedIds(_db, movedIds);
      await writePreferenceRows?.call();
      // Everything the old account still had queued, and every op the
      // rewrite above fired, goes; then the whole database is queued anew.
      await _db.customUpdate('DELETE FROM pending_sync_ops');
      await _db.customUpdate('DELETE FROM sync_cursors');
      await enqueueAllLocalData(_db, log: _log);
      await _writeCursor(_ownerKey, userId);
    });
    _lastSyncedAt = null;
    _lastRunError = null;
    _log('moved ${movedIds.length} row(s) to a new account');
  }

  /// Wipes the phone and records [userId] as its owner.
  Future<void> switchLocalDataTo(String userId) async {
    await _wipeLocalUserData();
    _lastSyncedAt = null;
    _lastRunError = null;
    await _writeCursor(_ownerKey, userId);
  }

  /// Whether this phone has completed one full pull for its owner. Read from
  /// the cursor rather than [SyncService.initialPullDone], which stays false
  /// until [SyncService.start] has run.
  Future<bool> firstPullCompleted() async =>
      await _readCursor(_initialPullKey) != null;

  /// Re-enqueues every syncable local row so the whole database is pushed to
  /// the cloud again, then drains the outbox.
  ///
  /// Normal operation never needs this: the outbox triggers enqueue rows as
  /// they are written, and the push clears the op once the row lands. It
  /// exists for the case where the *backend itself* changed underneath a
  /// device — the app was repointed at a different Supabase project — so rows
  /// carry a `synced_at` from a project that no longer holds them. Nothing in
  /// the normal path would ever re-push those, and they would stay local
  /// forever.
  ///
  /// Insertion follows [syncTableOrder] so the outbox ids ascend parent-first;
  /// the push orders by `created_at, id`, and every row inserted here shares a
  /// `created_at` second, so id order is what actually decides. That matters
  /// because Postgres rejects a child whose parent is not up yet.
  ///
  /// Returns the number of rows enqueued.
  Future<int> reuploadAllLocalData() async {
    final enqueued = await enqueueAllLocalData(_db, log: _log);
    _log('re-upload enqueued $enqueued row(s)');
    await pushOnce();
    return enqueued;
  }
}
