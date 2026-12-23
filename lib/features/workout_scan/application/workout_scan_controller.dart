import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/domain/import_log_entry.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/data/workout_scan_repository.dart';
import 'package:herculex/features/workout_scan/data/workout_scan_service.dart';
import 'package:herculex/features/workout_scan/domain/scan_match.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/services/ai/ai_backend_exception.dart';
import 'package:image_picker/image_picker.dart' show XFile;

final workoutScanRepositoryProvider = Provider<WorkoutScanRepository>((ref) {
  return WorkoutScanRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(templatesRepositoryProvider),
    ref.watch(workoutImportRepositoryProvider),
  );
});

sealed class WorkoutScanState {
  const WorkoutScanState();
}

/// Choosing the screenshots.
final class ScanPicking extends WorkoutScanState {
  final List<XFile> images;
  const ScanPicking(this.images);
}

final class ScanReading extends WorkoutScanState {
  final List<XFile> images;
  const ScanReading(this.images);
}

/// Nothing could be read. The images are kept so the user can try again.
final class ScanFailed extends WorkoutScanState {
  final String message;
  final List<XFile> images;
  const ScanFailed(this.message, this.images);
}

/// The draft, waiting for the user. Nothing is saved yet.
final class ScanReview extends WorkoutScanState {
  final ScannedWorkout draft;
  final List<ScanMatch> matches;

  /// The template name, or the workout's title when it is logged.
  final String title;
  final bool busy;

  /// Something the user should know that did not end the review.
  final String? notice;

  /// What the draft was read from.
  final ImportSource source;

  /// The known times of the workout; null estimates them from the sets.
  final ScanWindow? window;

  const ScanReview({
    required this.draft,
    required this.matches,
    required this.title,
    this.busy = false,
    this.notice,
    this.source = ImportSource.photo,
    this.window,
  });

  ScanReview copyWith({
    ScannedWorkout? draft,
    List<ScanMatch>? matches,
    String? title,
    bool? busy,
    String? notice,
    bool clearNotice = false,
    ScanWindow? window,
  }) => ScanReview(
    draft: draft ?? this.draft,
    matches: matches ?? this.matches,
    title: title ?? this.title,
    busy: busy ?? this.busy,
    notice: clearNotice ? null : notice ?? this.notice,
    source: source,
    window: window ?? this.window,
  );
}

final class ScanDone extends WorkoutScanState {
  final String headline;
  final String? detail;
  const ScanDone(this.headline, {this.detail});
}

final workoutScanControllerProvider =
    NotifierProvider.autoDispose<WorkoutScanController, WorkoutScanState>(
      WorkoutScanController.new,
    );

class WorkoutScanController extends AutoDisposeNotifier<WorkoutScanState> {
  @override
  WorkoutScanState build() => const ScanPicking([]);

  List<XFile> get _images => switch (state) {
    ScanPicking(:final images) ||
    ScanReading(:final images) ||
    ScanFailed(:final images) => images,
    _ => const [],
  };

  void addImages(List<XFile> picked) {
    final current = state;
    if (current is! ScanPicking && current is! ScanFailed) return;
    final room = maxScanPhotos - _images.length;
    state = ScanPicking([..._images, ...picked.take(room < 0 ? 0 : room)]);
  }

  void removeImage(int index) {
    final current = state;
    if (current is! ScanPicking && current is! ScanFailed) return;
    state = ScanPicking([
      for (var i = 0; i < _images.length; i++)
        if (i != index) _images[i],
    ]);
  }

  /// Sends the images and, if a workout is found, opens the review.
  Future<void> read({String? note}) async {
    final images = _images;
    if (images.isEmpty || state is ScanReading) return;
    state = ScanReading(images);
    try {
      final trimmed = note?.trim();
      final draft = await ref
          .read(workoutScanServiceProvider)
          .read(
            images: images,
            userNote: trimmed == null || trimmed.isEmpty ? null : trimmed,
          );
      if (draft.isEmpty) {
        state = ScanFailed(
          'No workout found in ${images.length == 1 ? 'that image' : 'those images'}. '
          'Try a clearer screenshot of the exercise list.',
          images,
        );
        return;
      }
      state = ScanReview(
        draft: draft,
        matches: await ref
            .read(workoutScanRepositoryProvider)
            .match(draft.exercises),
        title: draft.title ?? '',
      );
    } on WorkoutScanException catch (e) {
      state = ScanFailed(e.message, images);
    } on AiBackendException catch (e) {
      state = ScanFailed(e.message, images);
    } on Exception {
      state = ScanFailed(
        'Could not read the workout. Your photos are kept; please try again.',
        images,
      );
    }
  }

