import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';

/// Signs out after asking, the same way from every screen that offers it
/// (the Account screen, the end of the profile).
///
/// On a phone the data stays where it is and the person lands on the
/// sign-in page, which they have to get past to see it again. Unsynced
/// changes get one push first: they would survive
/// signing back in with the same account, but signing in with a different
/// one removes the previous account's data from the phone, so the person is
/// told before that can happen. [switchAccount] only changes the wording.
///
/// The web has no signed-out mode, so there signing out also removes the
/// browser's copy of the account (see [_signOutOfBrowser]).
Future<void> confirmSignOut(
  BuildContext context,
  WidgetRef ref, {
  bool switchAccount = false,
}) async {
  if (ref.read(accountRequiredProvider)) {
    return _signOutOfBrowser(context, ref);
  }
  final confirmed = await _confirm(
    context,
    title: switchAccount ? 'Switch account?' : 'Sign out?',
    body:
        'You’ll need to sign in again to see your data. If a different '
        'account signs in on this phone, the data here is removed from it. '
        'Everything already synced stays in your account.',
    action: switchAccount ? 'Switch account' : 'Sign out',
  );
  if (!confirmed || !context.mounted) return;

  final unsynced = await _pushPending(context, ref);
  if (unsynced > 0 && context.mounted) {
    final anyway = await _confirm(
      context,
      title: 'Some changes haven’t synced',
      body:
          '$unsynced change${unsynced == 1 ? '' : 's'} could not be uploaded '
          'yet. ${unsynced == 1 ? 'It stays' : 'They stay'} on this phone, '
          'but signing in with a different account removes '
          '${unsynced == 1 ? 'it' : 'them'}.',
      action: 'Sign out anyway',
    );
    if (!anyway) return;
  }
  if (!context.mounted) return;

  await ref.read(authRepositoryProvider).signOut();
  if (context.mounted) context.go(AppPaths.accountSignIn(signedOut: true));
}

/// One push of the outbox behind a spinner; returns what is still pending.
Future<int> _pushPending(BuildContext context, WidgetRef ref) async {
  final sync = ref.read(syncServiceProvider);
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    await sync.pushOnce();
  } finally {
    navigator.pop();
  }
  return sync.state.pendingCount;
}

/// Unsynced edits get one last push first, and the user hears about any that
/// still fail; then the browser's copy goes, which also signs out.
Future<void> _signOutOfBrowser(BuildContext context, WidgetRef ref) async {
  final confirmed = await _confirm(
    context,
    title: 'Sign out?',
    body:
        'You will be signed out and this browser’s copy of your data will be '
        'removed. Everything already synced stays in your account.',
    action: 'Sign out',
  );
  if (!confirmed || !context.mounted) return;

  final sync = ref.read(syncServiceProvider);
  await sync.pushOnce();
  final unsynced = sync.state.pendingCount;
  if (unsynced > 0 && context.mounted) {
    final discard = await _confirm(
      context,
      title: 'Some changes haven’t synced',
      body:
          '$unsynced change${unsynced == 1 ? '' : 's'} from this browser '
          'could not be uploaded yet. Signing out now discards '
          '${unsynced == 1 ? 'it' : 'them'}.',
      action: 'Sign out anyway',
    );
    if (!discard) return;
  }
  await ref.read(accountDeletionServiceProvider).clearAllLocalDataOnly();
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed == true;
}
