import 'dart:async';
import 'dart:developer' as developer show log;
import 'dart:math' as math;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:herculex/data/local/local_data_wipe.dart';
import 'package:herculex/data/local/migrations/sync_backfill.dart'
    show isCustomFilteredTableNames;
import 'package:herculex/data/sync/catalogue_ref_prefetcher.dart';
import 'package:herculex/data/sync/sync_backend_service.dart';
import 'package:herculex/data/sync/sync_id_resolver.dart';
import 'package:herculex/data/sync/sync_table_specs.dart';
import 'package:uuid/uuid.dart';

void _log(String message) {
  developer.log(message);
  debugPrint('SyncService: $message');
}

/// After this many consecutive failures an outbox op is quarantined: it stops
/// being retried, stops blocking inbound pulls for its row, and is surfaced
/// as [SyncPhase.error] instead of retrying invisibly forever. With the
/// `min(300, 5 * 2^attempts)` backoff below this is roughly 20 minutes of
/// trying before the user is told something is wrong.
const int maxPushAttempts = 8;

/// Reserved `sync_cursors.entity_type` keys. Every real entry is a plain
/// snake_case table name from [syncTableOrder], so these can't collide, and
/// [SyncService.pullAll] only ever iterates that list — the reserved rows are
/// inert to the rest of the sync path.
const String _ownerKey = '__owner_uid__';
const String _lastSyncedKey = '__last_synced__';
const String _tombstoneKey = '__tombstones__';

/// Written once the first [SyncService.pullAll] for the owning account has
/// fetched every table. Wiped together with the other cursors when the
/// database changes hands, so a new owner starts over.
const String _initialPullKey = '__initial_pull_done__';

/// The Postgres table `record_sync_tombstone()` writes to
/// (`0005_sync_tombstones.sql`). Never pulled as a normal entity — it has no
/// [SyncTableSpec] and no local counterpart.
const String tombstoneTable = 'sync_tombstones';

/// Must match the retention window of the `sync_tombstones_gc` job in
/// `0006_sync_tombstone_retention.sql`. Past this, delta pull can no longer
/// be trusted to have seen every delete, and the client falls back to a full
/// existence reconcile.
const Duration kTombstoneRetention = Duration(days: 90);

/// Slack for clock skew between device and server, and for GC lag.
const Duration _tombstoneSafetyMargin = Duration(days: 7);

/// What [SyncService.claimLocalDatabaseFor] found on this phone.
enum LocalOwnership {
  /// Nobody had signed in here before: what is on the phone was made before
  /// an account existed, and the account adopts it.
  adopted,

  /// This account already owns the data on the phone.
  owned,

  /// A different account owned it. Everything of theirs has been wiped.
  switched,
}

/// Orchestrates Phase 10 cloud sync: drains the `pending_sync_ops` outbox
/// (populated by the triggers in `sync_triggers.dart`, no repository code
/// touched) to Postgres, and pulls remote deltas back into Drift.
///
/// Conflict resolution is last-write-wins on the *server's* `updated_at`
/// (set by a Postgres trigger, never trusted from the client) — see
/// `_pullTable`'s local-wins-while-pending check. Realtime is treated only
/// as a hint to re-run a delta pull, per HANDOFF.md, never applied directly.
class SyncService {
  SyncService({
    required GeneratedDatabase db,
    required SyncBackendService backend,
    Connectivity? connectivity,
    CatalogueRefPrefetcher? cataloguePrefetcher,
    Future<void> Function()? wipeLocalUserData,
  }) : _db = db,
       _backend = backend,
       _resolver = SyncIdResolver(db),
       _connectivity = connectivity ?? Connectivity(),
       _cataloguePrefetcher = cataloguePrefetcher,
       _wipeLocalUserData =
           wipeLocalUserData ?? (() => wipeAllLocalUserData(db));

  final GeneratedDatabase _db;
  final SyncBackendService _backend;
  final SyncIdResolver _resolver;
  final Connectivity _connectivity;

  /// Set where the food catalogue isn't bundled (the web); see
  /// [CatalogueRefPrefetcher].
  final CatalogueRefPrefetcher? _cataloguePrefetcher;

  /// What runs when a different account takes over the phone. The app passes
  /// `LocalAccountWiper.wipe` (database, photos *and* SharedPreferences);
  /// the default clears the database alone, which is all this class can see.
  final Future<void> Function() _wipeLocalUserData;

  String? _userId;
  Timer? _pushTimer;
  Timer? _pullTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  StreamSubscription<String>? _realtimeSub;
  StreamSubscription<Set<TableUpdate>>? _writeSub;
  Timer? _pushDebounce;
  bool _pushing = false;
  bool _pulling = false;

  /// A realtime hint or a resume arrived while a pull was already running;
  /// one more pull follows it, so the change that prompted it is not left
  /// waiting for the 5-minute timer.
  bool _pullAgain = false;
  DateTime? _lastResumeSync;

  /// How long after the last local write a push is attempted. Long enough to
  /// batch a burst of edits (a set being typed, a template being built), short
  /// enough that another device sees the change within moments instead of at
  /// the next 20-second tick.
  static const _writePushDelay = Duration(seconds: 2);

  /// Ignore a second resume this soon after the first: a tab regaining focus
  /// can fire several lifecycle events at once.
  static const _resumeSyncCooldown = Duration(seconds: 10);

  final _stateController = StreamController<SyncState>.broadcast();
  SyncState _state = const SyncState(phase: SyncPhase.disabled);
  String? _lastRunError;

  final _initialPullController = StreamController<bool>.broadcast();
  bool _initialPullDone = false;

  /// Set by [_pullTable] when the backend fetch itself failed (offline, auth,
  /// server error) as opposed to a row that would not apply locally.
  bool _fetchFailedThisCycle = false;

  /// Whether this local database has completed one full pull for the
  /// signed-in account. A browser starts empty, so the web app waits for this
  /// before showing the account or letting startup code write defaults that
  /// would duplicate rows still on their way down. Seeded on every listen.
  Stream<bool> get initialPullDoneStream async* {
    yield _initialPullDone;
    yield* _initialPullController.stream;
  }

  bool get initialPullDone => _initialPullDone;

  void _setInitialPullDone(bool done) {
    if (_initialPullDone == done) {
      return;
    }
    _initialPullDone = done;
    if (!_initialPullController.isClosed) {
      _initialPullController.add(done);
    }
  }

  /// The last error from a push or pull attempt, and whether a cycle has
  /// completed cleanly — this is the only thing the UI is allowed to derive a
  /// "synced" claim from (RB-02: never report success without the backend
  /// having actually acknowledged the write).
  SyncState get state => _state;

  /// Seeded with the current [state], so a late listener (the Riverpod
  /// `StreamProvider` in `providers.dart`, for instance) doesn't sit blank
  /// until the next sync tick.
  Stream<SyncState> get stateStream async* {
    yield _state;
    yield* _stateController.stream;
  }

