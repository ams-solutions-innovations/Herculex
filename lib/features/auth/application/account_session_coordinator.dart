import 'dart:async';
import 'dart:developer' as developer show log;

import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:herculex/data/sync/preferences/synced_preferences_bridge.dart';
import 'package:herculex/data/sync/sync_service.dart';

/// Where the phone is in bringing a signed-in account up.
enum AccountPhase {
  /// No account. The phone works on its own data, as ever.
  signedOut,

  /// A session arrived and the phone is deciding whose data it holds, and
  /// wiping the previous account's if a different one signed in. Nothing may
  /// be shown from the profile yet: it could still be someone else's.
  claiming,

  /// The phone holds data that is not this account's (another account's, or
  /// made without one) and the person has not said what to do with it.
  /// Nothing is synced, mirrored or shown until they do.
  choosingData,

  /// This account's own data has not arrived: no profile on the phone and no
  /// completed first pull. Waiting, bounded.
  restoring,

  /// The wait ran out (offline, dropped or very slow connection): signed in,
  /// with no profile from anyone. The waiting page stays, now offering retry,
  /// a new setup ([AccountSessionCoordinator.setUpAsNew]) and sign-out. Ends
  /// when the pull completes.
  ghost,

  /// The phone holds this account's data (cached, pulled, or adopted).
  ready,

  /// Claiming the phone for the account failed (disk full, a platform error).
  /// Fails closed: nothing is shown, and the person can retry or sign out.
  failed,
}

@immutable
class AccountSessionState {
  const AccountSessionState(this.phase, {this.uid, this.localData});

  final AccountPhase phase;

  /// Whose the data on the phone is; only in [AccountPhase.choosingData].
  final LocalOwnershipState? localData;

  /// The account the phase is about; null when signed out.
  final String? uid;

  @override
  bool operator ==(Object other) =>
      other is AccountSessionState &&
      other.phase == phase &&
      other.uid == uid &&
      other.localData == localData;

  @override
  int get hashCode => Object.hash(phase, uid, localData);

  @override
  String toString() => 'AccountSessionState($phase, $uid)';
}

/// Brings a session up in the one order that keeps accounts apart, and tears
/// it down on sign-out. It owns the sequence, so no widget or provider can
/// race it:
///
/// 1. stop whatever the previous session was doing and detach the
///    preferences bridge, so nothing can seed or push;
/// 2. where the phone holds data that is not this account's, **ask**, and go
///    on only with the answer ([moveLocalData], [discardLocalData]);
///    otherwise **claim** it;
/// 3. attach the bridge and start sync;
/// 4. wait for the account's first pull only if the phone has no profile and
///    never completed one, then let the router decide by profile. The wait
///    ends early if the server says the account has no profile to deliver.
///
/// The router reads the resulting phase, so a sign-in screen can navigate the
/// instant a session exists without ever landing in the previous account's
/// data. State is derived from persisted facts (owner, profile, first-pull
/// cursor), so a relaunch in the middle of any phase resumes correctly.
class AccountSessionCoordinator {
  AccountSessionCoordinator({
    required SyncService sync,
    required SyncedPreferencesBridge? bridge,
    required bool Function() hasLocalProfile,
    required void Function(AccountSessionState state) onState,
    Future<bool> Function(String uid)? hasCloudProfile,
    this.firstPullTimeout = defaultFirstPullTimeout,
    this.probeTimeout = defaultProbeTimeout,
    this.asksAboutLocalData = true,
    void Function()? restartScope,
  }) : _sync = sync,
       _bridge = bridge,
       _hasLocalProfile = hasLocalProfile,
       _hasCloudProfile = hasCloudProfile,
       _onState = onState,
       _restartScope = restartScope;

  /// How long a phone waits for the first pull before entering ghost mode.
  static const defaultFirstPullTimeout = Duration(seconds: 8);

  /// How long the "has this account a profile?" question may take.
  static const defaultProbeTimeout = Duration(seconds: 5);

  final SyncService _sync;
  final SyncedPreferencesBridge? _bridge;
  final bool Function() _hasLocalProfile;

  /// Asks the server whether the account has a profile; throws when it cannot
  /// tell. Null never asks, and every new account waits for its first pull.
  final Future<bool> Function(String uid)? _hasCloudProfile;
  final Duration probeTimeout;
  final void Function(AccountSessionState state) _onState;

  /// Null waits for the pull for as long as it takes (the web, whose database
  /// starts empty and has its own restoring gate and retry button).
  final Duration? firstPullTimeout;

  /// False where the phone's data is never worth asking about (the web, whose
  /// browser database is a copy of the account): unowned data is adopted and
  /// another account's is wiped.
  final bool asksAboutLocalData;

