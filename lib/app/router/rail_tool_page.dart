import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';

/// The page for a screen the wide-window rail opens (`railTools`).
///
/// The rail switches between them in place, so on the web they appear without
/// a slide. A phone pushes them from Profile like any other screen, and needs
/// the slide and the edge-swipe back that come with it.
Page<void> railToolPage(
  PlatformCapabilities caps,
  GoRouterState state,
  Widget child,
) => caps.isWeb
    ? NoTransitionPage<void>(key: state.pageKey, child: child)
    : MaterialPage<void>(
        key: state.pageKey,
        name: state.name ?? state.path,
        restorationId: state.pageKey.value,
        child: child,
      );
