import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/phone_gate.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/services/platform/widget_sync_service.dart';

/// Whether the app itself may be used right now: the router's answer for
/// [AppRoutes.app]. Home-screen widgets, notification buttons and app
/// shortcuts reach the app without going through the router, so they ask this.
final appUnlockedProvider = Provider<bool>(
  (ref) =>
      phoneGateRedirect(
        phase: ref.watch(accountPhaseProvider),
        location: AppRoutes.app,
        profile: ref.watch(profileProvider),
        requiresSignIn: ref.watch(signInRequiredProvider),
      ) ==
      null,
);

/// Whether [appUnlockedProvider]'s answer is final for now: the account is not
/// being claimed and the profile has been read from disk.
bool appAccessSettled(ProviderContainer container) =>
    container.read(accountPhaseProvider) != AccountPhase.claiming &&
    !container.read(profileProvider).isLoading;

/// [appUnlockedProvider] once it can answer. A cold start from a widget or a
/// notification arrives before the claim has finished.
Future<bool> waitForAppAccess(ProviderContainer container) async {
  if (!appAccessSettled(container)) {
    final settled = Completer<void>();
    void check(Object? _, Object? _) {
      // Read first: reading can fire this listener again from inside itself.
      final ready = appAccessSettled(container);
      if (ready && !settled.isCompleted) settled.complete();
    }

    final subscriptions = [
      container.listen(accountPhaseProvider, check),
      container.listen(profileProvider, check),
    ];
    try {
      await settled.future;
    } finally {
      for (final subscription in subscriptions) {
        subscription.close();
      }
    }
  }
  return container.read(appUnlockedProvider);
}

/// Blanks the home-screen widgets of a phone that is signed out, or asking
/// whose its data is, and puts them back once an account is in. Claiming and
/// the waiting phases change nothing: an ordinary launch passes through them.
void applyAccessToWidgets(AccountPhase phase) {
  switch (phase) {
    case AccountPhase.signedOut:
    case AccountPhase.choosingData:
      unawaited(WidgetSyncService().block());
    case AccountPhase.ready:
      unawaited(WidgetSyncService().unblock());
    case AccountPhase.claiming:
    case AccountPhase.restoring:
    case AccountPhase.ghost:
    case AccountPhase.failed:
      break;
  }
}

/// The same for the watch. [feed] re-runs the watch controllers, so what comes
/// back is read from the phone as it is now, not replayed from before.
void applyAccessToWatch(
  AccountPhase phase, {
  required int Function() fastingRevision,
  required void Function() feed,
}) {
  switch (phase) {
    case AccountPhase.signedOut:
    case AccountPhase.choosingData:
      unawaited(WearAccessGate.block(fastingRevision: fastingRevision()));
    case AccountPhase.ready:
      if (WearAccessGate.unblock()) feed();
    case AccountPhase.claiming:
    case AccountPhase.restoring:
    case AccountPhase.ghost:
    case AccountPhase.failed:
      break;
  }
}
