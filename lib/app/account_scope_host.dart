import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';

/// Hosts the app's [ProviderScope] so it can be rebuilt from scratch.
///
/// A different account signing in wipes the phone, but about forty providers
/// have already read the previous account's preferences into memory, and one
/// that saves its whole object after the new person edits a single field
/// would write the old values straight back (and, for a synced key, up to the
/// new account's cloud). The session coordinator calls
/// [accountScopeRestartProvider] once the wipe has finished; this swaps in a
/// new scope, which reads everything from the wiped phone.
///
/// [overrides] are what the app builds once and keeps for its lifetime (the
/// database and the preferences): they are handed to every scope, so nothing
/// is reopened and the wipe is not undone by a stale instance.
class AccountScopeHost extends StatefulWidget {
  const AccountScopeHost({
    super.key,
    required this.overrides,
    required this.child,
  });

  final List<Override> overrides;
  final Widget child;

  @override
  State<AccountScopeHost> createState() => _AccountScopeHostState();
}

class _AccountScopeHostState extends State<AccountScopeHost> {
  int _epoch = 0;

  void _restart() {
    if (mounted) setState(() => _epoch++);
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      key: ValueKey(_epoch),
      overrides: [
        ...widget.overrides,
        accountScopeRestartProvider.overrideWithValue(_restart),
      ],
      child: widget.child,
    );
  }
}
