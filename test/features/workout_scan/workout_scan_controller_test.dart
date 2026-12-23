import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/workout_import/application/workout_import_providers.dart';
import 'package:herculex/features/workout_import/data/workout_import_repository.dart';
import 'package:herculex/features/workout_import/domain/imported_workout.dart';
import 'package:herculex/features/workout_scan/application/workout_scan_controller.dart';
import 'package:herculex/features/workout_scan/data/workout_scan_repository.dart';
import 'package:herculex/features/workout_scan/data/workout_scan_service.dart';
import 'package:herculex/features/workout_scan/domain/scan_match.dart';
import 'package:herculex/features/workout_scan/domain/scan_window.dart';
import 'package:herculex/features/workout_scan/domain/scanned_workout.dart';
import 'package:herculex/services/ai/ai_backend_exception.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_clock.dart';

XFile _image(int i) =>
    XFile.fromData(Uint8List.fromList([i]), name: 's$i.png', path: 's$i.png');

const _draft = ScannedWorkout(
  title: 'Pull day',
  photosAnalyzed: 2,
  exercises: [
    ScannedExercise(
      name: 'Lat Pulldown',
      sets: [ScannedSet(reps: 10, weightKg: 50)],
    ),
    ScannedExercise(
      name: 'Odd Machine Row',
      sets: [ScannedSet(reps: 12, weightKg: 30)],
    ),
  ],
);

class _FakeService implements WorkoutScanService {
  ScannedWorkout reply = _draft;
  Object? failure;
  final reads = <List<XFile>>[];
  String? note;

  @override
  Future<ScannedWorkout> readText(String text) async => reply;

  @override
  Future<ScannedWorkout> read({
    required List<XFile> images,
    String? userNote,
  }) async {
    reads.add(images);
    note = userNote;
    if (failure != null) throw failure!;
    return reply;
  }
}

class _FakeRepo implements WorkoutScanRepository {
  final matchCalls = <List<String>>[];
  final templates = <(ScannedWorkout, String)>[];
  final logged = <(ScannedWorkout, DateTime, String)>[];
  int loggedWorkouts = 1;
  Object? saveFailure;

  @override
  Future<List<ScanMatch>> match(
    List<ScannedExercise> exercises, {
    ImportSource source = ImportSource.photo,
  }) async {
    matchCalls.add([for (final e in exercises) e.name]);
    return [
      for (final e in exercises)
        e.name == 'Lat Pulldown'
            ? const ScanMatch.existing('Lat Pulldown (Wide Grip)')
            : const ScanMatch.created(),
    ];
  }

  @override
  Future<SavedScanTemplate> saveAsTemplate(
    ScannedWorkout draft, {
    required String name,
    ImportSource source = ImportSource.photo,
  }) async {
    if (saveFailure != null) throw saveFailure!;
    templates.add((draft, name));
    return SavedScanTemplate(
      WorkoutTemplateData(id: 7, name: name, createdAt: DateTime(2026, 12, 20)),
      const ['Odd Machine Row'],
    );
  }

  @override
  Future<ImportOutcome> logAsWorkout(
    ScannedWorkout draft, {
    required DateTime endedAt,
    required String title,
    ImportSource source = ImportSource.photo,
    ScanWindow? window,
  }) async {
    logged.add((draft, endedAt, title));
    return ImportOutcome(
      workouts: loggedWorkouts,
      sets: draft.setCount,
      skipped: loggedWorkouts == 0 ? 1 : 0,
      createdExercises: const ['Odd Machine Row'],
      sessionUuids: loggedWorkouts == 0 ? const [] : const ['uuid-1'],
    );
  }