  /// Called after a different account has been wiped from the phone. The app
  /// rebuilds its provider scope so no provider keeps the previous account's
  /// values in memory (or writes them back); the new scope runs this
  /// coordinator again and finds the phone already claimed. Null keeps going
  /// in the same scope.
  final void Function()? _restartScope;

  int _generation = 0;
  bool _disposed = false;
  AccountSessionState _state = const AccountSessionState(
    AccountPhase.signedOut,
  );
  StreamSubscription<bool>? _pullSub;
  Timer? _ghostTimer;

  AccountSessionState get state => _state;

  /// Reacts to the signed-in uid changing; null is a sign-out. Completes once
  /// the claim is done and the first phase is known, not when the pull is.
  Future<void> onSessionChanged(String? uid) async {
    final generation = ++_generation;
    bool stale() => _disposed || generation != _generation;
    _ghostTimer?.cancel();
    _ghostTimer = null;
    final previousPullSub = _pullSub;
    _pullSub = null;

    // Before any await: a router asked now must already see "claiming", never
    // "signed out with the previous account's profile".
    if (uid != null) {
      _emit(AccountSessionState(AccountPhase.claiming, uid: uid));
    }
    await previousPullSub?.cancel();

    if (uid == null) {
      _bridge?.detach();
      await _bridge?.flush();
      await _sync.stop();
      if (!stale()) _emit(const AccountSessionState(AccountPhase.signedOut));
      return;
    }

    try {
      await _bringUp(uid, generation, stale);
    } on Object catch (error, stackTrace) {
      _fail(uid, error, stackTrace, stale);
    }
  }

  /// Fail closed. The phone may still hold the previous account's data, so the
  /// router keeps everything out of reach until a retry succeeds.
  void _fail(
    String uid,
    Object error,
    StackTrace stackTrace,
    bool Function() stale,
  ) {
    developer.log(
      'claiming the phone failed',
      error: error,
      stackTrace: stackTrace,
      name: 'AccountSessionCoordinator',
    );
    debugPrint('AccountSessionCoordinator: claim failed: $error');
    if (!stale()) _emit(AccountSessionState(AccountPhase.failed, uid: uid));
  }

  /// Brings the account up again: after [AccountPhase.failed], or from
  /// [AccountPhase.ghost] to start the wait over.
  Future<void> retry() => onSessionChanged(_state.uid);

  /// The person's way out of a wait that ran out: go on to onboarding. Safe
  /// if the account turns out to have a profile after all, because nothing is
  /// mirrored before the first pull and the cloud's copy then replaces this.
  void setUpAsNew() {
    final uid = _state.uid;
    if (_state.phase == AccountPhase.ghost && uid != null) _stopWaiting(uid);
  }

  /// The answer "move it into this account" to [AccountPhase.choosingData].
  Future<void> moveLocalData() => _resolveLocalData(
    (uid) => _sync.adoptLocalData(
      uid,
      writePreferenceRows: () async {
        await _bridge?.writeRowsForAdoption(uid);
      },
    ),
  );

  /// The answer "clear the phone" to [AccountPhase.choosingData].
  Future<void> discardLocalData() => _resolveLocalData(_sync.switchLocalDataTo);

  Future<void> _resolveLocalData(
    Future<void> Function(String uid) apply,
  ) async {
    final uid = _state.uid;
    if (_state.phase != AccountPhase.choosingData || uid == null) return;
    final generation = ++_generation;
    bool stale() => _disposed || generation != _generation;
    // Also what stops a second tap: the question is no longer open.
    _emit(AccountSessionState(AccountPhase.claiming, uid: uid));
    try {
      await apply(uid);
      if (stale()) return;
      // Providers hold ids and values from before the answer.
      final restart = _restartScope;
      if (restart != null) {
        restart();
        return;
      }
      await _bringUp(uid, generation, stale);
    } on Object catch (error, stackTrace) {
      _fail(uid, error, stackTrace, stale);
    }
  }

