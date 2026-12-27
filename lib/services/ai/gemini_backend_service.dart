import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/env.dart';
import 'package:herculex/services/ai/ai_backend_exception.dart';
import 'package:herculex/services/ai/ai_backends.dart';
import 'package:herculex/services/ai/gemini_backend.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
export 'package:herculex/services/ai/ai_backend_exception.dart';
export 'package:herculex/services/ai/ai_backends.dart';
export 'package:herculex/services/ai/gemini_backend.dart';

const dreamPhysiqueImageConsentVersion = 'dream_physique_images_v1';

final geminiBackendProvider = Provider<GeminiBackend>((ref) {
  if (!Env.hasSupabase) {
    return const UnconfiguredGeminiBackend();
  }
  return SupabaseGeminiBackend(Supabase.instance.client);
});

final physiqueCheckInBackendProvider = Provider<PhysiqueCheckInBackend>((ref) {
  final backend = ref.watch(geminiBackendProvider);
  if (backend is PhysiqueCheckInBackend) {
    return backend as PhysiqueCheckInBackend;
  }
  return const UnconfiguredGeminiBackend();
});

final weeklyReportBackendProvider = Provider<WeeklyReportBackend>((ref) {
  final backend = ref.watch(geminiBackendProvider);
  if (backend is WeeklyReportBackend) {
    return backend as WeeklyReportBackend;
  }
  return const UnconfiguredGeminiBackend();
});