  void setTitle(String title) {
    final review = state;
    if (review is! ScanReview) return;
    state = review.copyWith(title: title);
  }

  Future<void> removeExercise(int index) async {
    final review = state;
    if (review is! ScanReview || review.busy) return;
    await _redraft(review, review.draft.withoutExercise(index));
  }

  Future<void> editExercise(int index, ScannedExercise exercise) async {
    final review = state;
    if (review is! ScanReview || review.busy) return;
    await _redraft(review, review.draft.withExercise(index, exercise));
  }

  Future<void> _redraft(ScanReview review, ScannedWorkout draft) async {
    final matches = await ref
        .read(workoutScanRepositoryProvider)
        .match(draft.exercises, source: review.source);
    state = review.copyWith(draft: draft, matches: matches, clearNotice: true);
  }

  Future<void> saveAsTemplate() async {
    final review = state;
    if (review is! ScanReview || review.busy || review.draft.isEmpty) return;
    final name = _titleOf(review);
    state = review.copyWith(busy: true, clearNotice: true);
    try {
      final saved = await ref
          .read(workoutScanRepositoryProvider)
          .saveAsTemplate(review.draft, name: name, source: review.source);
      state = ScanDone(
        'Saved “$name” as a template',
        detail: _createdLine(saved.createdExercises),
      );
    } on Exception {
      state = review.copyWith(
        busy: false,
        notice: 'Nothing was saved. Please try again.',
      );
    }
  }

  /// Logs the draft as a finished workout ending at [endedAt], now if null.
  Future<void> logAsWorkout({DateTime? endedAt}) async {
    final review = state;
    if (review is! ScanReview || review.busy || !review.draft.hasLoggableSets) {
      return;
    }
    final title = _titleOf(review);
    final now = ref.read(clockProvider).now();
    state = review.copyWith(busy: true, clearNotice: true);
    try {
      final outcome = await ref
          .read(workoutScanRepositoryProvider)
          .logAsWorkout(
            review.draft,
            endedAt: endedAt ?? now,
            title: title,
            source: review.source,
            window: review.window,
          );
      if (outcome.workouts == 0) {
        state = review.copyWith(
          busy: false,
          notice:
              'Nothing was added: it overlaps a workout you already logged '
              'at that time. Pick another time.',
        );
        return;
      }
      await ref
          .read(importLogStoreProvider)
          .add(
            ImportLogEntry(
              id: '${review.source.id}-${now.microsecondsSinceEpoch}',
              source: review.source,
              importedAt: now,
              workouts: outcome.workouts,
              sets: outcome.sets,
              skipped: outcome.skipped,
              createdExercises: outcome.createdExercises,
              sessionUuids: outcome.sessionUuids,
            ),
          );
      ref.invalidate(importLogProvider);
      state = ScanDone(
        'Logged “$title”',
        detail:
            '${outcome.sets} sets. ${_createdLine(outcome.createdExercises) ?? ''}'
                    'Undo it under Settings → Import workouts.'
                .trim(),
      );
    } on Exception {
      state = review.copyWith(
        busy: false,
        notice: 'Nothing was saved. Please try again.',
      );
    }
  }

  void reset() => state = const ScanPicking([]);

  static String _titleOf(ScanReview review) {
    final title = review.title.trim();
    if (title.isNotEmpty) return title;
    return review.source == ImportSource.text
        ? 'Workout from text'
        : 'Workout from photos';
  }

  static String? _createdLine(List<String> created) => created.isEmpty
      ? null
      : 'Added as custom exercises, because Herculex has no exact match: '
            '${created.join(', ')}. ';
}