  void _emit(SyncState next) {
    if (next == _state) {
      return;
    }
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  /// Recomputes [state] from the outbox plus the outcome of whatever just
  /// ran. [syncing] marks work in flight; [error] is a failure from this
  /// cycle; [cleanCycle] means a push or pull round-trip completed without
  /// throwing (which is what lets the phase reach [SyncPhase.synced]).
  Future<void> _refreshState({
    bool syncing = false,
    String? error,
    bool cleanCycle = false,
  }) async {
    if (_userId == null || !_backend.isConfigured) {
      _emit(const SyncState(phase: SyncPhase.disabled));
      return;
    }

    if (error != null) {
      _lastRunError = error;
    }

    final counts = await _db
        .customSelect(
          'SELECT '
          '(SELECT COUNT(*) FROM pending_sync_ops) AS total, '
          '(SELECT COUNT(*) FROM pending_sync_ops WHERE attempts >= ?) AS quarantined, '
          '(SELECT last_error FROM pending_sync_ops WHERE attempts >= ? '
          'ORDER BY attempts DESC LIMIT 1) AS quarantined_error',
          variables: [Variable(maxPushAttempts), Variable(maxPushAttempts)],
        )
        .getSingle();
    final total = counts.data['total'] as int;
    final quarantined = counts.data['quarantined'] as int;
    final quarantinedError = counts.data['quarantined_error'] as String?;

    if (cleanCycle && quarantined == 0) {
      _lastRunError = null;
    }

    final SyncPhase phase;
    if (quarantined > 0) {
      phase = SyncPhase.error;
    } else if (syncing) {
      phase = SyncPhase.syncing;
    } else if (total > 0) {
      // Queued work already says "not synced yet" without crying wolf: a push
      // that failed once is still going to be retried, and [lastError] carries
      // the detail for anyone who wants it.
      phase = SyncPhase.pending;
    } else if (!cleanCycle && _lastRunError != null) {
      // Nothing queued, yet the cycle still failed — a pull error. An empty
      // outbox must not be allowed to read as "synced" here; that inference is
      // the whole of RB-02.
      phase = SyncPhase.error;
    } else if (cleanCycle || _lastSyncedAt != null) {
      phase = SyncPhase.synced;
    } else {
      phase = SyncPhase.pending;
    }

    if (cleanCycle && total == 0 && quarantined == 0) {
      _lastSyncedAt = DateTime.now();
      await _writeCursor(_lastSyncedKey, _lastSyncedAt!.toIso8601String());
    }

    _emit(
      SyncState(
        phase: phase,
        pendingCount: total,
        quarantinedCount: quarantined,
        lastSyncedAt: _lastSyncedAt,
        lastError: quarantinedError ?? _lastRunError,
      ),
    );
  }

  DateTime? _lastSyncedAt;

  /// Callers that don't need to wait (e.g. the `ref.listen` sign-in hook in
  /// `providers.dart`) can call this without awaiting — it's still safe to
  /// await when the caller needs the initial sync to actually finish first
  /// (tests, in particular: awaiting removes the race that otherwise exists
  /// between an unawaited kick-off here and an explicit `pushOnce()`/
  /// `pullAll()` call made right after `start()` returns).
  Future<void> start(String userId) async {
    if (_userId == userId) {
      return;
    }
    // A different uid arriving while one is active would otherwise install a
    // second set of timers and subscriptions on top of the first.
    if (_userId != null) {
      await stop();
    }

    if (!_backend.isConfigured) {
      // No backend in this build — stay honest rather than idling in a state
      // the UI would render as "synced".
      _emit(const SyncState(phase: SyncPhase.disabled));
      return;
    }

    await claimLocalDatabaseFor(userId);
    _userId = userId;
    _lastSyncedAt = await _readLastSyncedAt();
    _setInitialPullDone(await _readCursor(_initialPullKey) != null);

    // Every periodic/on-change kick goes through [_fireAndLog] rather than
    // dropping the Future on the floor. `pushOnce` and `pullAll` are both
    // `try { } finally { }` with no `catch`, so a throw from anywhere outside
    // their inner try blocks — `_refreshState`'s customSelect, or
    // `_applyPulledRow`, which is called outside the `_backend.pull` try —
    // used to escape into a Timer callback as an uncaught async error, once
    // every 20 seconds, invisible to everything except the console.
    _pushTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _fireAndLog('push', pushOnce),
    );
    _pullTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _fireAndLog('pull', pullAll),
    );
    _connectivitySub = _connectivity.onConnectivityChanged.listen((results) {
      if (!results.contains(ConnectivityResult.none)) {
        _fireAndLog('push', pushOnce);
        _fireAndLog('pull', pullAll);
      }
    });
    _realtimeSub = _backend
        .realtimeHints([...syncTableOrder, tombstoneTable], userId: userId)
        // Routed through [pullAll] rather than straight into [_pullTable] so
        // a hint landing mid-cycle can't interleave writes with the running
        // pull and race its cursor upsert — the `_pulling` guard defers it
        // to one follow-up pull (`_pullAgain`) instead of dropping it.
        .listen((_) => pullAll());
    // Any local write may have filled the outbox (the SQLite triggers do it,
    // so there is no hook closer than the table-update stream). Push soon
    // after the last one rather than at the next 20-second tick.
    _writeSub = _db.tableUpdates().listen((_) => _schedulePush());

