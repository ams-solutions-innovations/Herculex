import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/shell/not_on_web_view.dart';
import 'package:herculex/features/sleep/presentation/views/sleep_tracking_view.dart';

/// The Sleep tab. Sleep reads the phone's health store, so the web build says
/// so instead.
class SleepTabView extends ConsumerWidget {
  const SleepTabView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(platformCapabilitiesProvider).hasHealthPlatform
      ? SleepTrackingView(
          active: ref.watch(mainTabIndexProvider) == MainTab.sleep.index,
        )
      : const NotOnWebView(from: AppRoutes.sleep, asTab: true);
}
