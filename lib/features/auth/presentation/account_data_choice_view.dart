import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/sync/sync_service.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/data/local_data_summary.dart';

/// What is on the phone, read once when the question is put.
final localDataSummaryProvider = FutureProvider.autoDispose<LocalDataSummary>(
  (ref) => readLocalDataSummary(ref.watch(appDatabaseProvider)),
);

/// The question a sign-in asks when the phone holds data that is not this
/// account's: move it into the account, or clear the phone. Nothing is synced
/// or written until one of them is chosen.
class AccountDataChoiceView extends ConsumerWidget {
  const AccountDataChoiceView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(accountSessionProvider);
    final open = session.phase == AccountPhase.choosingData;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(HxSpace.x6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: open
                  ? _Question(
                      ownedByAccount:
                          session.localData ==
                          LocalOwnershipState.otherAccountData,
                    )
                  : const Center(child: CircularProgressIndicator()),
            ),
          ),
        ),
      ),
    );
  }
}

class _Question extends ConsumerWidget {
  const _Question({required this.ownedByAccount});

  /// The data belongs to another account, rather than to none.
  final bool ownedByAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final name = ref.watch(profileProvider).valueOrNull?.name?.trim();
    final summary = ref.watch(localDataSummaryProvider).valueOrNull;
    final session = ref.read(accountSessionProvider.notifier);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'This phone already has data',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: HxSpace.x3),
        Text(
          [
            if (name != null && name.isNotEmpty) name,
            if (summary != null) ..._counts(summary),
          ].join(' · '),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: HxSpace.x8),
        _Option(
          label: ownedByAccount
              ? 'Move my data to this account'
              : 'Move it to this account',
          detail: ownedByAccount
              ? 'It becomes part of this account, and this phone\'s profile and '
                    'settings replace the ones in this account. The other account '
                    'keeps what it already has in the cloud.'
              : 'It becomes part of this account, and this phone\'s profile and '
                    'settings replace the ones in this account.',
          onTap: () => unawaited(session.moveLocalData()),
        ),
        const SizedBox(height: HxSpace.x5),
        _Option(
          label: ownedByAccount
              ? 'Keep them separate'
              : 'Delete it and start fresh',
          detail: ownedByAccount
              ? 'This phone is cleared and loads this account. Sign in with the '
                    'other account to get its synced data back. Photos, Labs '
                    'entries and anything not uploaded yet are deleted for '
                    'good.'
              : 'It is not in any account. This cannot be undone.',
          primary: false,
          onTap: () => unawaited(_confirmDiscard(context, ref, summary)),
        ),
        const SizedBox(height: HxSpace.x5),
        TextButton(
          onPressed: () =>
              unawaited(ref.read(authRepositoryProvider).signOut()),
          child: const Text('Cancel and sign out'),
        ),
      ],
    );
  }

  static List<String> _counts(LocalDataSummary summary) => [
    _plural(summary.workouts, 'workout'),
    _plural(summary.meals, 'meal'),
    _plural(summary.weighIns, 'weigh-in'),
  ];

  static String _plural(int count, String noun) =>
      '$count $noun${count == 1 ? '' : 's'}';

  Future<void> _confirmDiscard(
    BuildContext context,
    WidgetRef ref,
    LocalDataSummary? shown,
  ) async {
    final session = ref.read(accountSessionProvider.notifier);
    final LocalDataSummary summary =
        shown ?? await ref.read(localDataSummaryProvider.future);
    if (!context.mounted) return;
    final unsynced = summary.unsynced;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ownedByAccount ? 'Clear this phone?' : 'Delete this data?'),
        content: Text(
          unsynced == 0
              ? (ownedByAccount
                    ? 'Photos and Labs entries on this phone are deleted for '
                          'good.'
                    : 'It cannot be brought back.')
              : '${_plural(unsynced, 'change')} never uploaded. '
                    '${unsynced == 1 ? 'It is' : 'They are'} deleted for good.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ownedByAccount ? 'Clear phone' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await session.discardLocalData();
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.detail,
    required this.onTap,
    this.primary = true,
  });

  final String label;
  final String detail;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumButton(
          text: label,
          onTap: onTap,
          isPrimary: primary,
          expand: true,
        ),
        const SizedBox(height: HxSpace.x2),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
