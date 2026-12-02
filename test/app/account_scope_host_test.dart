import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/account_scope_host.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';

/// A provider that, like the ~40 that cache preferences, builds its value
/// once and keeps it.
final _cached = Provider<Object>((ref) => Object());

/// Handed in from outside the scope, like the database and the preferences:
/// shared by every scope the host builds.
final _longLived = Provider<Object>((ref) => throw UnimplementedError());

void main() {
  testWidgets('a restart gives every provider fresh state', (tester) async {
    final seen = <Object>[];
    late void Function() restart;
    await tester.pumpWidget(
      AccountScopeHost(
        overrides: [_longLived.overrideWithValue(Object())],
        child: Consumer(
          builder: (context, ref, _) {
            seen.add(ref.watch(_cached));
            restart = ref.read(accountScopeRestartProvider);
            return const SizedBox();
          },
        ),
      ),
    );
    final first = seen.last;

    restart();
    await tester.pump();

    expect(seen.last, isNot(same(first)));
  });

  testWidgets('the database and preferences are not rebuilt', (tester) async {
    final shared = Object();
    final seen = <Object>[];
    late void Function() restart;
    await tester.pumpWidget(
      AccountScopeHost(
        overrides: [_longLived.overrideWithValue(shared)],
        child: Consumer(
          builder: (context, ref, _) {
            seen.add(ref.watch(_longLived));
            restart = ref.read(accountScopeRestartProvider);
            return const SizedBox();
          },
        ),
      ),
    );

    restart();
    await tester.pump();
    restart();
    await tester.pump();

    expect(seen, isNotEmpty);
    expect(seen.every((o) => identical(o, shared)), isTrue);
  });

  testWidgets('the old scope is disposed', (tester) async {
    var disposed = 0;
    final tracked = Provider<Object>((ref) {
      ref.onDispose(() => disposed++);
      return Object();
    });
    late void Function() restart;
    await tester.pumpWidget(
      AccountScopeHost(
        overrides: const [],
        child: Consumer(
          builder: (context, ref, _) {
            ref.watch(tracked);
            restart = ref.read(accountScopeRestartProvider);
            return const SizedBox();
          },
        ),
      ),
    );

    restart();
    await tester.pump();

    expect(disposed, 1);
  });
}
