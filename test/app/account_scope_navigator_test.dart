import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/account_scope_host.dart';
import 'package:herculex/app/router/router.dart' show rootNavigatorKey;
import 'package:herculex/features/auth/application/account_session_providers.dart';

/// The real router uses one top-level `rootNavigatorKey` for every GoRouter it
/// ever builds. Rebuilding the provider scope for a different account must not
/// let Flutter hand the old Navigator (and the previous account's screens) to
/// the new router because the GlobalKey matches.
final _routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (_, _) => const _Probe('home')),
      GoRoute(path: '/profile', builder: (_, _) => const _Probe('profile')),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

final _live = <String>[];

class _Probe extends StatefulWidget {
  const _Probe(this.name);
  final String name;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    _live.add(widget.name);
  }

  @override
  void dispose() {
    _live.remove(widget.name);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(body: Text(widget.name));
}

void main() {
  setUp(_live.clear);

  testWidgets('the previous account\'s screens do not survive a restart', (
    tester,
  ) async {
    late void Function() restart;
    late GoRouter router;
    await tester.pumpWidget(
      AccountScopeHost(
        overrides: const [],
        child: Consumer(
          builder: (context, ref, _) {
            restart = ref.read(accountScopeRestartProvider);
            router = ref.watch(_routerProvider);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.go('/profile');
    await tester.pumpAndSettle();
    expect(find.text('profile'), findsOneWidget);
    expect(_live, ['profile']);

    restart();
    await tester.pumpAndSettle();

    // The new router starts at its own initial location, and the old
    // account's profile screen is gone, not reparented.
    expect(find.text('home'), findsOneWidget);
    expect(find.text('profile'), findsNothing);
    expect(_live, ['home']);
    expect(
      router.routeInformationProvider.value.uri.path,
      '/',
      reason: 'the new scope has its own router',
    );
  });
}
