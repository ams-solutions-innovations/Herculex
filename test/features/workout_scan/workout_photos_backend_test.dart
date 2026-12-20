import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient _client(Future<http.Response> Function(http.Request) handler) {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-key',
    httpClient: MockClient(handler),
  );
  addTearDown(client.dispose);
  return client;
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('every screenshot goes in one workout_plan_photo request', () async {
    var calls = 0;
    final client = _client((request) async {
      calls++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['kind'], 'workout_plan_photo');
      final images = body['images'] as List;
      expect(images.map((i) => i['mimeType']), ['image/png', 'image/jpeg']);
      expect(images.map((i) => i['data']), [
        base64Encode([1, 2]),
        base64Encode([3]),
      ]);
      expect(body['userNote'], 'weights in lb');
      // Unlike food photos, there is no legacy single `image`.
      expect(body.containsKey('image'), isFalse);
      return _json({
        'result': {
          'exercises': [
            {'name': 'Row', 'sets': []},
          ],
        },
      });
    });

    final result = await SupabaseGeminiBackend(client).analyzeWorkoutPhotos(
      photos: [
        (bytes: [1, 2], mimeType: 'image/png'),
        (bytes: [3], mimeType: 'image/jpeg'),
      ],
      userNote: 'weights in lb',
    );

    expect(calls, 1);
    expect((result['exercises'] as List).single['name'], 'Row');
  });

  test('a server that predates the kind answers as invalid input', () async {
    final client = _client(
      (_) async => _json({
        'error': 'Unsupported Herculex AI analysis kind.',
        'code': 'invalid_input',
        'retryable': false,
      }, 400),
    );
    await expectLater(
      SupabaseGeminiBackend(client).analyzeWorkoutPhotos(
        photos: [
          (bytes: [1], mimeType: 'image/png'),
        ],
      ),
      throwsA(
        isA<AiBackendException>()
            .having((e) => e.kind, 'kind', AiFailureKind.invalidInput)
            .having((e) => e.message, 'message', contains('Unsupported')),
      ),
    );
  });
}