  Future<void> _bringUp(
    String uid,
    int generation,
    bool Function() stale,
  ) async {
    _bridge?.detach();
    // A queued apply of the previous account's pulled preferences must not
    // land after the wipe.
    await _bridge?.flush();
    await _sync.stop();
    if (stale()) return;

    if (asksAboutLocalData) {
      final localData = await _sync.inspectLocalOwnership(
        uid,
        hasProfile: _hasLocalProfile(),
      );
      if (stale()) return;
      if (localData.needsChoice) {
        _emit(
          AccountSessionState(
            AccountPhase.choosingData,
            uid: uid,
            localData: localData,
          ),
        );
        return;
      }
    }

    final ownership = await _sync.claimLocalDatabaseFor(uid);
    if (stale()) return;

    final restart = _restartScope;
    if (ownership == LocalOwnership.switched && restart != null) {
      restart();
      return;
    }

    final pulledBefore = await _sync.firstPullCompleted();
    if (stale()) return;
    // Never decide "onboarding or app" on a profile this account has not had
    // a chance to deliver. A same-owner phone with its cached profile does
    // not wait.
    final mustWait = !_hasLocalProfile() && !pulledBefore;

    // Edits are mirrored from the start only where the account has answered
    // before; otherwise after its first pull (see attach).
    _bridge?.attach(uid, mirrorLocalWrites: pulledBefore);
    _pullSub = _sync.initialPullDoneStream.listen(
      (done) => unawaited(_onFirstPull(done, uid, generation)),
    );
    unawaited(_startSync(uid));

    if (!mustWait) {
      // The pull is on record but its profile may not have reached the
      // preferences (the process died in between): apply it before the router
      // looks, or an existing account is sent to onboarding.
      if (!_hasLocalProfile()) {
        await _bridge?.settle();
        if (stale()) return;
      }
      _emit(AccountSessionState(AccountPhase.ready, uid: uid));
      return;
    }
    _emit(AccountSessionState(AccountPhase.restoring, uid: uid));
    final timeout = firstPullTimeout;
    if (timeout != null) {
      _ghostTimer = Timer(timeout, () {
        if (stale() || _state.phase != AccountPhase.restoring) return;
        _emit(AccountSessionState(AccountPhase.ghost, uid: uid));
      });
    }
    unawaited(_askWhetherNew(uid, stale));
  }

  /// A phone that would wait asks the server one thing: has this account a
  /// profile at all? Only a plain "no" ends the wait; an error or a slow
  /// answer leaves it running.
  Future<void> _askWhetherNew(String uid, bool Function() stale) async {
    final hasCloudProfile = _hasCloudProfile;
    // With no timeout the wait is never cut short (the web, whose database
    // only fills from the pull itself).
    if (hasCloudProfile == null || firstPullTimeout == null) return;
    try {
      final hasOne = await hasCloudProfile(uid).timeout(probeTimeout);
      if (!hasOne && !stale()) _stopWaiting(uid);
    } on Object catch (error, stackTrace) {
      developer.log(
        'could not ask whether the account has a profile',
        error: error,
        stackTrace: stackTrace,
        name: 'AccountSessionCoordinator',
      );
    }
  }

  /// Ends the wait without a profile, so the router opens onboarding. Does
  /// nothing once something else has ended it.
  void _stopWaiting(String uid) {
    final waiting =
        _state.phase == AccountPhase.restoring ||
        _state.phase == AccountPhase.ghost;
    if (!waiting) return;
    _ghostTimer?.cancel();
    _ghostTimer = null;
    _emit(AccountSessionState(AccountPhase.ready, uid: uid));
  }

  /// The first full pull completed (possibly long after the wait ran out):
  /// apply what it brought, upload what this account has not got yet, and let
  /// the app in.
  Future<void> _onFirstPull(bool done, String uid, int generation) async {
    bool stale() => _disposed || generation != _generation;
    if (!done || stale()) return;
    final bridge = _bridge;
    if (bridge != null) {
      // Applies the pulled preference rows first, so the profile is on the
      // phone before the router looks for it, and the account's values beat
      // anything edited while it had not answered...
      await bridge.settle();
      bridge.startMirroring();
      // ...and only then uploads keys the account does not have. After a
      // switch the phone holds nothing of the previous account to upload.
      await bridge.seedMissing();
    }
    if (stale()) return;
    _stopWaiting(uid);
  }

  Future<void> _startSync(String uid) async {
    try {
      await _sync.start(uid);
    } on Object catch (error, stackTrace) {
      // Sync failing must not take the session down: the phone works
      // offline, and the sync service reports its own state.
      developer.log(
        'sync start failed',
        error: error,
        stackTrace: stackTrace,
        name: 'AccountSessionCoordinator',
      );
      debugPrint('AccountSessionCoordinator: sync start failed: $error');
    }
  }

  void _emit(AccountSessionState next) {
    if (_disposed || next == _state) return;
    // No uid: the log says what the gate did, not who was at it.
    developer.log(
      '${_state.phase.name} -> ${next.phase.name}'
      '${next.localData == null ? '' : ' (${next.localData!.name})'}',
      name: 'AccountSessionCoordinator',
    );
    _state = next;
    _onState(next);
  }

  void dispose() {
    _disposed = true;
    _ghostTimer?.cancel();
    _ghostTimer = null;
    unawaited(_pullSub?.cancel());
    _pullSub = null;
  }
}
