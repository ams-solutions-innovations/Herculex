import 'package:flutter/services.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:permission_handler/permission_handler.dart';

// The sentence in front of "Open Settings" says what the access is for.
const _noCamera = 'Camera access is off. Herculex uses it to take this photo.';
const _noPhotos = 'Photo access is off. Herculex uses it to add your picture.';

/// image_picker's error codes for a refused or blocked permission.
const _refusals = <String, String>{
  'camera_access_denied': _noCamera,
  'camera_access_restricted': _noCamera,
  'photo_access_denied': _noPhotos,
  'photo_access_restricted': _noPhotos,
};

/// Runs an image_picker call. A refused camera or photo permission becomes a
/// notice with a way to Settings, and reads as [ifRefused] ("nothing
/// picked"), instead of an error nobody handles. Every other failure is passed
/// on.
///
/// Take [notices] with `AppNotice.of(context)` before the first await: the
/// caller's context may be gone once the picker returns.
Future<T?> pickOrExplain<T>(
  AppNotices notices,
  Future<T?> Function() pick, {
  T? ifRefused,
  Future<bool> Function() openSettings = openAppSettings,
}) async {
  try {
    return await pick();
  } on PlatformException catch (e) {
    final message = _refusals[e.code];
    if (message == null) rethrow;
    notices.show(
      message,
      title: 'Not allowed',
      kind: AppNoticeKind.info,
      actionLabel: 'Open Settings',
      onAction: openSettings,
    );
    return ifRefused;
  }
}
