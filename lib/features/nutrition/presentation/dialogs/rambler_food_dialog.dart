import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/fasting/presentation/fasting_food_log_dialog.dart';
import 'package:herculex/features/nutrition/application/meal_slots_provider.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';
import 'package:herculex/features/nutrition/data/speech_to_text_service.dart';
import 'package:herculex/features/nutrition/domain/food_photo_merge.dart';
import 'package:herculex/features/nutrition/domain/food_portion.dart';
import 'package:herculex/features/nutrition/domain/meal_slots.dart';
import 'package:herculex/features/nutrition/domain/rambler_draft.dart';
import 'package:herculex/features/nutrition/presentation/widgets/food_photo_strip.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';

class RamblerFoodDialog extends ConsumerStatefulWidget {
  final DateTime date;
  final String? initialMealKey;

  /// Photos taken before opening, such as from the food search camera.
  final List<File> initialPhotos;

  const RamblerFoodDialog({
    super.key,
    required this.date,
    this.initialMealKey,
    this.initialPhotos = const [],
  });

  static Future<bool?> show(
    BuildContext context, {
    required DateTime date,
    String? initialMealKey,
    List<File> initialPhotos = const [],
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RamblerFoodDialog(
        date: date,
        initialMealKey: initialMealKey,
        initialPhotos: initialPhotos,
      ),
    );
  }

  @override
  ConsumerState<RamblerFoodDialog> createState() => _RamblerFoodDialogState();
}

