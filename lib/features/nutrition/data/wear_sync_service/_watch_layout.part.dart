part of '../wear_sync_service.dart';

/// The Apple Watch's arrangement of its own screens. Wear OS is never sent it.
extension WatchLayoutSync on WearSyncService {
  Future<void> syncWatchLayout(String layoutJson) async {
    try {
      await WearSyncService._channel.invokeMethod('syncWatchLayout', {
        'layout_json': layoutJson,
      });
    } on PlatformException catch (e) {
      debugPrint('Failed to sync the watch layout: ${e.message}');
    }
  }
}
