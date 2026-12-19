import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:herculex/features/coach/domain/coach_story_notification.dart';

/// Where a story notification goes while the app is running. The app sets the
/// callback.
class CoachStoryTaps {
  static Future<void> Function(String dateIso)? onOpen;

  /// True when [details] was a story notification, whether or not a callback
  /// is set.
  static Future<bool> dispatch(NotificationResponse details) async {
    final dateIso = coachStoryDateFromPayload(details.payload);
    if (dateIso == null) return false;
    await onOpen?.call(dateIso);
    return true;
  }
}
