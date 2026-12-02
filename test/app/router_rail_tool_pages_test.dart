import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/router.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/shell/rail_tools.dart';

/// The page the production router builds for [path] in a build that is
/// [isWeb] or a phone.
Page<Object?> _pageFor(
  BuildContext context,
  String path, {
  required bool isWeb,
}) {
  final container = ProviderContainer(
    overrides: [
      platformCapabilitiesProvider.overrideWithValue(
        isWeb
            ? const PlatformCapabilities.web()
            : const PlatformCapabilities(
                isWeb: false,
                platform: TargetPlatform.iOS,
              ),
      ),
      profileProvider.overrideWith((ref) => Stream.value(null)),
    ],
  );
  addTearDown(container.dispose);
  final router = container.read(routerProvider);
  final route = router.configuration.routes.whereType<GoRoute>().firstWhere(
    (r) => r.path == path,
  );
  final state = GoRouterState(
    router.configuration,
    uri: Uri.parse(path),
    matchedLocation: path,
    fullPath: path,
    pathParameters: const {},
    pageKey: ValueKey<String>(path),
  );
  final pageBuilder = route.pageBuilder;
  if (pageBuilder != null) return pageBuilder(context, state);
  // A plain `builder` route gets go_router's MaterialPage.
  return MaterialPage<void>(child: route.builder!(context, state));
}

void main() {
  testWidgets(
    'on a phone, every rail tool is pushed with the slide and back-swipe',
    (tester) async {
      await tester.pumpWidget(const SizedBox());
      final context = tester.element(find.byType(SizedBox));
      for (final tool in railTools) {
        // NoTransitionPage has neither the slide nor the edge-swipe back:
        // the screen just appears and the only way out is a back button.
        expect(
          _pageFor(context, tool.path, isWeb: false),
          isA<MaterialPage<Object?>>(),
          reason: tool.label,
        );
      }
    },
  );

  testWidgets('on the web, rail tools still switch in place', (tester) async {
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    for (final tool in railTools) {
      expect(
        _pageFor(context, tool.path, isWeb: true),
        isA<NoTransitionPage<Object?>>(),
        reason: tool.label,
      );
    }
  });
}
