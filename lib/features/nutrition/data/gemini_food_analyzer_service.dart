import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/nutrition/domain/food_photo_merge.dart';
import 'package:herculex/features/nutrition/domain/food_portion.dart';
import 'package:herculex/features/nutrition/domain/nutrition_label.dart';
import 'package:herculex/services/ai/ai_backends.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';

class GeminiFoodAnalysisResult {
  final String name;
  final String? brand;
  final double estimatedServingGrams;
  final double portionAmount;
  final String portionUnit;
  final double kcalPer100g;
  final double proteinPer100g;
  final double carbsPer100g;
  final double fatPer100g;
  final double? fiberPer100g;
  final double rating;
  final String ratingReason;

  /// How many of the photos sent the reading is based on. A server that
  /// predates multi-photo analysis never says, which means one.
  final int photosAnalyzed;

  const GeminiFoodAnalysisResult({
    required this.name,
    this.brand = 'Herculex AI',
    required this.estimatedServingGrams,
    required this.portionAmount,
    required this.portionUnit,
    required this.kcalPer100g,
    required this.proteinPer100g,
    required this.carbsPer100g,
    required this.fatPer100g,
    this.fiberPer100g,
    required this.rating,
    required this.ratingReason,
    this.photosAnalyzed = 1,
  });

  /// The form fields this reading would fill in.
  Map<FoodField, String> toFields() => {
    FoodField.name: name,
    FoodField.portionAmount: portionAmount.toStringAsFixed(
      portionAmount % 1 == 0 ? 0 : 1,
    ),
    FoodField.portionUnit: portionUnit,
    FoodField.servingGrams: estimatedServingGrams.toStringAsFixed(0),
    FoodField.kcalPer100g: kcalPer100g.toStringAsFixed(0),
    FoodField.proteinPer100g: proteinPer100g.toStringAsFixed(1),
    FoodField.carbsPer100g: carbsPer100g.toStringAsFixed(1),
    FoodField.fatPer100g: fatPer100g.toStringAsFixed(1),
    FoodField.fiberPer100g: (fiberPer100g ?? 0).toStringAsFixed(1),
  };