  @override
  Future<int?> sessionIdFor(String sessionUuid) async => 42;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeService service;
  late _FakeRepo repo;
  late ProviderContainer container;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    service = _FakeService();
    repo = _FakeRepo();
    container = ProviderContainer(
      overrides: [
        workoutScanServiceProvider.overrideWithValue(service),
        workoutScanRepositoryProvider.overrideWithValue(repo),
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 20, 18))),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(container.dispose);
    container.listen(workoutScanControllerProvider, (_, _) {});
  });

  WorkoutScanController controller() =>
      container.read(workoutScanControllerProvider.notifier);
  WorkoutScanState state() => container.read(workoutScanControllerProvider);

  Future<ScanReview> toReview() async {
    controller().addImages([_image(1), _image(2)]);
    await controller().read();
    return state() as ScanReview;
  }

  group('choosing images', () {
    test('starts empty and keeps at most six, in order', () {
      expect((state() as ScanPicking).images, isEmpty);
      controller().addImages([for (var i = 0; i < 4; i++) _image(i)]);
      controller().addImages([for (var i = 4; i < 9; i++) _image(i)]);
      final images = (state() as ScanPicking).images;
      expect(images, hasLength(maxScanPhotos));
      expect(images.map((f) => f.name), [
        for (var i = 0; i < 6; i++) 's$i.png',
      ]);
    });

    test('an image can be removed before reading', () {
      controller().addImages([_image(1), _image(2), _image(3)]);
      controller().removeImage(1);
      expect((state() as ScanPicking).images.map((f) => f.name), [
        's1.png',
        's3.png',
      ]);
    });

    test('reading with no image does nothing', () async {
      await controller().read();
      expect(service.reads, isEmpty);
      expect(state(), isA<ScanPicking>());
    });
  });

  group('reading', () {
    test('goes to review with the draft, the matches and the title', () async {
      final review = await toReview();
      expect(service.reads.single, hasLength(2));
      expect(review.draft.exercises, hasLength(2));
      expect(review.matches.map((m) => m.isNew), [false, true]);
      expect(review.title, 'Pull day');
      expect(review.busy, isFalse);
    });

    test('a note goes with the images', () async {
      controller().addImages([_image(1)]);
      await controller().read(note: 'from Instagram');
      expect(service.note, 'from Instagram');
    });

    test('a blank note is not sent', () async {
      controller().addImages([_image(1)]);
      await controller().read(note: '   ');
      expect(service.note, isNull);
    });

    test('a workout with no exercises fails and keeps the images', () async {
      service.reply = const ScannedWorkout();
      controller().addImages([_image(1)]);
      await controller().read();
      final failed = state() as ScanFailed;
      expect(failed.message, contains('No workout'));
      expect(failed.images, hasLength(1));
    });

    test('a refusal from the service is shown in its own words', () async {
      service.failure = const WorkoutScanException('Not available yet.');
      controller().addImages([_image(1)]);
      await controller().read();
      expect((state() as ScanFailed).message, 'Not available yet.');
    });

    test('an AI failure is shown with its message', () async {
      service.failure = const AiBackendException(
        AiFailureKind.quota,
        'Workout photo scans (15/day) are used up.',
      );
      controller().addImages([_image(1)]);
      await controller().read();
      expect(
        (state() as ScanFailed).message,
        'Workout photo scans (15/day) are used up.',
      );
    });

    test('anything else is a plain message, never a stack trace', () async {
      service.failure = Exception('boom');
      controller().addImages([_image(1)]);
      await controller().read();
      final message = (state() as ScanFailed).message;
      expect(message, isNot(contains('boom')));
      expect(message, contains('try again'));
    });

    test('trying again from a failure reads the same images', () async {
      service.failure = Exception('boom');
      controller().addImages([_image(1)]);
      await controller().read();
      service.failure = null;
      await controller().read();
      expect(state(), isA<ScanReview>());
      expect(service.reads, hasLength(2));
    });
  });

  group('reviewing', () {
    test('removing an exercise re-matches what is left', () async {
      await toReview();
      await controller().removeExercise(0);
      final review = state() as ScanReview;
      expect(review.draft.exercises.map((e) => e.name), ['Odd Machine Row']);
      expect(repo.matchCalls.last, ['Odd Machine Row']);
      expect(review.matches.single.isNew, isTrue);
    });

    test('renaming an exercise matches the new name', () async {
      await toReview();
      await controller().editExercise(
        1,
        _draft.exercises[1].copyWith(name: 'Lat Pulldown'),
      );
      final review = state() as ScanReview;
      expect(review.draft.exercises[1].name, 'Lat Pulldown');
      expect(repo.matchCalls.last, ['Lat Pulldown', 'Lat Pulldown']);
    });

    test('the title can be changed and the draft is untouched', () async {
      await toReview();
      controller().setTitle('Back day');
      final review = state() as ScanReview;
      expect(review.title, 'Back day');
      expect(review.draft.exercises, hasLength(2));
    });
  });

  group('Save as template', () {
    test('saves the reviewed draft under the title and reports it', () async {
      await toReview();
      controller().setTitle('Back day');
      await controller().saveAsTemplate();
      expect(repo.templates.single.$2, 'Back day');
      final done = state() as ScanDone;
      expect(done.headline, 'Saved “Back day” as a template');
      expect(done.detail, contains('Odd Machine Row'));
    });

    test('a blank title falls back to a name', () async {
      await toReview();
      controller().setTitle('  ');
      await controller().saveAsTemplate();
      expect(repo.templates.single.$2, 'Workout from photos');
    });

    test('a failed save stays in review with the draft and says so', () async {
      await toReview();
      repo.saveFailure = Exception('disk');
      await controller().saveAsTemplate();
      final review = state() as ScanReview;
      expect(review.busy, isFalse);
      expect(review.notice, contains('Nothing was saved'));
      expect(review.draft.exercises, hasLength(2));
    });

    test('nothing is saved until the user asks', () async {
      await toReview();
      expect(repo.templates, isEmpty);
      expect(repo.logged, isEmpty);
    });
  });

  group('Log as workout', () {
    test(
      'logs the reviewed draft ending when asked and records the import',
      () async {
        await toReview();
        final end = DateTime(2026, 12, 20, 17, 30);
        await controller().logAsWorkout(endedAt: end);
        final (draft, endedAt, title) = repo.logged.single;
        expect(draft.exercises, hasLength(2));
        expect(endedAt, end);
        expect(title, 'Pull day');
        final done = state() as ScanDone;
        expect(done.headline, 'Logged “Pull day”');
        final log = container.read(importLogProvider);
        expect(log.single.source, ImportSource.photo);
        expect(log.single.sessionUuids, ['uuid-1']);
        expect(log.single.workouts, 1);
      },
    );

    test(
      'a workout that overlaps another is not added and is explained',
      () async {
        await toReview();
        repo.loggedWorkouts = 0;
        await controller().logAsWorkout(endedAt: DateTime(2026, 12, 20, 17));
        final review = state() as ScanReview;
        expect(review.notice, contains('overlaps'));
        expect(container.read(importLogProvider), isEmpty);
      },
    );

    test('with no time given it ends now, by the clock', () async {
      await toReview();
      await controller().logAsWorkout();
      expect(repo.logged.single.$2, DateTime(2026, 12, 20, 18));
    });
  });

  test('scanning again starts from nothing', () async {
    await toReview();
    await controller().saveAsTemplate();
    controller().reset();
    expect((state() as ScanPicking).images, isEmpty);
  });
}
