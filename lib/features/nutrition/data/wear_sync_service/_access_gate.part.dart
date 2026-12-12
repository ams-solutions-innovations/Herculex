part of '../wear_sync_service.dart';

/// The watch is part of the app: while the phone is signed out, or asking
/// whose its data is, the watch shows none of that data and can write none.
///
/// Static, like the handlers: every part of the app pushes through its own
/// [WearSyncService].
abstract final class WearAccessGate {
  static bool _blocked = false;

  static bool get isBlocked => _blocked;

  /// What carries the account's data to the watch.
  static const _held = <String>{
    'syncMacros',
    'syncCnsToWear',
    'syncFastingSnapshot',
    'syncQuickAddFoods',
    'syncWorkouts',
    'syncCatalog',
    'syncActiveSession',
    'syncRestTimer',
    'sendAchievement',
  };

  /// Past the gate: the empty snapshots have to reach the watch.
  static const _open = OptionalMethodChannel(WearSyncService.channelName);

  /// Overwrites what the watch holds with empty snapshots and sends no more
  /// until [unblock]. [fastingRevision] has to beat the watch's copy.
  static Future<void> block({required int fastingRevision}) async {
    if (_blocked) return;
    _blocked = true;
    for (final (method, arguments) in _blankSnapshots(fastingRevision)) {
      try {
        await _open.invokeMethod<void>(method, arguments);
      } on PlatformException catch (e) {
        debugPrint('Failed to blank the watch ($method): ${e.message}');
      }
    }
  }

  /// True when the watch had been locked, so it needs feeding again. The host
  /// is asked for whatever it kept while nothing was accepted.
  static bool unblock() {
    if (!_blocked) return false;
    _blocked = false;
    unawaited(
      _open
          .invokeMethod<void>('checkPendingWatchWorkout')
          .catchError((Object _) {}),
    );
    return true;
  }

  static List<(String, Map<String, dynamic>)> _blankSnapshots(int revision) {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    const nothing = <String>[];
    return [
      (
        'syncQuickAddFoods',
        {
          'quickadd_json': jsonEncode({
            'mealSlots': nothing,
            'items': nothing,
            'suggested': nothing,
            'recent': nothing,
            'recipes': nothing,
            'loggedEntries': nothing,
          }),
        },
      ),
      (
        'syncMacros',
        {
          'calories': 0,
          'protein': 0,
          'carbs': 0,
          'fats': 0,
          'fasting': '0h 0m',
          'weekly_tonnage': 0.0,
          'weekly_sets': 0,
          'weekly_volume_json': '[]',
          'nutrient_trends_json': '[]',
          'calorie_goal': 2000,
          'protein_goal': 150,
          'carbs_goal': 200,
          'fat_goal': 65,
          'water_goal': 2000,
          'water_ml': 0,
          'day': today,
        },
      ),
      (
        'syncFastingSnapshot',
        {
          'fasting_json': encodeFastingSnapshot(
            session: null,
            revision: revision,
          ),
        },
      ),
      ('syncWorkouts', {'workouts_json': '[]'}),
      ('syncCatalog', {'catalog_json': '[]'}),
      ('syncCnsToWear', {'readiness_pct': 0, 'status': ''}),
    ];
  }
}

/// Drops everything in [WearAccessGate._held] while the gate is shut, so no
/// sender has to ask.
class _GatedChannel extends OptionalMethodChannel {
  const _GatedChannel(super.name);

  @override
  Future<T?> invokeMethod<T>(String method, [dynamic arguments]) {
    if (WearAccessGate._blocked && WearAccessGate._held.contains(method)) {
      return Future<T?>.value();
    }
    return super.invokeMethod<T>(method, arguments);
  }
}
