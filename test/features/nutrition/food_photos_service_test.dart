import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';
import 'package:herculex/services/ai/ai_backends.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';

Future<File> _photo(String name, List<int> bytes) async {
  final dir = await Directory.systemTemp.createTemp('herculex_photos_');
  return File('${dir.path}/$name').writeAsBytes(bytes);
}

const _reading = {
  'name': 'Chicken rice bowl',
  'estimatedServingGrams': 420,
  'portionAmount': 1,
  'portionUnit': 'bowl',
  'kcalPer100g': 160,
  'proteinPer100g': 12,
  'carbsPer100g': 18,
  'fatPer100g': 4,
  'rating': 8,
  'ratingReason': 'Balanced.',
};

/// The Edge Function that reads every photo of a meal at once.
class _MultiBackend extends UnconfiguredGeminiBackend
    implements FoodPhotosBackend {
  _MultiBackend({this.photosAnalyzed});

  final int? photosAnalyzed;
  final multiCalls = <List<FoodPhoto>>[];
  final singleCalls = <List<int>>[];
  String? lastNote;

  @override
  Future<Map<String, dynamic>> analyzeFoodPhotos({
    required List<FoodPhoto> photos,
    String? userNote,
  }) async {
    multiCalls.add(photos);
    lastNote = userNote;
    return {..._reading, 'photosAnalyzed': ?photosAnalyzed};
  }

  @override
  Future<Map<String, dynamic>> analyzeFoodPhoto({
    required List<int> imageBytes,
    required String mimeType,
    String? userNote,
  }) async {
    singleCalls.add(imageBytes);
    return _reading;
  }
}

/// A backend that only knows one photo per request.
class _SingleBackend extends UnconfiguredGeminiBackend {
  final singleCalls = <List<int>>[];

  @override
  Future<Map<String, dynamic>> analyzeFoodPhoto({
    required List<int> imageBytes,
    required String mimeType,
    String? userNote,
  }) async {
    singleCalls.add(imageBytes);
    return _reading;
  }
}

void main() {
  group('analyzeFoodPhotos', () {
    test('sends every photo in one request, in order', () async {
      final backend = _MultiBackend(photosAnalyzed: 3);
      final service = GeminiFoodAnalyzerService(backend);
      final files = [
        await _photo('label.jpg', [1]),
        await _photo('table.png', [2]),
        await _photo('plate.webp', [3]),
      ];

      final result = await service.analyzeFoodPhotos(
        imageFiles: files,
        userNote: 'big bowl',
      );

      expect(backend.multiCalls, hasLength(1));
      expect(backend.multiCalls.single.map((p) => p.bytes), [
        [1],
        [2],
        [3],
      ]);
      expect(backend.multiCalls.single.map((p) => p.mimeType), [
        'image/jpeg',
        'image/png',
        'image/webp',
      ]);
      expect(backend.lastNote, 'big bowl');
      expect(backend.singleCalls, isEmpty);
      expect(result.name, 'Chicken rice bowl');
      expect(result.photosAnalyzed, 3);
    });

    test(
      'one photo takes the single-photo path the old function knows',
      () async {
        final backend = _MultiBackend();
        final service = GeminiFoodAnalyzerService(backend);

        final result = await service.analyzeFoodPhotos(
          imageFiles: [
            await _photo('a.jpg', [9]),
          ],
        );

        expect(backend.multiCalls, isEmpty);
        expect(backend.singleCalls, [
          [9],
        ]);
        expect(result.photosAnalyzed, 1);
      },
    );

    test(
      'a backend without multi-photo support reads the first photo',
      () async {
        final backend = _SingleBackend();
        final service = GeminiFoodAnalyzerService(backend);

        final result = await service.analyzeFoodPhotos(
          imageFiles: [
            await _photo('a.jpg', [5]),
            await _photo('b.jpg', [6]),
          ],
        );

        expect(backend.singleCalls, [
          [5],
        ]);
        expect(result.photosAnalyzed, 1);
      },
    );

    test('the old function ignores the extras and says nothing, so the '
        'result counts one photo', () async {
      // It answers a multi-photo request from `image` alone and does not
      // report `photosAnalyzed`.
      final backend = _MultiBackend();
      final service = GeminiFoodAnalyzerService(backend);

      final result = await service.analyzeFoodPhotos(
        imageFiles: [
          await _photo('a.jpg', [1]),
          await _photo('b.jpg', [2]),
        ],
      );

      expect(backend.multiCalls, hasLength(1));
      expect(result.photosAnalyzed, 1);
    });

    test('never sends more than three photos', () async {
      final backend = _MultiBackend(photosAnalyzed: 3);
      final service = GeminiFoodAnalyzerService(backend);

      await service.analyzeFoodPhotos(
        imageFiles: [
          for (var i = 1; i <= 5; i++) await _photo('p$i.jpg', [i]),
        ],
      );

      expect(backend.multiCalls.single, hasLength(3));
    });

    test('refuses an empty list', () async {
      final service = GeminiFoodAnalyzerService(_MultiBackend());

      expect(
        () => service.analyzeFoodPhotos(imageFiles: const []),
        throwsArgumentError,
      );
    });
  });
}
