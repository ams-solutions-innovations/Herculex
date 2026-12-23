import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/decimal_input.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/fasting/presentation/fasting_food_log_dialog.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';
import 'package:herculex/features/nutrition/domain/food_photo_merge.dart';
import 'package:herculex/features/nutrition/domain/food_portion.dart';
import 'package:herculex/features/nutrition/domain/meal.dart';
import 'package:herculex/features/nutrition/presentation/widgets/food_photo_strip.dart';
import 'package:herculex/features/nutrition/presentation/widgets/gemini_photo_panels.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';

class GeminiPhotoAnalysisDialog extends ConsumerStatefulWidget {
  const GeminiPhotoAnalysisDialog({
    super.key,
    required this.imageFile,
    required this.meal,
    this.mealKey,
    required this.date,
    this.recipeId,
    this.pickPhoto,
  });

  final File imageFile;
  final Meal meal;
  final String? mealKey;
  final DateTime date;
  final int? recipeId;

  /// Asks the user for another photo of the meal. Null uses the camera or
  /// the gallery; tests pass their own.
  final Future<File?> Function(BuildContext context)? pickPhoto;

  static Future<bool?> show(
    BuildContext context, {
    required File imageFile,
    required Meal meal,
    String? mealKey,
    required DateTime date,
    int? recipeId,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GeminiPhotoAnalysisDialog(
        imageFile: imageFile,
        meal: meal,
        mealKey: mealKey,
        date: date,
        recipeId: recipeId,
      ),
    );
  }

  @override
  ConsumerState<GeminiPhotoAnalysisDialog> createState() =>
      _GeminiPhotoAnalysisDialogState();
}

