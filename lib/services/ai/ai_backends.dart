/// Narrow AI interfaces, kept apart from `GeminiBackend` so existing test
/// fakes of that interface keep compiling. Each returns evidence only; the AI
/// never writes to the database.
library;

abstract interface class PhysiqueCheckInBackend {
  Future<(Map<String, dynamic> result, Map<String, dynamic> provenance)>
  analyzePhysiqueCheckIn({
    required List<Map<String, dynamic>> baselineImages,
    required List<Map<String, dynamic>> currentImages,
    required Map<String, dynamic> context,
    String? userNote,
  });
}

abstract interface class WeeklyReportBackend {
  Future<(Map<String, dynamic> result, Map<String, dynamic> provenance)>
  generateWeeklyReportNarrative({required Map<String, dynamic> facts});
}

/// Takes numeric aggregates only (no dates, no food names) and returns words.
abstract interface class SleepCoachBackend {
  Future<(Map<String, dynamic> result, Map<String, dynamic> provenance)>
  generateSleepCoach({required Map<String, dynamic> facts});
}

/// One photo of a meal.
typedef FoodPhoto = ({List<int> bytes, String mimeType});

/// Reads up to three photos of one meal (label, nutrition table, plate) in a
/// single request. The reading is a draft: the AI never writes to the diary.
abstract interface class FoodPhotosBackend {
  Future<Map<String, dynamic>> analyzeFoodPhotos({
    required List<FoodPhoto> photos,
    String? userNote,
  });
}
