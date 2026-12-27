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

/// One image sent to the model.
typedef AiPhoto = ({List<int> bytes, String mimeType});

/// One photo of a meal.
typedef FoodPhoto = AiPhoto;

/// Reads up to three photos of one meal (label, nutrition table, plate) in a
/// single request. The reading is a draft: the AI never writes to the diary.
abstract interface class FoodPhotosBackend {
  Future<Map<String, dynamic>> analyzeFoodPhotos({
    required List<FoodPhoto> photos,
    String? userNote,
  });
}

/// Reads a pasted workout the app's own reader did not understand. The reply
/// has the shape of a screenshot reading, and is a draft the user reviews.
abstract interface class WorkoutTextBackend {
  Future<Map<String, dynamic>> analyzeWorkoutText(String text);
}

/// Reads screenshots of one workout (a routine from another app, a plan from
/// social media) in a single request. The reading is a draft the user
/// reviews: the AI never writes to the database.
abstract interface class WorkoutPhotosBackend {
  Future<Map<String, dynamic>> analyzeWorkoutPhotos({
    required List<AiPhoto> photos,
    String? userNote,
  });
}

/// Reads a described and/or photographed meal into foods, each with the meal
/// it belongs to. A draft the user reviews: the AI never writes to the diary.
abstract interface class RamblerMealBackend {
  Future<Map<String, dynamic>> analyzeRamblerMeal({
    required String text,
    required List<AiPhoto> photos,
    required List<({String key, String label})> mealSlots,
    String? preferredMealKey,
  });
}