    await pushOnce();
    await pullAll();
  }

  Future<void> stop() async {
    _userId = null;
    _pushTimer?.cancel();
    _pullTimer?.cancel();
    _pushDebounce?.cancel();
    _pushTimer = null;
    _pullTimer = null;
    _pushDebounce = null;
    _pullAgain = false;
    _lastResumeSync = null;
    await _connectivitySub?.cancel();
    await _realtimeSub?.cancel();
    await _writeSub?.cancel();
    _connectivitySub = null;
    _realtimeSub = null;
    _writeSub = null;
    _lastSyncedAt = null;
    _lastRunError = null;
    _backend.dispose();
    // A cycle already in flight finishes (its rows are dropped, see
    // [_pullTable]) before the caller wipes the phone under it. Bounded, so a
    // request that never answers cannot hold a sign-out hostage.
    for (var i = 0; i < 500 && (_pulling || _pushing); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    _setInitialPullDone(false);
    _emit(const SyncState(phase: SyncPhase.disabled));
  }

  /// Releases the state stream. Separate from [stop] because
  /// `syncServiceProvider` stops the service on every sign-out but only
  /// disposes it when the provider itself goes away.
  Future<void> dispose() async {
    await stop();
    await _stateController.close();
    await _initialPullController.close();
  }

  // ── Local-database ownership ───────────────────────────────────────────

  /// The local database is shared by whoever signs in on this device, and the
  /// SQLite outbox triggers have no auth context — so an outbox drained after
  /// an account switch would push the previous user's rows into the new
  /// user's cloud account under the new `user_id`. Ownership is recorded in
  /// `sync_cursors` under a reserved key (no real table is named this, and
  /// [pullAll] only ever iterates [syncTableOrder], so the row is inert to
  /// the rest of the sync path).
  ///
  /// On a uid change (`owner != null && owner != userId`), everything of the
  /// previous account is wiped through [_wipeLocalUserData] (database, photos
  /// and preferences in the app) so the incoming user never sees or
  /// accidentally syncs it. When `owner == null` (first sign-in from
  /// guest/offline mode), local data is preserved and claimed by [userId].
  ///
  /// Public, and idempotent, so the session coordinator can finish the claim
  /// and the wipe before the preferences bridge attaches or the router lets
  /// the person in; [start] repeats it and finds nothing left to do.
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
    await _wipeLocalUserData();
    _lastSyncedAt = null;
    _lastRunError = null;
    await _writeCursor(_ownerKey, userId);
    return LocalOwnership.switched;
  }

  /// Whether this phone has completed one full pull for its owner. Read from
  /// the cursor rather than [initialPullDone], which stays false until
  /// [start] has run.
  Future<bool> firstPullCompleted() async =>
      await _readCursor(_initialPullKey) != null;

  /// Unquarantines any failed ops, clears any prior run error, and triggers an
  /// immediate push + pull cycle.
  Future<void> retryAll() async {
    final userId = _userId;
    if (userId == null || !_backend.isConfigured) {
      return;
    }
    _log('retryAll: unquarantining pending ops and forcing push + pull');
    await _db.customUpdate(
      'UPDATE pending_sync_ops SET attempts = 0, last_error = NULL, next_retry_at = NULL',
    );
    _lastRunError = null;
    await pushOnce();
    await pullAll();
  }

  /// Re-enqueues every syncable local row so the whole database is pushed to
  /// the cloud again, then drains the outbox.
  ///
  /// Normal operation never needs this: the outbox triggers enqueue rows as
  /// they are written, and [_pushOne] clears the op once the row lands. It
  /// exists for the case where the *backend itself* changed underneath a
  /// device — the app was repointed at a different Supabase project — so rows
  /// carry a `synced_at` from a project that no longer holds them. Nothing in
  /// the normal path would ever re-push those, and they would stay local
  /// forever.
  ///
  /// The `WHERE` clauses mirror the trigger guards in `sync_triggers.dart`
  /// exactly: rows with no `sync_uuid` are not syncable, and the catalogue
  /// tables only ever push their `is_custom` rows — enqueueing a seeded
  /// catalogue row would send both catalogue columns null and be rejected by
  /// the Postgres check constraint (see `0007_catalogue_is_custom.sql`).
  ///
  /// Insertion follows [syncTableOrder] so the outbox ids ascend parent-first;
  /// [pushOnce] orders by `created_at, id`, and every row inserted here shares
  /// a `created_at` second, so id order is what actually decides. That matters
  /// because Postgres rejects a child whose parent is not up yet.
  ///
  /// Returns the number of rows enqueued.
  Future<int> reuploadAllLocalData() async {
    var enqueued = 0;
    for (final table in syncTableOrder) {
      // `recipes` is in the is_custom list for documentation but has no such
      // column — every recipe is user-authored. Same carve-out as the triggers.
      final isCustomGuard =
          (isCustomFilteredTableNames.contains(table) && table != 'recipes')
          ? ' AND is_custom = 1'
          : '';
      try {
        final result = await _db.customUpdate(
          'INSERT INTO pending_sync_ops (entity_type, entity_id, operation, created_at) '
          "SELECT ?, sync_uuid, 'upsert', strftime('%s','now') "
          'FROM $table WHERE sync_uuid IS NOT NULL$isCustomGuard '
          'ON CONFLICT(entity_type, entity_id) DO UPDATE SET '
          "operation = 'upsert', created_at = excluded.created_at, "
          'attempts = 0, last_error = NULL, next_retry_at = NULL',
          variables: [Variable(table)],
        );
        enqueued += result;
      } catch (e) {
        // One unsyncable table must not abort the whole re-upload; the rest of
        // the database is still worth getting up.
        _log('re-upload could not enqueue $table: $e');
      }
    }
    _log('re-upload enqueued $enqueued row(s)');
    await pushOnce();
    return enqueued;
  }

  Future<DateTime?> _readLastSyncedAt() async {
    final raw = await _readCursor(_lastSyncedKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<String?> _readCursor(String key) async {
    final row = await _db
        .customSelect(
          'SELECT cursor_iso FROM sync_cursors WHERE entity_type = ?',
          variables: [Variable(key)],
        )
        .getSingleOrNull();
    return row?.data['cursor_iso'] as String?;
  }

  Future<void> _writeCursor(String key, String value) async {
    await _db.customUpdate(
      'INSERT INTO sync_cursors (entity_type, cursor_iso) VALUES (?, ?) '
      'ON CONFLICT(entity_type) DO UPDATE SET cursor_iso = excluded.cursor_iso',
      variables: [Variable(key), Variable(value)],
    );
  }

  /// Runs a fire-and-forget sync pass without letting a throw escape into
  /// the Timer callback that started it. Records the failure the same way a
  /// caught pull/push error is recorded, so it reaches [state] and the error
  /// log instead of the void.
  void _fireAndLog(String label, Future<void> Function() body) {
    unawaited(
      body().catchError((Object e, StackTrace st) {
        _lastRunError = e.toString();
        _log('SyncService $label pass threw: $e\n$st');
      }),
    );
  }

  // ── Push ───────────────────────────────────────────────────────────────

  Future<void> pushOnce() async {
    final userId = _userId;
    if (userId == null || _pushing) {
      return;
    }
    _pushing = true;
    try {
      await _refreshState(syncing: true);
      final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final ops = await _db
          .customSelect(
            // `id ASC` is not decoration: the outbox triggers stamp
            // `created_at` with `strftime('%s','now')`, so a parent and its
            // child enqueued in the same second tie. Postgres FKs require the
            // parent row first, and ordering within a tie is otherwise
            // whatever the query plan happens to produce.
            //
            // This orders by *enqueue* order, which is not the same as
            // dependency order: re-editing an already-pending parent moves
            // its `created_at` past its child's (the trigger's `ON CONFLICT
            // … SET created_at = excluded.created_at`), so the child can
            // still be attempted first. That case self-heals — the child's
            // FK violation is a normal push failure, the parent goes up in
            // the same cycle, and the retry succeeds — but it does mean a
            // brief `pending` blip rather than a clean cycle.
            'SELECT * FROM pending_sync_ops '
            'WHERE attempts < ? '
            'AND (next_retry_at IS NULL OR next_retry_at <= ?) '
            'ORDER BY created_at ASC, id ASC',
            variables: [Variable(maxPushAttempts), Variable(nowSeconds)],
          )
          .get();
      var clean = true;
      for (final op in ops) {
        if (!await _pushOne(op.data, userId)) {
          clean = false;
        }
      }
      await _refreshState(cleanCycle: clean);
    } finally {
      _pushing = false;
    }
  }

  /// Returns whether the op was acknowledged by the backend and removed from
  /// the outbox.
  Future<bool> _pushOne(Map<String, dynamic> op, String userId) async {
    final table = op['entity_type'] as String;
    final entityId = op['entity_id'] as String;
    final operation = op['operation'] as String;
    final opId = op['id'] as int;

    try {
      if (operation == 'delete') {
        await _backend.delete(table, entityId);
      } else {
        final row = await _db
            .customSelect(
              'SELECT * FROM $table WHERE sync_uuid = ?',
              variables: [Variable(entityId)],
            )
            .getSingleOrNull();
        if (row != null) {
          await _ensureParentsPushed(table, row.data, userId);
          final payload = await _buildRemotePayload(table, row.data, userId);
          await _backend.upsert(table, payload);
          final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          await _db.customUpdate(
            'UPDATE $table SET synced_at = ? WHERE sync_uuid = ?',
            variables: [Variable(nowSeconds), Variable(entityId)],
            updates: {},
          );
        }
        // else: row is gone locally (e.g. hard-deleted after enqueue but
        // before push) — nothing left to push; fall through to ack removal.
      }
      await _db.customUpdate(
        'DELETE FROM pending_sync_ops WHERE id = ?',
        variables: [Variable(opId)],
      );
      return true;
    } on SyncBackendException catch (e) {
      // A duplicate key is not a failure under last-write-wins — the row is
      // already there. Acknowledge the op rather than burning eight attempts
      // proving it.
      if (e.kind == SyncErrorKind.conflict) {
        await _db.customUpdate(
          'DELETE FROM pending_sync_ops WHERE id = ?',
          variables: [Variable(opId)],
        );
        return true;
      }

      // An expired JWT is not this op's fault and no number of retries fixes
      // it, so it must not consume an attempt: before this branch existed,
      // one expired token quarantined the whole outbox in ~20 minutes. Nudge
      // a refresh and come back to the same op with its attempt count
      // untouched.
      if (e.kind == SyncErrorKind.auth) {
        final nextRetry =
            DateTime.now()
                .add(const Duration(seconds: 30))
                .millisecondsSinceEpoch ~/
            1000;
        await _db.customUpdate(
          'UPDATE pending_sync_ops '
          'SET last_error = ?, next_retry_at = ?, user_id = ? WHERE id = ?',
          variables: [
            Variable(e.toString()),
            Variable(nextRetry),
            Variable(userId),
            Variable(opId),
          ],
          updates: {},
        );
        _lastRunError = e.toString();
        _log('SyncService push deferred for $table/$entityId (auth): $e');
        return false;
      }

      // The remote schema is missing a column or a table this payload names,
      // which means a file in supabase/migrations/ has not been applied.
      // Retrying cannot fix that, and eight quiet retries is exactly how the
      // v33/v34/v37 regressions stayed invisible for weeks — quarantine at
      // once, with the cause in `last_error`.
      final isSchema = e.kind == SyncErrorKind.schema;
      final attempts = isSchema
          ? maxPushAttempts
          : (op['attempts'] as int? ?? 0) + 1;
      final delaySeconds = math.min(300, 5 * (1 << math.min(attempts, 6)));
      final nextRetry =
          DateTime.now()
              .add(Duration(seconds: delaySeconds))
              .millisecondsSinceEpoch ~/
          1000;
      if (isSchema) {
        _log(
          'SyncService quarantined $table/$entityId immediately — remote '
          'schema is missing what the payload names. An unapplied migration '
          'in supabase/migrations/ is the usual cause: $e',
        );
      }
      // `user_id` is stamped here rather than by the SQLite trigger, which
      // has no auth context — it is forensic only (ownership is enforced by
      // `claimLocalDatabaseFor`), so a quarantined op can be traced to the
      // account that produced it.
      await _db.customUpdate(
        'UPDATE pending_sync_ops '
        'SET attempts = ?, last_error = ?, next_retry_at = ?, user_id = ? '
        'WHERE id = ?',
        variables: [
          Variable(attempts),
          Variable(e.toString()),
          Variable(nextRetry),
          Variable(userId),
          Variable(opId),
        ],
        updates: {},
      );
      _lastRunError = e.toString();
      if (attempts >= maxPushAttempts && !isSchema) {
        _log(
          'SyncService quarantined $table/$entityId after $attempts attempts: $e',
        );
      } else if (!isSchema) {
        _log(
          'SyncService push failed for $table/$entityId (attempt $attempts): $e',
        );
      }
      return false;
    } catch (e) {
      // Anything the backend did not classify (a local Drift failure while
      // building the payload, say). Same backoff as before.
      final attempts = (op['attempts'] as int? ?? 0) + 1;
      final delaySeconds = math.min(300, 5 * (1 << math.min(attempts, 6)));
      final nextRetry =
          DateTime.now()
              .add(Duration(seconds: delaySeconds))
              .millisecondsSinceEpoch ~/
          1000;
      await _db.customUpdate(
        'UPDATE pending_sync_ops '
        'SET attempts = ?, last_error = ?, next_retry_at = ?, user_id = ? '
        'WHERE id = ?',
        variables: [
          Variable(attempts),
          Variable(e.toString()),
          Variable(nextRetry),
          Variable(userId),
          Variable(opId),
        ],
        updates: {},
      );
      _lastRunError = e.toString();
      _log(
        'SyncService push failed for $table/$entityId (attempt $attempts): $e',
      );
      return false;
    }
  }

  /// Clears the quarantine on every outbox op and schedules them for the next
  /// cycle.
  ///
  /// Quarantine is permanent by design — `pushOnce` filters on
  /// `attempts < maxPushAttempts`, so a quarantined op is never retried, not
  /// even after the app restarts. That is right for a genuinely broken row
  /// and wrong for the common case: an unapplied migration quarantines every
  /// row of a table, and once the migration lands there was, until now, no
  /// way to get those rows moving again short of editing the database by
  /// hand. Called from Profile -> Sync diagnostics, and the thing to run
  /// after every `supabase db push`.
  ///
  /// Returns how many ops were released. Deliberately does NOT push them
  /// itself: the caller decides when, and a fire-and-forget push from here
  /// would race the next `pushOnce` through the `_pushing` guard.
  Future<int> retryQuarantined() async {
    final released = await _db.customUpdate(
      'UPDATE pending_sync_ops '
      'SET attempts = 0, next_retry_at = NULL '
      'WHERE attempts >= ?',
      variables: [Variable(maxPushAttempts)],
      updates: {},
    );
    if (released > 0) {
      _log('SyncService released $released quarantined op(s)');
      await _refreshState();
    }
    return released;
  }

  /// Builds the Postgres-shaped payload for one local row: renames columns
  /// that need it, resolves FK fields via [SyncIdResolver], converts
  /// DateTime columns from local epoch-seconds to ISO 8601, and drops
  /// columns with no remote counterpart. Every remaining column is assumed
  /// to already match its remote name 1:1 (true by construction — the
  /// Postgres schema was generated directly from `tables.dart`).
  Future<Map<String, dynamic>> _buildRemotePayload(
    String table,
    Map<String, dynamic> row,
    String userId,
  ) async {
    final spec = syncTableSpecsByName[table]!;
    final remote = <String, dynamic>{'id': row['sync_uuid'], 'user_id': userId};
    final consumed = <String>{
      'id',
      'sync_uuid',
      'updated_at',
      'synced_at',
      ...spec.localOnlyColumns,
    };

    for (final entry in spec.columnRenames.entries) {
      remote[entry.value] = row[entry.key];
      consumed.add(entry.key);
    }

    for (final fk in spec.fkFields) {
      if (fk is SimpleFk) {
        consumed.add(fk.localColumn);
        final localId = row[fk.localColumn] as int?;
        remote[fk.remoteColumn] = localId == null
            ? null
            : await _resolver.localIdToSyncUuid(fk.parentTable, localId);
      } else if (fk is CatalogueFk) {
        consumed.add(fk.localColumn);
        final localId = row[fk.localColumn] as int?;
        if (localId == null) {
          remote[fk.remoteUuidColumn] = null;
          remote[fk.remoteNaturalKeyColumn] = null;
        } else {
          final (uuid, naturalKey) = await _resolver.resolveCatalogueRefForPush(
            localTable: fk.parentTable,
            localId: localId,
            naturalKeyColumn: fk.naturalKeyColumn,
            isCustomColumn: fk.isCustomColumn,
          );
          remote[fk.remoteUuidColumn] = uuid;
          remote[fk.remoteNaturalKeyColumn] = naturalKey;
        }
      } else if (fk is BandFk) {
        consumed.add(fk.localColumn);
        final localId = row[fk.localColumn] as int?;
        if (localId == null) {
          remote['band_id'] = null;
          remote['band_color'] = null;
          remote['band_tension_kg'] = null;
        } else {
          final (uuid, color, tension) = await _resolver.resolveBandRefForPush(
            localId,
          );
          remote['band_id'] = uuid;
          remote['band_color'] = color;
          remote['band_tension_kg'] = tension;
        }
      }
    }

    for (final entry in row.entries) {
      if (consumed.contains(entry.key)) {
        continue;
      }
      remote[entry.key] = entry.value;
    }

    for (final dtCol in [...spec.dateTimeColumns, 'deleted_at']) {
      if (remote.containsKey(dtCol)) {
        remote[dtCol] = _epochToIso(remote[dtCol]);
      }
    }

    return remote;
  }

  /// Before pushing a child row to Postgres, ensures any local parent rows it
  /// references via FK are already upserted to the remote backend so Postgres
  /// FK constraints (e.g. food_entries -> foods) are never violated.
  Future<void> _ensureParentsPushed(
    String table,
    Map<String, dynamic> row,
    String userId,
  ) async {
    final spec = syncTableSpecsByName[table];
    if (spec == null) {
      return;
    }

    for (final fk in spec.fkFields) {
      if (fk is SimpleFk) {
        final localId = row[fk.localColumn] as int?;
        if (localId != null) {
          await _pushParentIfUnsynced(fk.parentTable, localId, userId);
        }
      } else if (fk is CatalogueFk) {
        final localId = row[fk.localColumn] as int?;
        if (localId != null) {
          await _pushParentIfUnsynced(fk.parentTable, localId, userId);
        }
      } else if (fk is BandFk) {
        final localId = row[fk.localColumn] as int?;
        if (localId != null) {
          await _pushParentIfUnsynced('bands', localId, userId);
        }
      }
    }
  }

  Future<void> _pushParentIfUnsynced(
    String parentTable,
    int parentLocalId,
    String userId,
  ) async {
    final spec = syncTableSpecsByName[parentTable];
    if (spec == null) {
      return;
    }

    final isCustomFiltered =
        isCustomFilteredTableNames.contains(parentTable) &&
        parentTable != 'recipes';
    final isCustomGuard = isCustomFiltered ? ' AND is_custom = 1' : '';

    final parentRow = await _db
        .customSelect(
          'SELECT * FROM $parentTable WHERE id = ?$isCustomGuard',
          variables: [Variable(parentLocalId)],
        )
        .getSingleOrNull();

    if (parentRow == null) {
      return;
    }

    var parentUuid = parentRow.data['sync_uuid'] as String?;
    if (parentUuid == null) {
      parentUuid = const Uuid().v4();
      await _db.customUpdate(
        'UPDATE $parentTable SET sync_uuid = ? WHERE id = ?',
        variables: [Variable(parentUuid), Variable(parentLocalId)],
        updates: {},
      );
    }

    // Recursively ensure any grandparent tables are pushed first
    await _ensureParentsPushed(parentTable, parentRow.data, userId);

    final payload = await _buildRemotePayload(parentTable, {
      ...parentRow.data,
      'sync_uuid': parentUuid,
    }, userId);
    await _backend.upsert(parentTable, payload);

    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await _db.customUpdate(
      'UPDATE $parentTable SET synced_at = ? WHERE sync_uuid = ?',
      variables: [Variable(nowSeconds), Variable(parentUuid)],
      updates: {},
    );

    await _db.customUpdate(
      'DELETE FROM pending_sync_ops WHERE entity_type = ? AND entity_id = ?',
      variables: [Variable(parentTable), Variable(parentUuid)],
    );
  }

  // ── Pull ───────────────────────────────────────────────────────────────

  /// Catches up after the app (or a browser tab) comes back to the
  /// foreground: realtime hints sent while it was away are never replayed, so
  /// without this a phone could wait up to 5 minutes to see a web edit.
  Future<void> syncOnResume() async {
    if (_userId == null) {
      return;
    }
    final now = DateTime.now();
    final last = _lastResumeSync;
    if (last != null && now.difference(last) < _resumeSyncCooldown) {
      return;
    }
    _lastResumeSync = now;
    await pushOnce();
    await pullAll();
  }

  void _schedulePush() {
    if (_userId == null) {
      return;
    }
    _pushDebounce?.cancel();
    _pushDebounce = Timer(_writePushDelay, () => _fireAndLog('push', pushOnce));
  }

  Future<void> pullAll() async {
    final userId = _userId;
    if (userId == null) {
      return;
    }
    if (_pulling) {
      _pullAgain = true;
      return;
    }
    _pulling = true;
    _fetchFailedThisCycle = false;
    try {
      await _refreshState(syncing: true);
      // Tombstones FIRST. A hard-deleted row cannot appear in any row pull, so
      // every row [_pullTable] returns exists remotely *right now* — row pulls
      // are therefore always fresher than any tombstone and have to be applied
      // last, where they win. Reversing this order deletes rows that were
      // re-created after the tombstone was written.
      final tombstonesPulled = await _pullTombstones(userId);
      var clean = tombstonesPulled;
      for (final table in syncTableOrder) {
        if (_userId != userId) {
          break;
        }
        if (!await _pullTable(table, userId)) {
          clean = false;
        }
      }
      // Every table reached the server, so the account is here. A row that
      // failed to apply locally doesn't hold this back — it is retried on
      // every cycle and surfaced through [state] — but a failed fetch does,
      // or a browser could open an account that is only half downloaded.
      if (!_initialPullDone &&
          tombstonesPulled &&
          !_fetchFailedThisCycle &&
          _userId == userId) {
        await _writeCursor(
          _initialPullKey,
          DateTime.now().toUtc().toIso8601String(),
        );
        _setInitialPullDone(true);
      }
      await _refreshState(cleanCycle: clean);
    } finally {
      _pulling = false;
      if (_pullAgain) {
        _pullAgain = false;
        if (_userId != null) {
          _fireAndLog('pull', pullAll);
        }
      }
    }
  }

  /// Returns whether the table's delta pull completed without error.
  Future<bool> _pullTable(String table, String userId) async {
    final spec = syncTableSpecsByName[table];
    if (spec == null) {
      return true;
    }

    final cursorRow = await _db
        .customSelect(
          'SELECT cursor_iso FROM sync_cursors WHERE entity_type = ?',
          variables: [Variable(table)],
        )
        .getSingleOrNull();
    final since = cursorRow == null
        ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
        : DateTime.parse(cursorRow.data['cursor_iso'] as String);

    List<Map<String, dynamic>> remoteRows;
    try {
      remoteRows = await _backend.pull(table, userId: userId, since: since);
    } catch (e) {
      // Surfaced through [state] as well as the log — a silently swallowed
      // pull failure is exactly the "looks synced, isn't" behavior RB-02 is
      // about.
      _lastRunError = e.toString();
      _fetchFailedThisCycle = true;
      _log('SyncService pull failed for $table: $e');
      return false;
    }
    if (remoteRows.isEmpty) {
      return true;
    }
    // The account changed while the answer was on its way (a slow first pull,
    // then a sign-out and a different account's claim and wipe): these rows and
    // their cursor belong to the previous account and must not land in the
    // phone the new one is about to pull into.
    if (_userId != userId) {
      return false;
    }
    if (!await _prefetchCatalogueRefs(spec, remoteRows)) {
      return false;
    }
    if (_userId != userId) {
      return false;
    }

    var latest = since;
    var failed = false;
    // One transaction per table: a first pull can be thousands of rows, and
    // on the web every separate write is its own commit to the browser's
    // storage. Rows are still applied one by one inside it.
    await _db.transaction(() async {
      for (final remoteRow in remoteRows) {
        try {
          await _applyPulledRow(table, spec, remoteRow);
        } catch (e) {
          // A row the local schema rejects (a constraint Postgres doesn't
          // share, a parent that hasn't arrived) used to escape from here and
          // abort the pull of this table *and every table after it*, on every
          // cycle. Now only this table's cursor stops short of the row, so it
          // is retried next time, and the rest of the account keeps syncing.
          if (!failed) {
            _lastRunError = 'Could not apply a $table row: $e';
            _log(
              'SyncService could not apply $table row ${remoteRow['id']}: $e',
            );
          }
          failed = true;
          continue;
        }
        if (failed) {
          continue;
        }
        final updatedAt = DateTime.tryParse(
          remoteRow['updated_at'] as String? ?? '',
        );
        if (updatedAt != null && updatedAt.isAfter(latest)) {
          latest = updatedAt;
        }
      }
    });

    await _writeCursor(table, latest.toIso8601String());
    return !failed;
  }

  /// Makes sure every catalogue food the pulled [rows] point at is local
  /// before they are applied — otherwise the reference would resolve to no
  /// food at all. A no-op where the catalogue is bundled. Returns false (and
  /// counts as a failed fetch, so the cursor stays put and the account isn't
  /// marked restored) when the foods could not be fetched.
  Future<bool> _prefetchCatalogueRefs(
    SyncTableSpec spec,
    List<Map<String, dynamic>> rows,
  ) async {
    final prefetcher = _cataloguePrefetcher;
    if (prefetcher == null) {
      return true;
    }
    final refs = <String>{
      for (final fk in spec.fkFields)
        if (fk is CatalogueFk && fk.parentTable == 'foods')
          for (final row in rows)
            if (row[fk.remoteNaturalKeyColumn] case final String ref) ref,
    };
    if (refs.isEmpty) {
      return true;
    }
    try {
      await prefetcher.ensureFoods(refs);
      return true;
    } catch (e) {
      _lastRunError = 'Could not fetch catalogue foods for ${spec.table}: $e';
      _fetchFailedThisCycle = true;
      _log('SyncService catalogue prefetch failed for ${spec.table}: $e');
      return false;
    }
  }

  // ── Tombstones (hard deletes made on another device) ───────────────────

  /// Drains new tombstones and applies them as local deletes. Returns whether
  /// the pass completed without error.
  Future<bool> _pullTombstones(String userId) async {
    final cursorIso = await _readCursor(_tombstoneKey);

    if (cursorIso == null) {
      // First sync on this device: nothing local can predate the account's
      // tombstones in a way that matters, so start the cursor at now rather
      // than replaying the whole retention window as no-op deletes.
      await _writeCursor(
        _tombstoneKey,
        DateTime.now().toUtc().toIso8601String(),
      );
      return true;
    }

    final since = DateTime.parse(cursorIso);
    if (DateTime.now().toUtc().difference(since) >
        kTombstoneRetention - _tombstoneSafetyMargin) {
      return _fullReconcile(userId);
    }

    final seen = <String>{};
    final batch = <Map<String, dynamic>>[];
    try {
      var page = await _backend.pullTombstones(userId: userId, since: since);
      while (page.isNotEmpty) {
        for (final tombstone in page) {
          final key = '${tombstone['entity_type']}/${tombstone['entity_id']}';
          if (seen.add(key)) {
            batch.add(tombstone);
          }
        }
        if (page.length < tombstonePageSize) {
          break;
        }
        // Re-request the last page's final timestamp inclusively and dedupe in
        // memory, so a group of tombstones sharing one `deleted_at` (every
        // cascading delete produces one) is never cut in half by the page
        // boundary. The *persisted* cursor stays strict — an inclusive
        // persisted cursor would re-apply the boundary tombstone on every pull
        // forever, killing any row later resurrected under the same uuid.
        page = await _backend.pullTombstones(
          userId: userId,
          since: DateTime.parse(page.last['deleted_at'] as String),
          inclusive: true,
        );
      }
    } catch (e) {
      _lastRunError = e.toString();
      _log('SyncService tombstone pull failed: $e');
      return false;
    }

    if (batch.isEmpty) {
      return true;
    }
    // The account changed while the answer was on its way.
    if (_userId != userId) {
      return false;
    }

    final appliedThrough = await _applyTombstoneBatch(batch);
    if (appliedThrough != null) {
      await _writeCursor(
        _tombstoneKey,
        appliedThrough.toUtc().toIso8601String(),
      );
    }
    // A batch that stopped early left the cursor behind the failure, so the
    // blocked tombstone is retried on the next pull rather than lost.
    return appliedThrough != null &&
        appliedThrough ==
            DateTime.parse(batch.last['deleted_at'] as String).toUtc();
  }

  /// Applies a tombstone batch inside one transaction and returns the newest
  /// `deleted_at` that was fully applied (null if none were).
  Future<DateTime?> _applyTombstoneBatch(
    List<Map<String, dynamic>> batch,
  ) async {
    final rank = {
      for (var i = 0; i < syncTableOrder.length; i++) syncTableOrder[i]: i,
    };
    final ordered =
        batch
            // `entity_type` is network input about to be interpolated into
            // `DELETE FROM $table`. Whitelisting it against the known table
            // list is what keeps that safe — and it also makes this build
            // forward-compatible with a server that starts tombstoning a table
            // this version has never heard of.
            .where((t) => rank.containsKey(t['entity_type']))
            .toList()
          ..sort((a, b) {
            final byTime = (a['deleted_at'] as String).compareTo(
              b['deleted_at'] as String,
            );
            if (byTime != 0) {
              return byTime;
            }
            // Children before parents within one delete transaction: local FKs
            // include RESTRICT edges (set_bands -> bands, food_entries ->
            // foods, ...) where deleting the parent first throws.
            return rank[b['entity_type']]!.compareTo(rank[a['entity_type']]!);
          });

    DateTime? appliedThrough;
    await _db.transaction(() async {
      // Drift serializes every query on the executor for the duration of a
      // transaction, so no unrelated repository write can land between this
      // read and the purge below — every outbox row created inside this window
      // is, by construction, an echo of a delete we just applied.
      final watermark =
          (await _db
                      .customSelect(
                        'SELECT COALESCE(MAX(id), 0) AS max_id FROM pending_sync_ops',
                      )
                      .getSingle())
                  .data['max_id']
              as int;

      for (final tombstone in ordered) {
        final table = tombstone['entity_type'] as String;
        final id = tombstone['entity_id'] as String;

        // Same local-wins-while-pending rule as [_applyPulledRow]: an unpushed
        // local edit outranks a remote delete. It pushes as an upsert and
        // re-creates the row remotely, and because tombstones are applied
        // before row pulls, every other device converges on "exists".
        final pending = await _db
            .customSelect(
              'SELECT 1 FROM pending_sync_ops '
              'WHERE entity_type = ? AND entity_id = ? AND attempts < ?',
              variables: [
                Variable(table),
                Variable(id),
                Variable(maxPushAttempts),
              ],
            )
            .getSingleOrNull();
        if (pending != null) {
          continue;
        }

        try {
          await _db.customUpdate(
            'DELETE FROM $table WHERE sync_uuid = ?',
            variables: [Variable(id)],
            updates: _db.allTables.toSet(),
          );
          appliedThrough = DateTime.parse(
            tombstone['deleted_at'] as String,
          ).toUtc();
        } catch (e) {
          _lastRunError = e.toString();
          _log('SyncService tombstone apply failed for $table/$id: $e');
          break;
        }
      }

      await _purgeEchoedDeletes(watermark);
    });
    return appliedThrough;
  }

  /// `trg_outbox_del_*` fired for every row the tombstone pass just deleted
  /// (and for every FK-cascaded child), enqueueing outbound `delete` ops for
  /// rows that are already gone remotely. Those are not harmless: if another
  /// device resurrected the row in the meantime — by pushing an edit it had
  /// pending when the delete happened — pushing this echo would hard-delete
  /// the newer row for everyone. A stale local tombstone would reach through
  /// the outbox and override a newer write.
  ///
  /// Only `delete` ops are purged. An `ON DELETE SET NULL` cascade fires
  /// `trg_outbox_upd_*` instead, and that upsert is a legitimate local state
  /// change worth pushing.
  Future<void> _purgeEchoedDeletes(int watermark) async {
    await _db.customUpdate(
      "DELETE FROM pending_sync_ops WHERE id > ? AND operation = 'delete'",
      variables: [Variable(watermark)],
      updates: {},
    );
  }

  /// Fallback for a device that has been offline longer than the tombstone
  /// retention window, where delta pull can no longer prove it has seen every
  /// delete. Compares local rows against the remote id set per table and
  /// removes the ones that are provably gone.
  Future<bool> _fullReconcile(String userId) async {
    _log('SyncService: tombstone cursor older than retention; full reconcile');
    var clean = true;

    for (final table in syncTableOrder.reversed) {
      Set<String> remoteIds;
      try {
        remoteIds = await _backend.pullExistingIds(table, userId: userId);
      } catch (e) {
        _lastRunError = e.toString();
        _log('SyncService reconcile failed for $table: $e');
        clean = false;
        continue;
      }
      // Empty is ambiguous — a genuinely empty remote table looks exactly like
      // a failed request. Skipping leaves stale rows, which is recoverable;
      // the alternative wipes the table, which is not.
      if (remoteIds.isEmpty) {
        continue;
      }

      await _db.transaction(() async {
        final watermark =
            (await _db
                        .customSelect(
                          'SELECT COALESCE(MAX(id), 0) AS max_id FROM pending_sync_ops',
                        )
                        .getSingle())
                    .data['max_id']
                as int;

        final pendingIds =
            (await _db
                    .customSelect(
                      'SELECT entity_id FROM pending_sync_ops WHERE entity_type = ?',
                      variables: [Variable(table)],
                    )
                    .get())
                .map((row) => row.data['entity_id'] as String)
                .toSet();

        // `synced_at IS NOT NULL` is essential: a row created locally while
        // offline has never been pushed, so its absence from the remote id set
        // means "not uploaded yet", not "deleted elsewhere".
        final localRows = await _db
            .customSelect(
              'SELECT sync_uuid FROM $table '
              'WHERE sync_uuid IS NOT NULL AND synced_at IS NOT NULL',
            )
            .get();

        for (final row in localRows) {
          final uuid = row.data['sync_uuid'] as String;
          if (remoteIds.contains(uuid) || pendingIds.contains(uuid)) {
            continue;
          }
          await _db.customUpdate(
            'DELETE FROM $table WHERE sync_uuid = ?',
            variables: [Variable(uuid)],
            updates: _db.allTables.toSet(),
          );
        }

        await _purgeEchoedDeletes(watermark);
      });
    }

    await _writeCursor(_tombstoneKey, DateTime.now().toUtc().toIso8601String());
    return clean;
  }

  /// Applies one pulled remote row to Drift, keyed by `sync_uuid`. Skips the
  /// row entirely if a local edit for the same `sync_uuid` is still sitting
  /// unpushed in the outbox — local wins until it's pushed, per HANDOFF.md's
  /// LWW design (the server's `updated_at` is authoritative only once both
  /// sides have actually seen each other's write).
  ///
  /// Quarantined ops are excluded from that guard: an op the client has
  /// provably failed to push [maxPushAttempts] times would otherwise freeze
  /// its row in *both* directions forever, so the server is allowed to win.
  Future<void> _applyPulledRow(
    String table,
    SyncTableSpec spec,
    Map<String, dynamic> remoteRow,
  ) async {
    final syncUuid = remoteRow['id'] as String;

    final pending = await _db
        .customSelect(
          'SELECT 1 FROM pending_sync_ops '
          'WHERE entity_type = ? AND entity_id = ? AND attempts < ?',
          variables: [
            Variable(table),
            Variable(syncUuid),
            Variable(maxPushAttempts),
          ],
        )
        .getSingleOrNull();
    if (pending != null) {
      return;
    }

    String? replacedTargetUuid;
    if (table == 'nutrition_targets') {
      final existing = await _db
          .customSelect(
            'SELECT sync_uuid FROM nutrition_targets WHERE applies_to = ? AND effective_from_date_iso = ?',
            variables: [
              Variable(remoteRow['applies_to'] as String? ?? 'global'),
              Variable(
                remoteRow['effective_from_date_iso'] as String? ?? '0001-01-01',
              ),
            ],
          )
          .getSingleOrNull();
      replacedTargetUuid = existing?.data['sync_uuid'] as String?;
      if (replacedTargetUuid != null && replacedTargetUuid != syncUuid) {
        final localEdit = await _db
            .customSelect(
              'SELECT 1 FROM pending_sync_ops WHERE entity_type = ? AND entity_id = ? AND attempts < ?',
              variables: [
                Variable(table),
                Variable(replacedTargetUuid),
                Variable(maxPushAttempts),
              ],
            )
            .getSingleOrNull();
        if (localEdit != null) {
          return;
        }
      }
    }
    final local = <String, dynamic>{'sync_uuid': syncUuid};

    for (final fk in spec.fkFields) {
      if (fk is SimpleFk) {
        final remoteValue = remoteRow[fk.remoteColumn] as String?;
        local[fk.localColumn] = remoteValue == null
            ? null
            : await _resolver.syncUuidToLocalId(fk.parentTable, remoteValue);
      } else if (fk is CatalogueFk) {
        local[fk.localColumn] = await _resolver.resolveCatalogueRefForPull(
          localTable: fk.parentTable,
          naturalKeyColumn: fk.naturalKeyColumn,
          uuid: remoteRow[fk.remoteUuidColumn] as String?,
          naturalKey: remoteRow[fk.remoteNaturalKeyColumn] as String?,
        );
      } else if (fk is BandFk) {
        local[fk.localColumn] = await _resolver.resolveBandRefForPull(
          uuid: remoteRow['band_id'] as String?,
          color: remoteRow['band_color'] as String?,
          tensionKg: (remoteRow['band_tension_kg'] as num?)?.toDouble(),
        );
      }
    }

    final consumedRemote = <String>{
      'id',
      'user_id',
      'updated_at',
      ...spec.fkFields.expand(
        (fk) => switch (fk) {
          SimpleFk() => [fk.remoteColumn],
          CatalogueFk() => [fk.remoteUuidColumn, fk.remoteNaturalKeyColumn],
          BandFk() => ['band_id', 'band_color', 'band_tension_kg'],
          _ => const <String>[],
        },
      ),
    };
    final renameTargetToLocal = {
      for (final entry in spec.columnRenames.entries) entry.value: entry.key,
    };

    final changedTables = _db.allTables
        .where((t) => t.actualTableName == table)
        .toSet();
    final localColumns = changedTables.single.$columns
        .map((c) => c.$name)
        .toSet();
    for (final entry in remoteRow.entries) {
      if (consumedRemote.contains(entry.key)) {
        continue;
      }
      final localColumn = renameTargetToLocal[entry.key] ?? entry.key;
      // A server may add nullable/defaulted fields before every device upgrades.
      if (!localColumns.contains(localColumn)) {
        continue;
      }
      var value = entry.value;
      if ([...spec.dateTimeColumns, 'deleted_at'].contains(localColumn) &&
          value != null) {
        value = _isoToEpoch(value as String);
      }
      local[localColumn] = value;
    }

    final columns = local.keys.join(', ');
    final placeholders = List.filled(local.length, '?').join(', ');
    final updateAssignments = local.keys
        .where((c) => c != 'sync_uuid' || table == 'nutrition_targets')
        .map((c) => '$c = excluded.$c')
        .join(', ');
    await _db.customUpdate(
      'INSERT INTO $table ($columns) VALUES ($placeholders) '
      'ON CONFLICT${table == 'nutrition_targets' ? '' : '(sync_uuid)'} DO UPDATE SET $updateAssignments',
      variables: local.values.map(Variable.new).toList(),
      updates: changedTables,
    );

    if (replacedTargetUuid != null && replacedTargetUuid != syncUuid) {
      await _db.customUpdate(
        'DELETE FROM pending_sync_ops WHERE entity_type = ? AND entity_id = ?',
        variables: [Variable(table), Variable(replacedTargetUuid)],
      );
    }

    // The INSERT/UPDATE above just fired `trg_outbox_ins_$table` or
    // `trg_outbox_upd_$table` — those triggers can't tell a locally-authored
    // write from us writing down a row we just pulled, so they enqueue an
    // outbox op either way. Left alone this is more than churn: the
    // `pending != null` guard above means we only ever reach this point when
    // there was *no* pre-existing op for this entity, so anything present
    // now is purely an echo of our own write, safe to remove. Until it's
    // removed, `_applyTombstoneBatch`'s local-wins check treats it as a real
    // unpushed edit and refuses to apply a same-cycle or later delete for
    // this entity — a delete on another device that lands soon after this
    // row's first arrival here would otherwise sit invisibly stuck for up to
    // the next 20s push timer.
    await _db.customUpdate(
      "DELETE FROM pending_sync_ops WHERE entity_type = ? AND entity_id = ?",
      variables: [Variable(table), Variable(syncUuid)],
    );
  }

  String? _epochToIso(dynamic value) {
    if (value == null) {
      return null;
    }
    final seconds = value as int;
    return DateTime.fromMillisecondsSinceEpoch(
      seconds * 1000,
      isUtc: true,
    ).toIso8601String();
  }

  int? _isoToEpoch(String? value) {
    if (value == null) {
      return null;
    }
    return DateTime.parse(value).toUtc().millisecondsSinceEpoch ~/ 1000;
  }
}

/// What the sync layer is actually doing, as opposed to what the old
/// `SyncEngine` inferred from an empty outbox table. Nothing here may be
/// derived without the backend having been talked to.
enum SyncPhase {
  /// No signed-in user, or this build has no backend configured
  /// (`Env.hasSupabase == false` → [NoopSyncBackendService]). Must never be
  /// rendered as success.
  disabled,

  /// A push or pull is in flight.
  syncing,

  /// Local changes are waiting to reach the backend — either not yet
  /// attempted, or attempted and backing off for a retry.
  pending,

  /// The outbox is empty *and* a round-trip completed without error.
  synced,

  /// At least one op has exhausted [maxPushAttempts], or the last cycle
  /// failed outright. Needs user-visible treatment.
  error,
}

/// Immutable snapshot of [SyncService.state].
class SyncState {
  const SyncState({
    required this.phase,
    this.pendingCount = 0,
    this.quarantinedCount = 0,
    this.lastSyncedAt,
    this.lastError,
  });

  final SyncPhase phase;

  /// Rows currently in `pending_sync_ops`, including quarantined ones.
  final int pendingCount;

  /// Rows that have hit [maxPushAttempts] and are no longer being retried.
  final int quarantinedCount;

  /// When a push+pull cycle last completed with an empty outbox. Persisted
  /// across restarts, so this survives an app relaunch.
  final DateTime? lastSyncedAt;

  final String? lastError;

  @override
  bool operator ==(Object other) =>
      other is SyncState &&
      other.phase == phase &&
      other.pendingCount == pendingCount &&
      other.quarantinedCount == quarantinedCount &&
      other.lastSyncedAt == lastSyncedAt &&
      other.lastError == lastError;

  @override
  int get hashCode => Object.hash(
    phase,
    pendingCount,
    quarantinedCount,
    lastSyncedAt,
    lastError,
  );

  @override
  String toString() =>
      'SyncState($phase, pending: $pendingCount, quarantined: $quarantinedCount, '
      'lastSyncedAt: $lastSyncedAt, lastError: $lastError)';
}
