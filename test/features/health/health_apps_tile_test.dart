import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/health/presentation/health_apps_tile.dart';

Future<void> _pump(WidgetTester tester, TargetPlatform platform) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) =>
            const Scaffold(body: Center(child: HealthAppsTile())),
      ),
      GoRoute(
        path: AppRoutes.health,
        builder: (_, _) => const Text('health integrations'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        platformCapabilitiesProvider.overrideWithValue(
          PlatformCapabilities(isWeb: false, platform: platform),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an iPhone names Apple Health', (tester) async {
    await _pump(tester, TargetPlatform.iOS);
    expect(find.text('Health'), findsOneWidget);
    expect(find.textContaining('Apple Health'), findsOneWidget);
  });

  testWidgets('an Android phone names Health Connect', (tester) async {
    await _pump(tester, TargetPlatform.android);
    expect(find.textContaining('Health Connect'), findsOneWidget);
  });

  testWidgets('says workouts from other apps only feed recovery', (
    tester,
  ) async {
    // They are not imported into the workout history (yet), and the row
    // must not promise that they are.
    await _pump(tester, TargetPlatform.iOS);
    expect(find.textContaining('count toward recovery'), findsOneWidget);
  });

  testWidgets('opens the health integrations screen', (tester) async {
    await _pump(tester, TargetPlatform.iOS);
    await tester.tap(find.text('Health'));
    await tester.pumpAndSettle();
    expect(find.text('health integrations'), findsOneWidget);
  });
}
