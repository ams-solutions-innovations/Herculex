import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/profile/data/local_profile_repository.dart';

/// Rebuilds the app's provider scope. The app host overrides it; the default
/// does nothing, which keeps tests and credential-less builds in one scope.
///
/// A different account signing in needs it: the wipe empties the stores, but
/// about forty providers have already read the previous account's values into
/// memory, and one that saved its whole object after the new person edits a
/// single field would write them straight back (and, for a synced key, up to
/// their cloud account). A fresh scope reads everything from the wiped phone.
final accountScopeRestartProvider = Provider<void Function()>((ref) => () {});

/// The coordinator's phase, as it last reported it. Read
/// [accountPhaseProvider] instead; this is its source.
final accountSessionProvider =
    NotifierProvider<AccountSessionNotifier, AccountSessionState>(
      AccountSessionNotifier.new,
    );

class AccountSessionNotifier extends Notifier<AccountSessionState> {
  AccountSessionCoordinator? _coordinator;

  /// Brings the account up again (failed, or a wait that ran out).
  Future<void> retry() async => _coordinator?.retry();

  /// Gives up waiting and goes on to onboarding ([AccountPhase.ghost]).
  void setUpAsNew() => _coordinator?.setUpAsNew();

  /// The answers to [AccountPhase.choosingData].
  Future<void> moveLocalData() async => _coordinator?.moveLocalData();
  Future<void> discardLocalData() async => _coordinator?.discardLocalData();

  @override
  AccountSessionState build() {
    // Nowhere to sign in to (tests, credential-less dev builds): no session
    // can exist, so there is nothing to bring up.
    if (!ref.watch(syncBackendServiceProvider).isConfigured) {
      return const AccountSessionState(AccountPhase.signedOut);
    }

    final coordinator = AccountSessionCoordinator(
      sync: ref.watch(syncServiceProvider),
      bridge: ref.watch(syncedPreferencesBridgeProvider),
      hasLocalProfile: () =>
          ref.read(localProfileRepositoryProvider).currentProfile != null,
      hasCloudProfile: (uid) => ref
          .read(syncBackendServiceProvider)
          .hasPreference(LocalProfileRepository.prefsKey, userId: uid),
      onState: (next) => state = next,
      // The web's database starts empty and has its own restoring gate with a
      // retry button; it waits for as long as it takes.
      firstPullTimeout:
          ref.watch(platformCapabilitiesProvider).requiresInitialSync
          ? null
          : AccountSessionCoordinator.defaultFirstPullTimeout,
      // A browser's database is a copy of the account: nothing to ask about.
      asksAboutLocalData: !ref
          .watch(platformCapabilitiesProvider)
          .requiresInitialSync,
      restartScope: ref.read(accountScopeRestartProvider),
    );
    _coordinator = coordinator;
    ref.onDispose(coordinator.dispose);

    ref.listen<(bool, String?)>(
      authSessionProvider.select((a) => (a.hasValue, a.valueOrNull?.uid)),
      (_, next) {
        if (next.$1) unawaited(coordinator.onSessionChanged(next.$2));
      },
    );

    final auth = ref.read(authSessionProvider);
    final uid = auth.valueOrNull?.uid;
    if (auth.hasValue) {
      // After build returns: the coordinator reports through `state`.
      Future<void>.microtask(() => coordinator.onSessionChanged(uid));
    }
    return uid == null
        ? const AccountSessionState(AccountPhase.signedOut)
        : AccountSessionState(AccountPhase.claiming, uid: uid);
  }
}

/// What the router and sign-in page act on.
///
/// The coordinator reacts to a new session a moment after the providers see
/// it, and a sign-in page can navigate in exactly that moment. So a session
/// the coordinator has not caught up with counts as [AccountPhase.claiming]
/// here: the previous account's profile is never taken for the new one's.
final accountPhaseProvider = Provider<AccountPhase>((ref) {
  if (!ref.watch(syncBackendServiceProvider).isConfigured) {
    return AccountPhase.signedOut;
  }
  final auth = ref.watch(authSessionProvider);
  if (auth.isLoading && !auth.hasValue) return AccountPhase.claiming;

  final uid = auth.valueOrNull?.uid;
  if (uid == null) return AccountPhase.signedOut;

  final session = ref.watch(accountSessionProvider);
  return session.uid == uid ? session.phase : AccountPhase.claiming;
});

/// Whether this build asks for a sign-in before showing anything: it does when
/// it has a backend to sign in to. A build without one (tests, local
/// development without credentials) runs on the phone alone.
final signInRequiredProvider = Provider<bool>(
  (ref) => ref.watch(syncBackendServiceProvider).isConfigured,
);

/// Signed in, but the account's own data has not arrived: no profile from
/// anyone. Screens built from the profile show a "connect to load your
/// account" state instead of defaults.
final isGhostModeProvider = Provider<bool>(
  (ref) => ref.watch(accountPhaseProvider) == AccountPhase.ghost,
);
