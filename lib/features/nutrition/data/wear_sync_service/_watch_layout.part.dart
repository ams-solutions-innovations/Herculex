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

  Future<void> markWatchLayoutCommandApplied(String commandId) async {
    try {
      await WearSyncService._channel.invokeMethod(
        'markWatchLayoutCommandApplied',
        {'command_id': commandId},
      );
    } on PlatformException catch (e) {
      debugPrint('Failed to ack the watch layout command: ${e.message}');
    }
  }
}

/// What the watch arranged, held until someone listens: the command can arrive
/// before the app has built.
class WatchLayoutInbox {
  static void Function(String commandJson)? _listener;
  static final List<String> _waiting = [];

  static void listen(void Function(String commandJson) listener) {
    _listener = listener;
    // After the caller has built: taking a command changes state.
    scheduleMicrotask(_drain);
  }

  static void _deliver(String? commandJson) {
    if (commandJson == null) return;
    _waiting.add(commandJson);
    _drain();
  }

  static void _drain() {
    while (_listener != null && _waiting.isNotEmpty) {
      _listener!(_waiting.removeAt(0));
    }
  }

  static void _reset() {
    _listener = null;
    _waiting.clear();
  }
}
