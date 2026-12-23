import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/workout_scan/domain/hevy_text_parser.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';
import 'package:image_picker/image_picker.dart' show XFile;

/// Screenshots of one workout read in a single request. A long routine takes
/// several scrolls; more than this would not fit the function's time budget.
const maxScanPhotos = 6;

/// Why a reading could not even be asked for, in words for the user.
class WorkoutScanException implements Exception {
  const WorkoutScanException(this.message);
  final String message;

  @override
  String toString() => message;
}

final workoutScanServiceProvider = Provider<WorkoutScanService>(
  (ref) => WorkoutScanService(ref.watch(geminiBackendProvider)),
);

/// Reads workout screenshots into an editable draft. The AI only reads: the
/// draft is saved by the user, through the repository, after a review.
class WorkoutScanService {
  const WorkoutScanService(this._backend);

  final GeminiBackend _backend;

  /// Reads a pasted workout. Text copied from Hevy is read on the phone, free
  /// and offline; anything else goes to the AI. An empty draft means nothing
  /// was understood.
  Future<ScannedWorkout> readText(String text) async {
    final local = parseHevyText(text);
    if (local != null) return local;
    final backend = _backend;
    const unavailable = WorkoutScanException(
      'Reading free text is not available yet. Text copied from Hevy works.',
    );
    if (backend is! WorkoutTextBackend) throw unavailable;
    try {
      final result = await (backend as WorkoutTextBackend).analyzeWorkoutText(
        text,
      );
      return ScannedWorkout.fromResult(result);
    } on AiBackendException catch (e) {
      // The Edge Function is deployed by hand, so an app can be ahead of it.
      if (_isUnknownKind(e)) throw unavailable;
      rethrow;
    }
  }

  static bool _isUnknownKind(AiBackendException e) =>
      e.kind == AiFailureKind.invalidInput &&
      e.message.contains('Unsupported Herculex AI analysis kind');

  Future<ScannedWorkout> read({
    required List<XFile> images,
    String? userNote,
  }) async {
    if (images.isEmpty) {
      throw ArgumentError.value(images, 'images', 'needs an image');
    }
    final backend = _backend;
    if (backend is! WorkoutPhotosBackend) {
      throw const WorkoutScanException(
        'Reading workout photos is not available in this build.',
      );
    }
    final photos = <AiPhoto>[
      for (final image in images.take(maxScanPhotos))
        (bytes: await image.readAsBytes(), mimeType: _mimeType(image)),
    ];
    try {
      final result = await (backend as WorkoutPhotosBackend)
          .analyzeWorkoutPhotos(photos: photos, userNote: userNote);
      return ScannedWorkout.fromResult(result);
    } on AiBackendException catch (e) {
      // The Edge Function is deployed by hand, so an app can be ahead of it.
      if (_isUnknownKind(e)) {
        throw const WorkoutScanException(
          'Reading workout photos is not available yet. It needs an update '
          'to Herculex AI on the server. Nothing was used up; try again '
          'later.',
        );
      }
      rethrow;
    }
  }

  static String _mimeType(XFile image) {
    final reported = image.mimeType;
    if (reported != null && reported.startsWith('image/')) return reported;
    final name = (image.name.isEmpty ? image.path : image.name).toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}
