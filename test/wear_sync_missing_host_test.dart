import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';

/// A phone with no watch host for a call (iPhone answers "not implemented" to
/// several of them, tests have no host at all) must treat it as a no-op. Most
/// callers do not await these, so an escaping `MissingPluginException` became
/// an unhandled error, and sometimes failed an unrelated test.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = WearSyncService();

  test('every watch call completes without a host', () async {
    final calls = <String, Future<void> Function()>{
      'sendAchievement': () => service.sendAchievementNotification(
        InAppNotificationItem.weightPr(
          exerciseName: 'Bench Press',
          weightFormatted: '100 kg',
        ),
      ),
      'syncMacros': () => service.syncMacros(2000, 150),
      'syncCns': () => service.syncCns(readinessPct: 80, status: 'ready'),
      'syncFastingSnapshot': () => service.syncFastingSnapshot('{}'),
      'syncQuickAddFoods': () => service.syncQuickAddFoods('[]'),
      'syncWorkouts': () => service.syncWorkouts('[]'),
      'syncCatalog': () => service.syncCatalog('[]'),
      'syncActiveSession': () => service.syncActiveSession('{}'),
      'syncMediaState': () => service.syncMediaState('{}'),
      'sendMediaActionNative': () => service.sendMediaActionNative('play'),
      'openMediaControlsPermission': service.openMediaControlsPermission,
      'endWorkoutOnWatch': () => service.endWorkoutOnWatch('id'),
      'markWatchWorkoutEnded': () => service.markWatchWorkoutEnded('id'),
    };

    for (final MapEntry(:key, :value) in calls.entries) {
      await expectLater(value(), completes, reason: key);
    }
  });

  test('reads answer "nothing there"', () async {
    expect(await service.syncRestTimer('{}'), isFalse);
    expect(await service.getMediaInfoNative(), isEmpty);
  });
}
