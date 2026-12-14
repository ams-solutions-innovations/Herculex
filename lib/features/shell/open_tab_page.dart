import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/shell/main_scaffold.dart';

/// Page builder for a route whose screen is now a home tab: a link to it
/// selects the tab and lands on the shell instead of stacking a second copy.
/// This covers `push` as well as `go`; a router redirect would not, because a
/// pushed redirect stacks a second shell.
Page<void> Function(BuildContext, GoRouterState) openTabPage(MainTab tab) =>
    (_, state) => CustomTransitionPage<void>(
      key: state.pageKey,
      // Nothing to see: the screen underneath stays until the shell is there.
      opaque: false,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      transitionsBuilder: (_, _, _, child) => child,
      child: _OpenTab(tab),
    );

class _OpenTab extends ConsumerStatefulWidget {
  const _OpenTab(this.tab);

  final MainTab tab;

  @override
  ConsumerState<_OpenTab> createState() => _OpenTabState();
}

class _OpenTabState extends ConsumerState<_OpenTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(mainTabIndexProvider.notifier).state = widget.tab.index;
      context.go(AppRoutes.app);
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
