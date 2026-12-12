import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_reconnect_prompt.dart';

/// Whether to offer reconnecting Health: the phone was cleared for another
/// account while it was connected, and nobody has connected or dismissed
/// since.
final healthReconnectPromptProvider =
    NotifierProvider<HealthReconnectPromptNotifier, bool>(
      HealthReconnectPromptNotifier.new,
    );

class HealthReconnectPromptNotifier extends Notifier<bool> {
  @override
  bool build() {
    // Connecting from anywhere answers the prompt.
    ref.watch(healthPermissionStatusProvider);
    if (!ref.watch(platformCapabilitiesProvider).hasHealthPlatform) {
      return false;
    }
    final prefs = ref.watch(sharedPreferencesProvider);
    if (!(prefs.getBool(HealthReconnectPrompt.key) ?? false)) return false;
    return !HealthGrantStore(prefs).granted;
  }

  Future<void> dismiss() async {
    state = false;
    await ref.read(sharedPreferencesProvider).remove(HealthReconnectPrompt.key);
  }
}