class _RamblerFoodDialogState extends ConsumerState<RamblerFoodDialog>
    with SingleTickerProviderStateMixin {
  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late String _selectedMealKey;

  bool _isAnalyzing = false;
  bool _isSaving = false;
  String? _error;
  RamblerFoodResult? _result;
  List<RamblerDraft> _drafts = [];
  late final List<File> _photos = List.of(widget.initialPhotos);

  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;
  SpeechToTextService? _stt;

  @override
  void initState() {
    super.initState();
    _selectedMealKey = widget.initialMealKey ?? 'lunch';

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(
      begin: 1.0,
      end: 1.25,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    _focusNode.addListener(() {
      if (mounted) setState(() {});
    });

    // Pre-initialize STT
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _stt = ref.read(speechToTextServiceProvider);
      _stt?.initialize();
    });
  }

  @override
  void dispose() {
    final stt = _stt;
    if (stt != null && stt.isListening) {
      unawaited(stt.stopListening());
    }
    _pulseCtrl.dispose();
    _focusNode.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    final stt = ref.read(speechToTextServiceProvider);
    if (stt.isListening) {
      await stt.stopListening();
      Haptics.selection();
    } else {
      Haptics.medium();
      setState(() => _error = null);
      await stt.startListening(
        localeId: stt.selectedLocaleId,
        onResult: (recognizedText, isFinal) {
          if (!mounted) return;
          setState(() {
            _textCtrl.text = recognizedText;
            _textCtrl.selection = TextSelection.fromPosition(
              TextPosition(offset: _textCtrl.text.length),
            );
          });
        },
      );
    }
  }

  Future<void> _addPhoto() async {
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
    if (source == null) return;
    final picked = await pickOrExplain(
      notices,
      () => ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      ),
    );
    if (picked == null || !mounted || !canAddFoodPhoto(_photos.length)) return;
    setState(() => _photos.add(File(picked.path)));
  }

  Future<void> _analyzeWithGemini() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _photos.isEmpty) {
      setState(() => _error = 'Say or type what you ate, or add a photo.');
      return;
    }

    final stt = ref.read(speechToTextServiceProvider);
    if (stt.isListening) {
      await stt.stopListening();
    }

    Haptics.selection();
    setState(() {
      _isAnalyzing = true;
      _error = null;
    });

    try {
      final analyzer = ref.read(geminiFoodAnalyzerServiceProvider);
      final slots = ref.read(mealSlotsProvider);
      final result = await analyzer.analyzeRamblerMeal(
        text: text,
        imageFiles: List.of(_photos),
        preferredMealKey: _selectedMealKey,
        mealSlots: [for (final s in slots) (key: s.key, label: s.label)],
      );

      // An unknown meal from the model falls back to the one picked here.
      String mealFor(String? key) {
        for (final candidate in [key, result.suggestedMealKey]) {
          if (slots.any((s) => s.key == candidate)) return candidate!;
        }
        return _selectedMealKey;
      }

      final repo = ref.read(nutritionRepositoryProvider);
      final drafts = [
        for (final item in result.items)
          RamblerDraft(
            item,
            mealKey: mealFor(item.mealKey),
            match: await repo.matchFoodByName(item.name),
          ),
      ];

      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _result = result;
        _drafts = drafts;
      });
      Haptics.success();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
      Haptics.heavy();
    }
  }

  Future<void> _logAllItems() async {
    if (_drafts.isEmpty) return;

    final proceed = await confirmEndFastOnFoodLog(context, ref);
    if (!proceed || !mounted) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final repo = ref.read(nutritionRepositoryProvider);

      for (final draft in _drafts) {
        final item = draft.item;
        final match = draft.useMatch ? draft.match : null;
        final food =
            match ??
            await repo.findOrCreateRamblerFood(
              name: item.name,
              kcalPer100g: item.kcalPer100g,
              proteinPer100g: item.proteinPer100g,
              carbsPer100g: item.carbsPer100g,
              fatPer100g: item.fatPer100g,
              servingGrams: item.servingGrams,
              servingAmount: item.portionAmount,
              servingUnit: item.portionUnit,
              servingLabel: FoodPortion.labelFor(
                amount: item.portionAmount,
                unit: item.portionUnit,
                mass: item.servingGrams,
              ),
            );
        final (amount, unit) = draft.portion;

        await repo.logFood(
          date: widget.date,
          mealKey: draft.mealKey,
          foodId: food.id,
          portionAmount: amount,
          portionUnit: unit,
        );
      }

      Haptics.success();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _error = 'Failed to save: $e';
      });
      Haptics.heavy();
    }
  }

  void _addNewItem() {
    setState(() {
      _drafts.add(
        RamblerDraft(
          RamblerFoodItem(
            name: 'New food item',
            servingGrams: 100,
            portionAmount: 100,
            portionUnit: 'g',
            kcalPer100g: 100,
            proteinPer100g: 5,
            carbsPer100g: 10,
            fatPer100g: 2,
          ),
          mealKey: _selectedMealKey,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stt = ref.watch(speechToTextServiceProvider);
    final slots = ref.watch(mealSlotsProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollController) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(
            color: AppColors.outlineVariant.withValues(alpha: 0.2),
          ),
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

            // ── Header Bar ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.mic, color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rambler AI Food Logger',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.onSurface,
                          ),
                        ),
                        Text(
                          'Say it, type it or add a photo',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),

            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  Text(
                    _result == null ? 'Meal Slot' : 'Move all to',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildMealSlotChips(slots),
                  const SizedBox(height: 16),

                  if (_result == null) ...[
                    _buildInputSection(stt, theme),
                  ] else ...[
                    _buildResultsSection(theme),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.hxSwap(
                          Colors.red.shade900.withValues(alpha: 0.2),
                          (hx) => hx.danger.withValues(alpha: 0.10),
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: context.hxSwap(
                            Colors.red.shade700,
                            (hx) => hx.danger,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: context.hxSwap(
                              Colors.red.shade300,
                              (hx) => hx.danger,
                            ),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: context.hxSwap(
                                  Colors.red.shade200,
                                  (hx) => hx.danger,
                                ),
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  /// Before the reading, the picked meal; after it, a meal only when every
  /// food is in that one.
  bool _isChipSelected(String key) => _drafts.isEmpty
      ? _selectedMealKey == key
      : _drafts.every((d) => d.mealKey == key);

  Widget _buildMealSlotChips(List<MealSlot> slots) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final slot in slots)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(slot.label),
                selected: _isChipSelected(slot.key),
                onSelected: (selected) {
                  if (selected) {
                    Haptics.selection();
                    setState(() {
                      _selectedMealKey = slot.key;
                      for (final draft in _drafts) {
                        draft.mealKey = slot.key;
                      }
                    });
                  }
                },
                selectedColor: AppColors.primary,
                labelStyle: TextStyle(
                  color: _isChipSelected(slot.key)
                      ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
                      : AppColors.onSurface,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                backgroundColor: AppColors.surfaceContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInputSection(SpeechToTextService stt, ThemeData theme) {
    final hx = context.hx;
    final isActive = stt.isListening || _focusNode.hasFocus;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: hx.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: stt.isListening
                  ? context.hxSwap(Colors.redAccent, (hx) => hx.danger)
                  : _focusNode.hasFocus
                  ? hx.primary
                  : hx.outlineVariant.withValues(alpha: 0.5),
              width: isActive ? 1.5 : 1.0,
            ),
            boxShadow: [
              if (isActive)
                BoxShadow(
                  color:
                      (stt.isListening
                              ? context.hxSwap(
                                  Colors.redAccent,
                                  (hx) => hx.danger,
                                )
                              : hx.primary)
                          .withValues(alpha: 0.12),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _textCtrl,
                focusNode: _focusNode,
                maxLines: 4,
                minLines: 3,
                onChanged: (_) => setState(() {}),
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: hx.onSurface,
                  fontWeight: FontWeight.w400,
                ),
                cursorColor: hx.primary,
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  fillColor: Colors.transparent,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  hintText:
                      'E.g. "I had 200g chicken breast, 150g rice, and a side salad with olive oil for lunch..."',
                  hintStyle: TextStyle(
                    color: hx.secondary.withValues(alpha: 0.65),
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                  contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_textCtrl.text.isNotEmpty)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          Haptics.selection();
                          setState(() => _textCtrl.clear());
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.close_rounded,
                                size: 15,
                                color: hx.secondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Clear',
                                style: TextStyle(
                                  color: hx.secondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    if (stt.isListening)
                      ScaleTransition(
                        scale: _pulseAnim,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: context
                                .hxSwap(Colors.redAccent, (hx) => hx.danger)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: context
                                  .hxSwap(Colors.redAccent, (hx) => hx.danger)
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.fiber_manual_record,
                                color: context.hxSwap(
                                  Colors.redAccent,
                                  (hx) => hx.danger,
                                ),
                                size: 9,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Listening...',
                                style: TextStyle(
                                  color: context.hxSwap(
                                    Colors.redAccent,
                                    (hx) => hx.danger,
                                  ),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_photos.isEmpty)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isAnalyzing ? null : _addPhoto,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Add photo'),
            ),
          )
        else
          FoodPhotoStrip(
            photos: _photos,
            editable: !_isAnalyzing,
            canRemoveLast: true,
            onAdd: _addPhoto,
            onRemove: (i) => setState(() => _photos.removeAt(i)),
          ),
        const SizedBox(height: 20),
        Center(
          child: Column(
            children: [
              GestureDetector(
                onTap: _toggleListening,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: stt.isListening
                        ? context.hxSwap(Colors.redAccent, (hx) => hx.danger)
                        : hx.primary,
                    boxShadow: [
                      BoxShadow(
                        color:
                            (stt.isListening
                                    ? context.hxSwap(
                                        Colors.redAccent,
                                        (hx) => hx.danger,
                                      )
                                    : hx.primary)
                                .withValues(alpha: 0.35),
                        blurRadius: stt.isListening ? 20 : 12,
                        spreadRadius: stt.isListening ? 4 : 1,
                      ),
                    ],
                  ),
                  child: Icon(
                    stt.isListening ? Icons.stop_rounded : Icons.mic_rounded,
                    color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
                    size: 34,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                stt.isListening ? 'Tap to stop' : 'Tap to speak (Voice AI)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: stt.isListening
                      ? context.hxSwap(Colors.redAccent, (hx) => hx.danger)
                      : hx.secondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResultsSection(ThemeData theme) {
    final totalKcal = _drafts.fold<double>(0, (s, d) => s + d.kcal);
    final totalP = _drafts.fold<double>(0, (s, d) => s + d.protein);
    final totalC = _drafts.fold<double>(0, (s, d) => s + d.carbs);
    final totalF = _drafts.fold<double>(0, (s, d) => s + d.fat);
    final slots = ref.watch(mealSlotsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_result?.summary != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: AppColors.primary, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _result!.summary!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Detected foods (${_drafts.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add food'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: _addNewItem,
            ),
          ],
        ),
        const SizedBox(height: 8),

        for (final slot in slots)
          if (_drafts.any((d) => d.mealKey == slot.key)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Text(
                slot.label,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ),
            for (final draft in _drafts)
              if (draft.mealKey == slot.key)
                _buildItemCard(draft, slots, theme),
          ],

        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainer,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${totalKcal.round()} kcal',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: context.hxInk(AppColors.macroKcal),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _MacroTotalColumn(
                    label: 'Protein',
                    value: '${totalP.toStringAsFixed(1)}g',
                    color: AppColors.macroProtein,
                  ),
                  _MacroTotalColumn(
                    label: 'Carbs',
                    value: '${totalC.toStringAsFixed(1)}g',
                    color: AppColors.macroCarbs,
                  ),
                  _MacroTotalColumn(
                    label: 'Fat',
                    value: '${totalF.toStringAsFixed(1)}g',
                    color: AppColors.macroFat,
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),
        Center(
          child: TextButton.icon(
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Re-enter / Edit text'),
            onPressed: () {
              setState(() {
                _result = null;
                _drafts = [];
                _error = null;
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildItemCard(
    RamblerDraft draft,
    List<MealSlot> slots,
    ThemeData theme,
  ) {
    final item = draft.item;
    final match = draft.match;
    return Container(
      // Follows the food when it moves to another meal.
      key: ObjectKey(draft),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: ValueKey(draft.useMatch),
                  initialValue: draft.useMatch ? match!.name : item.name,
                  readOnly: draft.useMatch,
                  onChanged: (val) => item.name = val,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: false,
                    fillColor: Colors.transparent,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Move to another meal',
                icon: const Icon(Icons.swap_vert, size: 18),
                onSelected: (key) {
                  Haptics.selection();
                  setState(() => draft.mealKey = key);
                },
                itemBuilder: (_) => [
                  for (final slot in slots)
                    PopupMenuItem(value: slot.key, child: Text(slot.label)),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 18),
                color: context.hxSwap(Colors.red.shade300, (hx) => hx.danger),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  Haptics.selection();
                  setState(() => _drafts.remove(draft));
                },
              ),
            ],
          ),
          if (match != null)
            InkWell(
              onTap: () {
                Haptics.selection();
                setState(() => draft.useMatch = !draft.useMatch);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  draft.useMatch
                      ? 'From your database · use the estimate instead'
                      : 'Estimate · use "${match.name}" from your database',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),

          Row(
            children: [
              Text(
                'Amount:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(width: 8),
              _GramAdjustButton(
                icon: Icons.remove,
                onTap: () {
                  Haptics.selection();
                  setState(() => item.stepPortion(-1));
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  draft.portionText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
              _GramAdjustButton(
                icon: Icons.add,
                onTap: () {
                  Haptics.selection();
                  setState(() => item.stepPortion(1));
                },
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Wraps on a narrow phone with large numbers.
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.macroKcal.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${draft.kcal.round()} kcal',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: context.hxInk(AppColors.macroKcal, tint: 0.15),
                  ),
                ),
              ),
              _MacroPill(
                'P',
                '${draft.protein.toStringAsFixed(1)}g',
                AppColors.macroProtein,
              ),
              _MacroPill(
                'C',
                '${draft.carbs.toStringAsFixed(1)}g',
                AppColors.macroCarbs,
              ),
              _MacroPill(
                'F',
                '${draft.fat.toStringAsFixed(1)}g',
                AppColors.macroFat,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: _result == null
              ? FilledButton.icon(
                  icon: _isAnalyzing
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: context.hxSwap(
                              Colors.white,
                              (hx) => hx.onPrimary,
                            ),
                          ),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    _isAnalyzing
                        ? 'Analyzing with Herculex AI...'
                        : 'Analyze with Herculex AI',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  onPressed: _isAnalyzing ? null : _analyzeWithGemini,
                )
              : FilledButton.icon(
                  icon: _isSaving
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: context.hxSwap(
                              Colors.white,
                              (hx) => hx.onPrimary,
                            ),
                          ),
                        )
                      : const Icon(Icons.check),
                  label: Text(
                    _isSaving
                        ? 'Saving to diary...'
                        : 'Log to diary (${_drafts.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: context.hxSwap(
                      Colors.green.shade600,
                      (hx) => hx.success,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  onPressed: _isSaving || _drafts.isEmpty ? null : _logAllItems,
                ),
        ),
      ),
    );
  }
}

class _GramAdjustButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _GramAdjustButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 16, color: AppColors.onSurface),
      ),
    );
  }
}

class _MacroPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MacroPill(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: context.hxInk(color, tint: 0.12),
        ),
      ),
    );
  }
}

class _MacroTotalColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MacroTotalColumn({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: context.hxInk(color),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 11, color: AppColors.secondary)),
      ],
    );
  }
}
