import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

// Generic JPEG sanitising for every photo the app stores: progress photos,
// workout photos and physique check-ins. Lives in `core/` because
// `LocalPhotoStore` needs it and `core/` may not import `features/`;
// `physique_photo_sanitizer.dart` re-exports it.

class PhotoSanitizeException implements Exception {
  PhotoSanitizeException(this.message);

  final String message;

  @override
  String toString() => 'PhotoSanitizeException: $message';
}

const int _storedLongSide = 2048;

/// Strips all metadata, bakes orientation, caps the long side at 2048 px.
/// Returns (jpeg bytes, width, height). Top-level so it can run in an isolate.
(Uint8List, int, int) sanitizeJpegBytes(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) {
    throw PhotoSanitizeException('Unsupported or corrupt image');
  }
  var upright = img.bakeOrientation(decoded);
  // bakeOrientation copies every tag except orientation, so GPS would survive.
  upright.exif = img.ExifData();
  upright.iccProfile = null;
  final longSide = math.max(upright.width, upright.height);
  if (longSide > _storedLongSide) {
    upright = upright.width >= upright.height
        ? img.copyResize(
            upright,
            width: _storedLongSide,
            interpolation: img.Interpolation.linear,
          )
        : img.copyResize(
            upright,
            height: _storedLongSide,
            interpolation: img.Interpolation.linear,
          );
    upright.exif = img.ExifData();
    upright.iccProfile = null;
  }
  final bytes = Uint8List.fromList(img.encodeJpg(upright, quality: 88));
  return (bytes, upright.width, upright.height);
}
