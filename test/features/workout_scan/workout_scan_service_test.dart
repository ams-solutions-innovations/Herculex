import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/workout_scan/data/workout_scan_service.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';
import 'package:image_picker/image_picker.dart' show XFile;

XFile _image(String name, int byte, {String? mime}) => XFile.fromData(
  Uint8List.fromList([byte]),
  name: name,
  path: name,
  mimeType: mime,
);

const _reading = {
  'title': 'Pull day',
  'weightUnit': 'kg',
  'photosAnalyzed': 2,
  'exercises': [
    {
      'name': 'Lat Pulldown',
      'sets': [
        {'reps': 10, 'weight': 50},
      ],
    },
  ],
};

class _Backend extends UnconfiguredGeminiBackend
    implements WorkoutPhotosBackend {
  _Backend({this.reply = _reading, this.failure});

  final Map<String, dynamic> reply;
  final Object? failure;
  final calls = <List<AiPhoto>>[];
  String? note;

  @override
  Future<Map<String, dynamic>> analyzeWorkoutPhotos({
    required List<AiPhoto> photos,
    String? userNote,
  }) async {
    calls.add(photos);
    note = userNote;
    if (failure != null) throw failure!;
    return reply;
  }
}

class _TextBackend extends UnconfiguredGeminiBackend
    implements WorkoutTextBackend {
  _TextBackend({this.failure});

  final Object? failure;
  final texts = <String>[];

  @override
  Future<Map<String, dynamic>> analyzeWorkoutText(String text) async {
    texts.add(text);
    if (failure != null) throw failure!;
    return _reading;
  }
}

/// A backend from before workout photos: it has no such interface.
class _OldBackend implements GeminiBackend {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  group('WorkoutScanService.read', () {
    test('sends every image in one request, in order, with its type', () async {
      final backend = _Backend();
      final service = WorkoutScanService(backend);

      final workout = await service.read(
        images: [
          _image('one.png', 1),
          _image('two.jpg', 2),
          _image('three.webp', 3),
        ],
        userNote: 'from Instagram',
      );

      expect(backend.calls, hasLength(1));
      expect(backend.calls.single.map((p) => p.bytes), [
        [1],
        [2],
        [3],
      ]);
      expect(backend.calls.single.map((p) => p.mimeType), [
        'image/png',
        'image/jpeg',
        'image/webp',
      ]);
      expect(backend.note, 'from Instagram');
      expect(workout.title, 'Pull day');
      expect(workout.exercises.single.name, 'Lat Pulldown');
    });

    test('a type the picker reports wins over the file name', () async {
      final backend = _Backend();
      await WorkoutScanService(
        backend,
      ).read(images: [_image('shot', 1, mime: 'image/png')]);
      expect(backend.calls.single.single.mimeType, 'image/png');
    });

    test('only the first six images are sent', () async {
      final backend = _Backend();
      await WorkoutScanService(
        backend,
      ).read(images: [for (var i = 0; i < 9; i++) _image('s$i.jpg', i)]);
      expect(backend.calls.single, hasLength(maxScanPhotos));
      expect(maxScanPhotos, 6);
    });

    test('no images is a programming error, not a request', () async {
      final backend = _Backend();
      await expectLater(
        WorkoutScanService(backend).read(images: const []),
        throwsArgumentError,
      );
      expect(backend.calls, isEmpty);
    });

    test(
      'a reading with no exercises comes back empty for the screen',
      () async {
        final backend = _Backend(reply: const {'exercises': []});
        final workout = await WorkoutScanService(
          backend,
        ).read(images: [_image('a.jpg', 1)]);
        expect(workout.isEmpty, isTrue);
      },
    );

    test('a backend that cannot read workout photos says so', () async {
      await expectLater(
        WorkoutScanService(_OldBackend()).read(images: [_image('a.jpg', 1)]),
        throwsA(isA<WorkoutScanException>()),
      );
    });

    test('a build with no backend reports that AI is not configured', () async {
      await expectLater(
        WorkoutScanService(
          const UnconfiguredGeminiBackend(),
        ).read(images: [_image('a.jpg', 1)]),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('not configured'),
          ),
        ),
      );
    });

    test(
      'a server that predates workout photos is named, not blamed on the user',
      () async {
        final backend = _Backend(
          failure: const AiBackendException(
            AiFailureKind.invalidInput,
            'Unsupported Herculex AI analysis kind.',
          ),
        );
        await expectLater(
          WorkoutScanService(backend).read(images: [_image('a.jpg', 1)]),
          throwsA(
            isA<WorkoutScanException>().having(
              (e) => e.message,
              'message',
              contains('not available yet'),
            ),
          ),
        );
      },
    );

    test('other AI failures pass through untouched', () async {
      final quota = const AiBackendException(AiFailureKind.quota, 'Used up.');
      final backend = _Backend(failure: quota);
      await expectLater(
        WorkoutScanService(backend).read(images: [_image('a.jpg', 1)]),
        throwsA(same(quota)),
      );
    });
  });

  group('WorkoutScanService.readText', () {
    final hevy = File(
      'test/fixtures/hevy_text/kettlebell_circuit.txt',
    ).readAsStringSync();

    test('the AI is asked only about text the phone cannot read', () async {
      final backend = _TextBackend();
      final service = WorkoutScanService(backend);

      final local = await service.readText(hevy);
      expect(backend.texts, isEmpty);
      expect((local.exercises.length, local.readByAi), (11, false));

      final read = await service.readText('bench 3x5 at 80, then rows 3x10');
      expect(backend.texts, ['bench 3x5 at 80, then rows 3x10']);
      expect(read.exercises.single.name, 'Lat Pulldown');
      expect(read.readByAi, isTrue);
    });

    test('a server without the reader is explained', () async {
      final service = WorkoutScanService(
        _TextBackend(
          failure: const AiBackendException(
            AiFailureKind.invalidInput,
            'Unsupported Herculex AI analysis kind.',
          ),
        ),
      );
      await expectLater(
        service.readText('bench 3x5'),
        throwsA(
          isA<WorkoutScanException>().having(
            (e) => e.message,
            'message',
            'Reading free text is not available yet. Text copied from Hevy '
                'works.',
          ),
        ),
      );
    });

    test('any other failure keeps its own message', () async {
      const failure = AiBackendException(
        AiFailureKind.quota,
        'Today’s readings are used up.',
      );
      await expectLater(
        WorkoutScanService(
          _TextBackend(failure: failure),
        ).readText('bench 3x5'),
        throwsA(failure),
      );
    });
  });
}
