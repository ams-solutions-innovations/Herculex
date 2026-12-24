import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/features/workout_import/application/health_import_providers.dart';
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

/// The longest pasted text that is read.
const maxScanTextLength = 8000;

/// Choosing the screenshots.
final class ScanPicking extends WorkoutScanState {
  final List<XFile> images;
  const ScanPicking(this.images);
}

final class ScanReading extends WorkoutScanState {
  final List<XFile> images;

  /// The pasted text being read, null while images are.
  final String? text;

  const ScanReading(this.images, {this.text});
}

/// Nothing could be read. What was sent is kept so the user can try again.
final class ScanFailed extends WorkoutScanState {
  final String message;
  final List<XFile> images;
  final String? text;
  const ScanFailed(this.message, this.images, {this.text});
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

  /// The times of the workout; null means "finished now", with the length
  /// estimated from the sets.
  final ScanWindow? window;

  /// Whether the length of [window] still follows the number of sets.
  final bool lengthEstimated;

  const ScanReview({
    required this.draft,
    required this.matches,
    required this.title,
    this.busy = false,
    this.notice,
    this.source = ImportSource.photo,
    this.window,
    this.lengthEstimated = false,
  });

  /// Whether [window] comes from a health store: shown, not edited.
  bool get hasKnownTimes =>
      window?.healthId != null || window?.sessionId != null;

  ScanReview copyWith({
    ScannedWorkout? draft,
    List<ScanMatch>? matches,
    String? title,
    bool? busy,
    String? notice,
    bool clearNotice = false,
    ScanWindow? window,
    bool? lengthEstimated,
  }) => ScanReview(
    draft: draft ?? this.draft,
    matches: matches ?? this.matches,
    title: title ?? this.title,
    busy: busy ?? this.busy,
    notice: clearNotice ? null : notice ?? this.notice,
    source: source,
    window: window ?? this.window,
    lengthEstimated: lengthEstimated ?? this.lengthEstimated,
  );
}

final class ScanDone extends WorkoutScanState {
  final String headline;
  final String? detail;

  /// The workout that was logged, if one was.
  final int? sessionId;

  const ScanDone(this.headline, {this.detail, this.sessionId});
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

  /// Reads a pasted workout and opens the review. [window] is the workout the
  /// text is meant to fill, when the page was opened from one.
  Future<void> readText(String text, {ScanWindow? window}) async {
    if (text.trim().isEmpty || state is ScanReading) return;
    final images = _images;
    ScanFailed failed(String message) =>
        ScanFailed(message, images, text: text);
    state = ScanReading(images, text: text);
    try {
      final draft = await ref
          .read(workoutScanServiceProvider)
          .readText(text.trim());
      if (draft.isEmpty) {
        state = failed(
          'No exercises found in that text. Paste the whole workout, with '
          'its sets.',
        );
        return;
      }
      final known = window ?? await _healthWindowAt(draft.startedAt);
      state = ScanReview(
        draft: draft,
        matches: await ref
            .read(workoutScanRepositoryProvider)
            .match(draft.exercises, source: ImportSource.text),
        title: draft.title ?? '',
        source: ImportSource.text,
        window: known ?? _estimate(draft.startedAt, draft.estimatedLength),
        lengthEstimated: known == null,
      );
    } on WorkoutScanException catch (e) {
      state = failed(e.message);
    } on AiBackendException catch (e) {
      state = failed(e.message);
    } on Exception {
      state = failed('Could not read the workout. Please try again.');
    }
  }

  /// The health workout that [start] falls in: an imported summary still
  /// waiting for its exercises, else one the store has and Herculex does not.
  Future<ScanWindow?> _healthWindowAt(DateTime? start) async {
    if (start == null) return null;
    final imported = await ref
        .read(workoutScanRepositoryProvider)
        .healthSummaryAt(start);
    if (imported != null) return imported;
    // Listening keeps the autoDispose provider alive until it answers.
    final found = ref.listen(missedHealthWorkoutsProvider.future, (_, _) {});
    try {
      for (final w in await found.read()) {
        if (start.isBefore(w.start) || start.isAfter(w.end)) continue;
        return ScanWindow(
          startedAt: w.start,
          endedAt: w.end,
          caloriesKcal: w.kcal,
          healthId: w.id,
        );
      }
      return null;
    } on Exception {
      return null;
    } finally {
      found.close();
    }
  }

  /// [length] from [start], never ending later than now.
  ScanWindow _estimate(DateTime? start, Duration length) {
    final now = ref.read(clockProvider).now();
    final from = start != null && start.isBefore(now)
        ? start
        : now.subtract(length);
    final end = from.add(length);
    return ScanWindow(startedAt: from, endedAt: end.isAfter(now) ? now : end);
  }

  /// The user's own start or length for a text that carries no end.
  void setTimes({DateTime? start, Duration? length}) {
    final review = state;
    if (review is! ScanReview || review.busy || review.hasKnownTimes) return;
    final window = review.window;
    if (window == null) return;
    final keep = review.lengthEstimated
        ? review.draft.estimatedLength
        : window.endedAt.difference(window.startedAt);
    state = review.copyWith(
      window: _estimate(start ?? window.startedAt, length ?? keep),
      lengthEstimated: review.lengthEstimated && length == null,
      clearNotice: true,
    );
  }

  /// Takes [name] for the exercise at [index], and for every other block of
  /// the same exercise.
  Future<void> useExercise(int index, String name) async {
    final review = state;
    if (review is! ScanReview || review.busy) return;
    final exercises = review.draft.exercises;
    if (index >= exercises.length) return;
    final old = exercises[index].name;
    await _redraft(
      review,
      review.draft.copyWith(
        exercises: [
          for (final e in exercises) e.name == old ? e.copyWith(name: name) : e,
        ],
      ),
    );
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
    final window = review.window;
    state = review.copyWith(
      draft: draft,
      matches: matches,
      window: review.lengthEstimated && window != null
          ? _estimate(window.startedAt, draft.estimatedLength)
          : null,
      clearNotice: true,
    );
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
              'at that time.${review.hasKnownTimes ? '' : ' Pick another time.'}',
        );
        return;
      }
      // The health workout these times came from is now in Herculex.
      if (review.window?.healthId case final healthId?) {
        await ref.read(handledHealthWorkoutsStoreProvider).add([healthId]);
        ref.invalidate(missedHealthWorkoutsProvider);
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
      final sessionId = await ref
          .read(workoutScanRepositoryProvider)
          .sessionIdFor(outcome.sessionUuids.first);
      state = ScanDone(
        'Logged “$title”',
        detail:
            '${outcome.sets} sets. ${_createdLine(outcome.createdExercises) ?? ''}'
                    'Undo it under Settings → Import workouts.'
                .trim(),
        sessionId: sessionId,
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