class SupabaseGeminiBackend
    implements
        GeminiBackend,
        FoodPhotosBackend,
        RamblerMealBackend,
        WorkoutPhotosBackend,
        WorkoutTextBackend,
        PhysiqueCheckInBackend,
        WeeklyReportBackend,
        SleepCoachBackend {
  const SupabaseGeminiBackend(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<String, dynamic>> analyzeFoodPhoto({
    required List<int> imageBytes,
    required String mimeType,
    String? userNote,
  }) async {
    final data = await _invoke({
      'kind': 'food_photo',
      'image': _imagePayload(imageBytes, mimeType),
      'userNote': userNote,
    });
    return _resultMap(data);
  }

  /// The first photo goes in `image`, exactly as before, and all of them in
  /// `images`. A function that predates `images` reads the first photo only
  /// and answers as it always did.
  @override
  Future<Map<String, dynamic>> analyzeFoodPhotos({
    required List<FoodPhoto> photos,
    String? userNote,
  }) async {
    final payload = [
      for (final p in photos) _imagePayload(p.bytes, p.mimeType),
    ];
    final data = await _invoke({
      'kind': 'food_photo',
      'image': payload.first,
      'images': payload,
      'userNote': userNote,
    });
    return _resultMap(data);
  }

  @override
  Future<Map<String, dynamic>> analyzeWorkoutText(String text) async {
    final data = await _invoke({'kind': 'workout_plan_text', 'text': text});
    return _resultMap(data);
  }

  /// Screenshots only ever travel as a list. A function that predates the
  /// `workout_plan_photo` kind refuses it before spending any quota.
  @override
  Future<Map<String, dynamic>> analyzeWorkoutPhotos({
    required List<AiPhoto> photos,
    String? userNote,
  }) async {
    final data = await _invoke({
      'kind': 'workout_plan_photo',
      'images': [for (final p in photos) _imagePayload(p.bytes, p.mimeType)],
      'userNote': userNote,
    });
    return _resultMap(data);
  }

  @override
  Future<Map<String, dynamic>> analyzeNutritionLabel({
    required List<int> imageBytes,
    required String mimeType,
    required String ocrText,
  }) async {
    final data = await _invoke({
      'kind': 'nutrition_label',
      'image': _imagePayload(imageBytes, mimeType),
      'ocrText': ocrText,
    });
    return _resultMap(data);
  }

  @override
  Future<String> identifyExercise({
    required List<int> imageBytes,
    required String mimeType,
  }) async {
    final data = await _invoke({
      'kind': 'exercise_identification',
      'image': _imagePayload(imageBytes, mimeType),
    });
    final text = data['text'];
    if (text is String && text.isNotEmpty) {
      return text.trim();
    }
    final result = data['result'];
    if (result is Map && result['identifiedName'] is String) {
      return (result['identifiedName'] as String).trim();
    }
    throw Exception('AI analysis returned an invalid exercise response.');
  }

  @override
  Future<Map<String, dynamic>> identifyExerciseDetailed({
    required List<int> imageBytes,
    required String mimeType,
  }) async {
    final data = await _invoke({
      'kind': 'exercise_identification',
      'image': _imagePayload(imageBytes, mimeType),
    });
    final result = data['result'];
    if (result is Map<String, dynamic>) {
      return result;
    }
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    final text = data['text'];
    return {
      'identifiedName': text is String ? text.trim() : 'Unknown',
      'confidence': text != null && text != 'Unknown' ? 0.8 : 0.0,
    };
  }

  @override
  Future<Map<String, dynamic>> analyzeSupplementPhoto({
    required List<int> imageBytes,
    required String mimeType,
    String? userNote,
  }) async {
    final data = await _invoke({
      'kind': 'supplement_photo',
      'image': _imagePayload(imageBytes, mimeType),
      'userNote': userNote,
    });
    return _resultMap(data);
  }

  @override
  Future<Map<String, dynamic>> analyzeBarcodeProduct({
    required List<int> imageBytes,
    required String mimeType,
    required String barcode,
    String? userNote,
  }) async {
    final data = await _invoke({
      'kind': 'barcode_product',
      'image': _imagePayload(imageBytes, mimeType),
      'barcode': barcode,
      'userNote': userNote,
    });
    return _resultMap(data);
  }

  @override
  Future<Map<String, dynamic>> estimateBodyFat({
    required List<Map<String, dynamic>> images,
    Map<String, dynamic>? biometrics,
    String? userNote,
  }) async {
    final payloadImages = images.map((img) {
      final bytes = img['bytes'] as List<int>;
      final mime = img['mimeType'] as String;
      return _imagePayload(bytes, mime);
    }).toList();

    final data = await _invoke({
      'kind': 'body_fat_estimate',
      'images': payloadImages,
      'biometrics': biometrics,
      'userNote': userNote,
      if (payloadImages.isNotEmpty)
        'privacyConsent': {
          'version': dreamPhysiqueImageConsentVersion,
          'granted': true,
        },
    });
    return _resultMap(data);
  }

  @override
  Future<Map<String, dynamic>> analyzeDreamPhysique({
    required List<Map<String, dynamic>> currentImages,
    required List<Map<String, dynamic>> targetImages,
    Map<String, dynamic>? biometrics,
    String? userNote,
  }) async {
    final payloadCurrent = currentImages.map((img) {
      final bytes = img['bytes'] as List<int>;
      final mime = img['mimeType'] as String;
      return _imagePayload(bytes, mime);
    }).toList();
    final payloadTarget = targetImages.map((img) {
      final bytes = img['bytes'] as List<int>;
      final mime = img['mimeType'] as String;
      return _imagePayload(bytes, mime);
    }).toList();

    final data = await _invoke({
      'kind': 'dream_physique',
      'currentImages': payloadCurrent,
      'targetImages': payloadTarget,
      'biometrics': biometrics,
      'userNote': userNote,
      // DreamPhysiqueService only reaches this call after the user has
      // accepted the matching, versioned notice in the UI. The Edge Function
      // rejects requests from older clients that do not send this assertion.
      'privacyConsent': {
        'version': dreamPhysiqueImageConsentVersion,
        'granted': true,
      },
    });
    return _resultMap(data);
  }

  @override
  Future<Map<String, dynamic>> analyzeRamblerText({
    required String text,
    String? preferredMealKey,
  }) async {
    final data = await _invoke({
      'kind': 'rambler_food',
      'text': text,
      'mealKey': preferredMealKey,
    });
    return _resultMap(data);
  }

  @override
  Future<Map<String, dynamic>> analyzeRamblerMeal({
    required String text,
    required List<AiPhoto> photos,
    required List<({String key, String label})> mealSlots,
    String? preferredMealKey,
  }) async {
    final data = await _invoke({
      'kind': 'rambler_food',
      'text': text,
      'mealKey': preferredMealKey,
      'mealSlots': [
        for (final s in mealSlots) {'key': s.key, 'label': s.label},
      ],
      if (photos.isNotEmpty)
        'images': [for (final p in photos) _imagePayload(p.bytes, p.mimeType)],
    });
    return _resultMap(data);
  }

  @override
  Future<(Map<String, dynamic> result, Map<String, dynamic> provenance)>
  generateProgramBrief({
    required Map<String, dynamic> profileInputs,
    String? userNote,
  }) async {
    final data = await _invoke({
      'kind': 'program_brief',
      'profileInputs': profileInputs,
      'userNote': userNote,
    });
    return _resultWithProvenance(data);
  }

  @override
  Future<(Map<String, dynamic> result, Map<String, dynamic> provenance)>
  analyzePhysiqueCheckIn({
    required List<Map<String, dynamic>> baselineImages,
    required List<Map<String, dynamic>> currentImages,
    required Map<String, dynamic> context,
    String? userNote,
  }) async {
    Map<String, String> encode(Map<String, dynamic> img) => {
      ..._imagePayload(img['bytes'] as List<int>, img['mimeType'] as String),
      if (img['pose'] is String) 'pose': img['pose'] as String,
    };

    final data = await _invoke({
      'kind': 'physique_checkin',
      'baselineImages': baselineImages.map(encode).toList(),
      'currentImages': currentImages.map(encode).toList(),
      'checkinContext': context,
      'userNote': userNote,
      // The caller only reaches this after the user accepted the matching,
      // versioned photo privacy notice; the Edge Function rejects requests
      // without this assertion.
      'privacyConsent': {
        'version': dreamPhysiqueImageConsentVersion,
        'granted': true,
      },
    });
    return _resultWithProvenance(data);
  }

  @override
  Future<(Map<String, dynamic> result, Map<String, dynamic> provenance)>
  generateWeeklyReportNarrative({required Map<String, dynamic> facts}) async {
    // No privacyConsent: the facts are numeric aggregates, not photos.
    final data = await _invoke({'kind': 'weekly_report', 'facts': facts});
    return _resultWithProvenance(data);
  }

  @override
  Future<(Map<String, dynamic> result, Map<String, dynamic> provenance)>
  generateSleepCoach({required Map<String, dynamic> facts}) async {
    // No privacyConsent: the facts are numeric aggregates, not photos.
    final data = await _invoke({'kind': 'sleep_coach', 'facts': facts});
    return _resultWithProvenance(data);
  }

  Future<Map<String, dynamic>> explainLabs(Map<String, dynamic> facts) async {
    final data = await _invoke({
      'kind': 'labs_report',
      'facts': facts,
      'privacyConsent': {'version': 'labs_summary_v1', 'granted': true},
    });
    return _resultWithProvenance(data).$1;
  }

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final elapsed = Stopwatch()..start();
    const deadline = Duration(seconds: 80);
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final remaining = deadline - elapsed.elapsed;
          if (remaining <= Duration.zero) {
            throw TimeoutException('AI request deadline');
          }
          final response = await _client.functions
              .invoke('gemini-analyze', body: body)
              .timeout(remaining);
          final raw = response.data;
          final data = raw is Map<String, dynamic>
              ? raw
              : raw is Map
              ? Map<String, dynamic>.from(raw)
              : null;
          if (data == null) {
            throw const AiBackendException(
              AiFailureKind.invalidResponse,
              'Herculex AI returned an incomplete response. Please try again.',
              retryable: true,
            );
          }
          if (response.status >= 400 || data['error'] is String) {
            throw AiBackendException.fromResponse(response.status, data);
          }
          return data;
        } on FunctionException catch (error) {
          // A gateway rejection has not consumed an AI quota unit. Refresh once.
          if (attempt == 0 &&
              error.status == 401 &&
              _client.auth.currentSession != null) {
            final remaining = deadline - elapsed.elapsed;
            if (remaining <= Duration.zero) {
              throw TimeoutException('AI request deadline');
            }
            try {
              await _client.auth.refreshSession().timeout(remaining);
            } on TimeoutException {
              rethrow;
            } on Object {
              throw const AiBackendException(
                AiFailureKind.authorization,
                'Please sign in again to use Herculex AI.',
              );
            }
            continue;
          }
          throw AiBackendException.fromResponse(error.status, error.details);
        }
      }
      throw const AiBackendException(
        AiFailureKind.authorization,
        'Please sign in again to use Herculex AI.',
      );
    } on TimeoutException {
      throw const AiBackendException(
        AiFailureKind.timeout,
        'Herculex AI took too long. Your input is kept; please try again.',
        retryable: true,
      );
    } on SocketException {
      throw const AiBackendException(
        AiFailureKind.unavailable,
        'Cannot connect to the server. Check your internet connection and try again.',
        retryable: true,
      );
    } on AiBackendException {
      rethrow;
    } on Object {
      throw const AiBackendException(
        AiFailureKind.unavailable,
        'Herculex AI could not connect. Your input is kept; please try again.',
        retryable: true,
      );
    }
  }

  Map<String, dynamic> _resultMap(Map<String, dynamic> data) {
    final result = data['result'];
    if (result is Map<String, dynamic>) {
      return result;
    }
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    throw const AiBackendException(
      AiFailureKind.invalidResponse,
      'Herculex AI returned an incomplete response. Please try again.',
      retryable: true,
    );
  }

  (Map<String, dynamic> result, Map<String, dynamic> provenance)
  _resultWithProvenance(Map<String, dynamic> data) {
    final result = _resultMap(data);
    final provenance = data['provenance'];
    return (
      result,
      provenance is Map<String, dynamic>
          ? provenance
          : provenance is Map
          ? Map<String, dynamic>.from(provenance)
          : <String, dynamic>{},
    );
  }

  Map<String, String> _imagePayload(List<int> imageBytes, String mimeType) => {
    'mimeType': mimeType,
    'data': base64Encode(imageBytes),
  };
}