  factory GeminiFoodAnalysisResult.fromJson(Map<String, dynamic> json) {
    return GeminiFoodAnalysisResult(
      name: json['name'] as String? ?? 'Unknown food',
      brand: json['brand'] as String? ?? 'Herculex AI',
      estimatedServingGrams:
          (json['estimatedServingGrams'] as num?)?.toDouble() ?? 100.0,
      portionAmount: (json['portionAmount'] as num?)?.toDouble() ?? 1.0,
      portionUnit: json['portionUnit'] as String? ?? 'serving',
      kcalPer100g: (json['kcalPer100g'] as num?)?.toDouble() ?? 0.0,
      proteinPer100g: (json['proteinPer100g'] as num?)?.toDouble() ?? 0.0,
      carbsPer100g: (json['carbsPer100g'] as num?)?.toDouble() ?? 0.0,
      fatPer100g: (json['fatPer100g'] as num?)?.toDouble() ?? 0.0,
      fiberPer100g: (json['fiberPer100g'] as num?)?.toDouble(),
      rating: (json['rating'] as num?)?.toDouble() ?? 7.0,
      ratingReason:
          json['ratingReason'] as String? ?? 'Evaluated with Herculex AI.',
      photosAnalyzed: (json['photosAnalyzed'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Result of a `barcode_product` Gemini lookup — the model identifies the
/// scanned product from its photo/barcode and searches the web for its real
/// nutrition facts. [found] is false when Gemini couldn't confidently
/// identify the product; callers must check it rather than trusting zeros.
class GeminiBarcodeProductResult {
  final bool found;
  final String name;
  final String? brand;
  final double servingGrams;
  final double portionAmount;
  final String portionUnit;
  final double kcalPer100g;
  final double proteinPer100g;
  final double carbsPer100g;
  final double fatPer100g;
  final double? fiberPer100g;
  final double? sodiumMgPer100g;
  final double confidence;

  /// The URLs the grounded search actually read, when the server returned
  /// any. Carried through to `product_catalogue_submissions` on publish:
  /// the model's own answer is not evidence of anything, but the pages it
  /// read are, and without them a wrong shared number is unfalsifiable.
  final List<String> groundingSources;

  const GeminiBarcodeProductResult({
    required this.found,
    required this.name,
    this.brand,
    required this.servingGrams,
    required this.portionAmount,
    required this.portionUnit,
    required this.kcalPer100g,
    required this.proteinPer100g,
    required this.carbsPer100g,
    required this.fatPer100g,
    this.fiberPer100g,
    this.sodiumMgPer100g,
    required this.confidence,
    this.groundingSources = const [],
  });

  factory GeminiBarcodeProductResult.fromJson(Map<String, dynamic> json) {
    return GeminiBarcodeProductResult(
      found: json['found'] as bool? ?? false,
      name: json['name'] as String? ?? 'Unknown product',
      brand: json['brand'] as String?,
      servingGrams: (json['servingGrams'] as num?)?.toDouble() ?? 100.0,
      portionAmount: (json['portionAmount'] as num?)?.toDouble() ?? 1.0,
      portionUnit: json['portionUnit'] as String? ?? 'serving',
      kcalPer100g: (json['kcalPer100g'] as num?)?.toDouble() ?? 0.0,
      proteinPer100g: (json['proteinPer100g'] as num?)?.toDouble() ?? 0.0,
      carbsPer100g: (json['carbsPer100g'] as num?)?.toDouble() ?? 0.0,
      fatPer100g: (json['fatPer100g'] as num?)?.toDouble() ?? 0.0,
      fiberPer100g: (json['fiberPer100g'] as num?)?.toDouble(),
      sodiumMgPer100g: (json['sodiumMgPer100g'] as num?)?.toDouble(),
      confidence: ((json['confidence'] as num?)?.toDouble() ?? 0.0).clamp(
        0.0,
        1.0,
      ),
      groundingSources:
          (json['groundingSources'] as List?)?.whereType<String>().toList() ??
          const [],
    );
  }

  /// What gets stored alongside the community submission. Null when the
  /// lookup was ungrounded — an absent evidence trail is more honest than an
  /// empty one that looks like it was checked.
  Object? get evidence =>
      groundingSources.isEmpty ? null : {'groundingSources': groundingSources};
}

class RamblerFoodItem {
  String name;
  double servingGrams;
  double portionAmount;
  String portionUnit;
  double kcalPer100g;
  double proteinPer100g;
  double carbsPer100g;
  double fatPer100g;
  double? fiberPer100g;
  double confidence;

  /// The meal the description put this food in, when the server says.
  final String? mealKey;

  RamblerFoodItem({
    this.mealKey,
    required this.name,
    required this.servingGrams,
    required this.portionAmount,
    this.portionUnit = 'g',
    required this.kcalPer100g,
    required this.proteinPer100g,
    required this.carbsPer100g,
    required this.fatPer100g,
    this.fiberPer100g,
    this.confidence = 0.9,
  });

  static const _measuredUnits = {
    'g',
    'gram',
    'grams',
    'ml',
    'millilitre',
    'millilitres',
  };

  /// The amount as a person says it: `2 kos`, `125 g`. [servingGrams] is the
  /// total mass of that amount, so it is not what the label shows.
  String get portionText =>
      '${FoodPortion.formatAmount(portionAmount)} ${portionUnit.trim()}'.trim();

  /// One tap of the amount buttons: a piece at a time for counted units, 25
  /// for grams and millilitres. The grams follow the amount. Never below one
  /// piece (10 for grams), and a tap down at the floor changes nothing.
  void stepPortion(int direction) {
    final measured = _measuredUnits.contains(portionUnit.trim().toLowerCase());
    final step = measured ? 25.0 : 1.0;
    final floor = measured ? 10.0 : 1.0;
    final gramsPerUnit = portionAmount > 0 ? servingGrams / portionAmount : 1.0;
    var next = portionAmount + direction * step;
    if (direction < 0 && next < floor) {
      next = portionAmount > floor ? floor : portionAmount;
    }
    portionAmount = next;
    servingGrams = gramsPerUnit * next;
  }

  double get totalKcal => (kcalPer100g * servingGrams / 100);
  double get totalProtein => (proteinPer100g * servingGrams / 100);
  double get totalCarbs => (carbsPer100g * servingGrams / 100);
  double get totalFat => (fatPer100g * servingGrams / 100);

  factory RamblerFoodItem.fromJson(Map<String, dynamic> json) {
    final servingGrams = (json['servingGrams'] as num?)?.toDouble() ?? 100.0;
    return RamblerFoodItem(
      mealKey: json['mealKey'] as String?,
      name: json['name'] as String? ?? 'Food item',
      servingGrams: servingGrams,
      portionAmount:
          (json['portionAmount'] as num?)?.toDouble() ?? servingGrams,
      portionUnit: json['portionUnit'] as String? ?? 'g',
      kcalPer100g: (json['kcalPer100g'] as num?)?.toDouble() ?? 0.0,
      proteinPer100g: (json['proteinPer100g'] as num?)?.toDouble() ?? 0.0,
      carbsPer100g: (json['carbsPer100g'] as num?)?.toDouble() ?? 0.0,
      fatPer100g: (json['fatPer100g'] as num?)?.toDouble() ?? 0.0,
      fiberPer100g: (json['fiberPer100g'] as num?)?.toDouble(),
      confidence: ((json['confidence'] as num?)?.toDouble() ?? 0.9).clamp(
        0.0,
        1.0,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'servingGrams': servingGrams,
    'portionAmount': portionAmount,
    'portionUnit': portionUnit,
    'kcalPer100g': kcalPer100g,
    'proteinPer100g': proteinPer100g,
    'carbsPer100g': carbsPer100g,
    'fatPer100g': fatPer100g,
    'fiberPer100g': fiberPer100g,
    'confidence': confidence,
  };
}

class RamblerFoodResult {
  final String? suggestedMealKey;
  final String? summary;
  final List<RamblerFoodItem> items;

  const RamblerFoodResult({
    this.suggestedMealKey,
    this.summary,
    required this.items,
  });

  factory RamblerFoodResult.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final itemsList = <RamblerFoodItem>[];
    if (rawItems is List) {
      for (final it in rawItems) {
        if (it is Map<String, dynamic>) {
          itemsList.add(RamblerFoodItem.fromJson(it));
        } else if (it is Map) {
          itemsList.add(
            RamblerFoodItem.fromJson(Map<String, dynamic>.from(it)),
          );
        }
      }
    }
    return RamblerFoodResult(
      suggestedMealKey: json['suggestedMealKey'] as String?,
      summary: json['summary'] as String?,
      items: itemsList,
    );
  }
}

final geminiFoodAnalyzerServiceProvider = Provider<GeminiFoodAnalyzerService>((
  ref,
) {
  return GeminiFoodAnalyzerService(ref.watch(geminiBackendProvider));
});

class GeminiFoodAnalyzerService {
  GeminiFoodAnalyzerService(this._backend);

  final GeminiBackend _backend;

  Future<GeminiFoodAnalysisResult> analyzeFoodPhoto({
    required File imageFile,
    String? userNote,
  }) async {
    final parsedMap = await _backend.analyzeFoodPhoto(
      imageBytes: await imageFile.readAsBytes(),
      mimeType: _mimeType(imageFile.path),
      userNote: userNote,
    );
    return GeminiFoodAnalysisResult.fromJson(parsedMap);
  }

  /// Reads up to [maxFoodPhotos] photos of one meal in a single request, and
  /// returns an editable draft; the AI never writes to the diary.
  ///
  /// One photo, or a backend that only reads one, takes the single-photo
  /// request, so this works against a function that predates multi-photo
  /// analysis. Check [GeminiFoodAnalysisResult.photosAnalyzed] to see how
  /// many photos were really read.
  Future<GeminiFoodAnalysisResult> analyzeFoodPhotos({
    required List<File> imageFiles,
    String? userNote,
  }) async {
    if (imageFiles.isEmpty) {
      throw ArgumentError.value(imageFiles, 'imageFiles', 'needs a photo');
    }
    final files = imageFiles.take(maxFoodPhotos).toList();
    final backend = _backend;
    if (files.length == 1 || backend is! FoodPhotosBackend) {
      return analyzeFoodPhoto(imageFile: files.first, userNote: userNote);
    }
    final parsedMap = await (backend as FoodPhotosBackend).analyzeFoodPhotos(
      photos: [
        for (final file in files)
          (bytes: await file.readAsBytes(), mimeType: _mimeType(file.path)),
      ],
      userNote: userNote,
    );
    return GeminiFoodAnalysisResult.fromJson(parsedMap);
  }

  /// Fallback for a low-confidence local label OCR result.
  ///
  /// Gemini receives the image and the OCR evidence through the server-side
  /// Edge Function, but the output is still returned as an editable draft. It
  /// never writes to the diary directly.
  Future<NutritionLabelDraft> analyzeNutritionLabel({
    required File imageFile,
    required String ocrText,
  }) async {
    final responseJson = await _backend.analyzeNutritionLabel(
      imageBytes: await imageFile.readAsBytes(),
      mimeType: _mimeType(imageFile.path),
      ocrText: ocrText,
    );
    final serving = (responseJson['servingGrams'] as num?)?.toDouble();
    final factor = serving == null || serving <= 0 ? 1 : 100 / serving;
    final micros = <String, double>{};
    final rawMicros = responseJson['microsPerServing'];
    if (rawMicros is Map) {
      for (final item in rawMicros.entries) {
        if (item.value is num) {
          micros[item.key.toString()] = (item.value as num).toDouble() * factor;
        }
      }
    }
    final confidence = ((responseJson['confidence'] as num?)?.toDouble() ?? 0.5)
        .clamp(0.0, 1.0);
    return NutritionLabelDraft(
      name: responseJson['name'] as String? ?? 'Scanned food',
      brand: responseJson['brand'] as String?,
      servingGrams: serving,
      portionAmount:
          (responseJson['portionAmount'] as num?)?.toDouble() ?? serving,
      servingUnit: responseJson['portionUnit'] as String? ?? 'g',
      kcalPer100g: NutritionLabelDraft.per100(
        (responseJson['kcalPerServing'] as num?)?.toDouble(),
        serving,
      ),
      proteinPer100g: NutritionLabelDraft.per100(
        (responseJson['proteinPerServing'] as num?)?.toDouble(),
        serving,
      ),
      carbsPer100g: NutritionLabelDraft.per100(
        (responseJson['carbsPerServing'] as num?)?.toDouble(),
        serving,
      ),
      fatPer100g: NutritionLabelDraft.per100(
        (responseJson['fatPerServing'] as num?)?.toDouble(),
        serving,
      ),
      fiberPer100g: NutritionLabelDraft.per100(
        (responseJson['fiberPerServing'] as num?)?.toDouble(),
        serving,
      ),
      sodiumMgPer100g: NutritionLabelDraft.per100(
        (responseJson['sodiumMgPerServing'] as num?)?.toDouble(),
        serving,
      ),
      microsPer100g: micros,
      confidence: confidence,
      source: LabelExtractionSource.gemini,
      evidence: jsonEncode(responseJson),
      warning: responseJson['notes'] as String?,
    );
  }

  Future<GeminiBarcodeProductResult> analyzeBarcodeProduct({
    required File imageFile,
    required String barcode,
    String? userNote,
  }) async {
    final parsedMap = await _backend.analyzeBarcodeProduct(
      imageBytes: await imageFile.readAsBytes(),
      mimeType: _mimeType(imageFile.path),
      barcode: barcode,
      userNote: userNote,
    );
    return GeminiBarcodeProductResult.fromJson(parsedMap);
  }

  Future<RamblerFoodResult> analyzeRamblerText({
    required String text,
    String? preferredMealKey,
  }) async {
    final parsedMap = await _backend.analyzeRamblerText(
      text: text,
      preferredMealKey: preferredMealKey,
    );
    return RamblerFoodResult.fromJson(parsedMap);
  }

  /// The Rambler's full request: words, up to [maxFoodPhotos] photos and the
  /// member's meals.
  Future<RamblerFoodResult> analyzeRamblerMeal({
    required String text,
    required List<File> imageFiles,
    required List<({String key, String label})> mealSlots,
    String? preferredMealKey,
  }) async {
    final backend = _backend;
    if (backend is! RamblerMealBackend) {
      if (imageFiles.isNotEmpty) {
        throw Exception('Photos are not available here. Describe the meal.');
      }
      return analyzeRamblerText(text: text, preferredMealKey: preferredMealKey);
    }
    final parsedMap = await (backend as RamblerMealBackend).analyzeRamblerMeal(
      text: text,
      preferredMealKey: preferredMealKey,
      mealSlots: mealSlots,
      photos: [
        for (final file in imageFiles.take(maxFoodPhotos))
          (bytes: await file.readAsBytes(), mimeType: _mimeType(file.path)),
      ],
    );
    return RamblerFoodResult.fromJson(parsedMap);
  }

  String _mimeType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}