class _GeminiPhotoAnalysisDialogState
    extends ConsumerState<GeminiPhotoAnalysisDialog> {
  final _noteCtrl = TextEditingController();
  final _fields = {
    for (final f in FoodField.values) f: TextEditingController(),
  };

  /// Fields the user typed in. A re-analysis never overwrites these.
  final _confirmed = <FoodField>{};
  late final List<File> _photos = [widget.imageFile];

  bool _analyzing = false;
  bool _saving = false;
  String? _error;
  GeminiFoodAnalysisResult? _result;

  /// How many photos the last request carried.
  int _photosSent = 1;

  TextEditingController _c(FoodField f) => _fields[f]!;

  @override
  void dispose() {
    _noteCtrl.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final pick = widget.pickPhoto ?? _pickFromCameraOrGallery;
    final file = await pick(context);
    if (file == null || !mounted || !canAddFoodPhoto(_photos.length)) return;
    setState(() => _photos.add(file));
  }

  Future<File?> _pickFromCameraOrGallery(BuildContext context) async {
    final notices = AppNotice.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return null;
    final picked = await pickOrExplain(
      notices,
      () => ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      ),
    );
    return picked == null ? null : File(picked.path);
  }

  Future<void> _startAnalysis() async {
    setState(() {
      _analyzing = true;
      _error = null;
    });

    try {
      final analyzer = ref.read(geminiFoodAnalyzerServiceProvider);
      final photos = List<File>.of(_photos);
      final result = await analyzer.analyzeFoodPhotos(
        imageFiles: photos,
        userNote: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      );

      if (!mounted) return;
      // Whatever the user already typed stays; the reading only fills the rest.
      final merged = mergeFoodAnalysis(
        current: {for (final e in _fields.entries) e.key: e.value.text},
        confirmed: _confirmed,
        analysis: result.toFields(),
      );
      setState(() {
        _analyzing = false;
        _result = result;
        _photosSent = photos.length;
        for (final e in merged.entries) {
          _c(e.key).text = e.value;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _saveAndLog() async {
    final name = _c(FoodField.name).text.trim();
    if (name.isEmpty) return;

    final servingGrams = parseDecimal(_c(FoodField.servingGrams).text) ?? 100;
    final portionAmount = parseDecimal(_c(FoodField.portionAmount).text) ?? 1;
    final unitText = _c(FoodField.portionUnit).text.trim();
    final portionUnit = unitText.isEmpty ? 'serving' : unitText;
    final kcalPer100g = parseDecimal(_c(FoodField.kcalPer100g).text) ?? 0;
    final proteinPer100g = parseDecimal(_c(FoodField.proteinPer100g).text) ?? 0;
    final carbsPer100g = parseDecimal(_c(FoodField.carbsPer100g).text) ?? 0;
    final fatPer100g = parseDecimal(_c(FoodField.fatPer100g).text) ?? 0;

    final proceed = await confirmEndFastOnFoodLog(context, ref);
    if (!proceed || !mounted) return;

    setState(() => _saving = true);

    try {
      final repo = ref.read(nutritionRepositoryProvider);
      final food = await repo.createCustomFood(
        name: name,
        brand: _result?.brand ?? 'Herculex AI',
        kcalPer100g: kcalPer100g,
        proteinPer100g: proteinPer100g,
        carbsPer100g: carbsPer100g,
        fatPer100g: fatPer100g,
        servingGrams: servingGrams,
        servingAmount: portionAmount,
        servingUnit: portionUnit,
        servingLabel: FoodPortion.labelFor(
          amount: portionAmount,
          unit: portionUnit,
          mass: servingGrams,
        ),
      );

      if (widget.recipeId != null) {
        await repo.addIngredient(
          recipeId: widget.recipeId!,
          foodId: food.id,
          grams: servingGrams,
        );
        ref.invalidate(recipeIngredientsProvider(widget.recipeId!));
      } else {
        await repo.logFood(
          date: widget.date,
          meal: widget.meal,
          mealKey: widget.mealKey,
          foodId: food.id,
          portionAmount: portionAmount,
          portionUnit: portionUnit,
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Error saving: $e';
      });
    }
  }

  Widget _field(
    FoodField field,
    String label, {
    String? suffix,
    bool decimal = false,
  }) => GeminiNumberField(
    controller: _c(field),
    label: label,
    suffix: suffix,
    decimal: decimal,
    onEdited: () => _confirmed.add(field),
  );

  Color _ratingColor(double rating) {
    if (rating >= 8.0) {
      return context.hxSwap(Colors.green.shade600, (hx) => hx.success);
    }
    if (rating >= 6.0) {
      return context.hxSwap(Colors.amber.shade700, (hx) => hx.warning);
    }
    return context.hxSwap(Colors.orange.shade800, (hx) => hx.macroFatText);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mediaQuery = MediaQuery.of(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, controller) => Container(
        padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.outlineVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Herculex AI Food Analysis',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.all(16),
                children: [
                  FoodPhotoStrip(
                    photos: _photos,
                    editable: !_analyzing && !_saving,
                    onAdd: _addPhoto,
                    onRemove: (i) => setState(() => _photos.removeAt(i)),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null) ...[
                    GeminiErrorPanel(error: _error!),
                    const SizedBox(height: 16),
                  ],
                  if (_result == null && !_analyzing) ...[
                    Text(
                      'Notes / Ingredients (optional)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Add a note about quantity or ingredients for more accurate analysis.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _noteCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Write a note (e.g., 150g rice, 2 eggs)',
                        filled: true,
                        fillColor: AppColors.surfaceContainer,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: _startAnalysis,
                        icon: const Icon(Icons.auto_awesome),
                        label: const Text(
                          'Analyze with Herculex AI',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ] else if (_analyzing) ...[
                    const SizedBox(height: 40),
                    Center(
                      child: Column(
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            'Herculex AI is analyzing your ${_photos.length == 1 ? 'photo' : 'photos'} and ingredients...',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Calculating nutritional values and meal score',
                            style: TextStyle(
                              color: AppColors.secondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 40),
                  ] else if (_result != null) ...[
                    GeminiRatingPanel(
                      result: _result!,
                      color: _ratingColor(_result!.rating),
                    ),
                    if (_photosSent > _result!.photosAnalyzed) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Only ${_result!.photosAnalyzed} of $_photosSent '
                        'photos could be read. The reading may be rougher '
                        'than with all of them.',
                        key: const ValueKey('food-photos-partly-read'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'Meal details',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _field(FoodField.name, 'Food name'),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _field(
                            FoodField.portionAmount,
                            'Serving quantity',
                            suffix: '×',
                            decimal: true,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _field(
                            FoodField.portionUnit,
                            'Measure (scoop, nugget…)',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _field(
                            FoodField.servingGrams,
                            'Total weight (g)',
                            suffix: 'g',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _field(
                            FoodField.kcalPer100g,
                            'Calories / 100g',
                            suffix: 'kcal',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Macronutrients (per 100g)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _field(
                            FoodField.proteinPer100g,
                            'Protein',
                            suffix: 'g',
                            decimal: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _field(
                            FoodField.carbsPer100g,
                            'Carbs',
                            suffix: 'g',
                            decimal: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _field(
                            FoodField.fatPer100g,
                            'Fat',
                            suffix: 'g',
                            decimal: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        onPressed: _saving ? null : _saveAndLog,
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _saving
                            ? const CircularProgressIndicator()
                            : Text(
                                'Add to ${widget.meal.label}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => setState(() => _result = null),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(
                          _photos.length == 1
                              ? 'Re-analyze photo'
                              : 'Re-analyze photos',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
