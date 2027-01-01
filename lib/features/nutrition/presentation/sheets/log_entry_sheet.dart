import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/notifications/in_app_notification_controller.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/core/utils/decimal_input.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_picker.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/fasting/presentation/fasting_food_log_dialog.dart';
import 'package:herculex/features/nutrition/application/meal_slots_provider.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/food_insights.dart';
import 'package:herculex/features/nutrition/domain/food_portion.dart';
import 'package:herculex/features/nutrition/domain/meal_slots.dart';
import 'package:herculex/features/nutrition/domain/meal_time.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/rambler_recipe_dialog.dart';
import 'package:herculex/features/nutrition/presentation/sheets/custom_food_form_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/eaten_at_picker_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/serving_size_picker_sheet.dart';
import 'package:herculex/features/nutrition/presentation/views/recipe_builder_view.dart';
import 'package:intl/intl.dart';

/// Final step before logging/editing: choose grams (food) or servings (recipe), pick meal, or delete.
class LogEntrySheet extends ConsumerStatefulWidget {
  final FoodEntryData? existingEntry;
  final FoodData? food;
  final RecipeData? recipe;
  final DateTime date;
  final String initialMealKey;
  final bool isIngredient;
  final double? initialGrams;
  final RecipeIngredientData? existingIngredient;
  final int? recipeId;
  final VoidCallback? onIngredientDelete;

  /// Open the amount keypad straight away, for the food list's plus button.
  final bool askAmount;

  /// The bar that holds the save button at the bottom of the screen.
  static const Key actionBarKey = ValueKey('log_entry_action_bar');

  const LogEntrySheet._({
    this.existingEntry,
    this.food,
    this.recipe,
    required this.date,
    required this.initialMealKey,
    this.isIngredient = false,
    this.initialGrams,
    this.existingIngredient,
    this.recipeId,
    this.onIngredientDelete,
    this.askAmount = false,
  });

  static Future<bool?> forFood(
    BuildContext context, {
    required FoodData food,
    required DateTime date,
    required String initialMealKey,
    bool askAmount = false,
  }) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LogEntrySheet._(
          food: food,
          date: date,
          initialMealKey: initialMealKey,
          askAmount: askAmount,
        ),
      ),
    );
  }

  static Future<bool?> forRecipe(
    BuildContext context, {
    required RecipeData recipe,
    required DateTime date,
    required String initialMealKey,
    bool askAmount = false,
  }) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LogEntrySheet._(
          recipe: recipe,
          date: date,
          initialMealKey: initialMealKey,
          askAmount: askAmount,
        ),
      ),
    );
  }

  static Future<bool?> forEntry(
    BuildContext context, {
    required FoodEntryData entry,
    FoodData? food,
    RecipeData? recipe,
    required DateTime date,
  }) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LogEntrySheet._(
          existingEntry: entry,
          food: food,
          recipe: recipe,
          date: date,
          initialMealKey: entry.meal,
        ),
      ),
    );
  }

  static Future<double?> forIngredient(
    BuildContext context, {
    required FoodData food,
    double? initialGrams,
    RecipeIngredientData? existingIngredient,
    int? recipeId,
    VoidCallback? onIngredientDelete,
    bool askAmount = false,
  }) {
    return Navigator.of(context).push<double>(
      MaterialPageRoute(
        builder: (_) => LogEntrySheet._(
          food: food,
          date: DateTime.now(),
          initialMealKey: '',
          isIngredient: true,
          initialGrams: initialGrams ?? existingIngredient?.grams,
          existingIngredient: existingIngredient,
          recipeId: recipeId,
          onIngredientDelete: onIngredientDelete,
          askAmount: askAmount,
        ),
      ),
    );
  }

  @override
  ConsumerState<LogEntrySheet> createState() => _LogEntrySheetState();
}

// ─── Units supported for food logging ───────────────────────────────────────
const Map<String, double> _kUnitToGrams = {
  'g': 1.0,
  'ml': 1.0,
  'oz': 28.3495,
  'tsp': 4.92892,
  'tbsp': 14.7868,
  'cup': 236.588,
};

class _LogEntrySheetState extends ConsumerState<LogEntrySheet> {
  late FoodData? _food = widget.food;
  late RecipeData? _recipe = widget.recipe;
  int _recipeRevision = 0;
  late String _mealKey = widget.initialMealKey;
  late final TextEditingController _quantity;
  late String _selectedUnit;

  /// How many of [_quantity] portions were eaten.
  double _servings = 1;

  /// When it was eaten, if the user said (null = not set).
  DateTime? _eatenAt;

  /// Extra days this entry should also be copied to ("Add to multiple days").
  final Set<DateTime> _extraDays = {};

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final entry = widget.existingEntry;
    if (_food == null && entry?.foodId != null) {
      Future.microtask(() async {
        final loaded = await ref
            .read(nutritionRepositoryProvider)
            .foodById(entry!.foodId!);
        if (mounted && loaded != null) {
          setState(() => _food = loaded);
        }
      });
    } else if (_recipe == null && entry?.recipeId != null) {
      Future.microtask(() async {
        final loaded = await ref
            .read(nutritionRepositoryProvider)
            .recipeById(entry!.recipeId!);
        if (mounted && loaded != null) {
          setState(() => _recipe = loaded);
        }
      });
    }
    if (widget.isIngredient) {
      final grams =
          widget.existingIngredient?.grams ??
          widget.initialGrams ??
          (_food == null ? 100 : FoodPortion.defaultAmount(_food!));
      _quantity = TextEditingController(
        text: grams % 1 == 0
            ? grams.toStringAsFixed(0)
            : grams.toStringAsFixed(1),
      );
      _selectedUnit = _defaultUnit;
    } else if (entry != null) {
      final amount =
          entry.portionAmount ?? entry.gramsOverride ?? entry.servings;
      // Keep historical entries editable as they were logged. Old data may
      // use a unit that newer serving rules no longer offer by default.
      _selectedUnit =
          entry.portionUnit ??
          (entry.gramsOverride != null ? 'g' : _defaultUnit);
      _quantity = TextEditingController(
        text: _selectedUnit == FoodPortion.quantityUnit
            ? FoodPortion.formatQuantity(amount)
            : _fmtAmount(amount),
      );
      _eatenAt = entry.eatenAt;
    } else {
      final food = _food;
      final amount = food == null
          ? 1.0
          : FoodPortion.isBeverage(food)
          ? FoodPortion.servingVolume(food) ?? 100.0
          : FoodPortion.defaultAmount(food);
      _quantity = TextEditingController(text: amount.toStringAsFixed(0));
      _selectedUnit = _defaultUnit;
    }
    if (widget.askAmount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final food = _food;
        _showServingSizePicker(
          context,
          food != null,
          food == null ? const ['servings'] : FoodPortion.availableUnits(food),
          keypad: true,
        );
      });
    }
  }

  /// Portion size × servings, in the selected unit.
  double get _totalAmount {
    final portion =
        double.tryParse(_quantity.text.trim().replaceAll(',', '.')) ?? 0;
    return portion * _servings;
  }

  /// Keeps the measure saved on the food (e.g. scoop/nugget) instead of
  /// guessing grams from the nutrition reference basis.
  String get _defaultUnit {
    if (_recipe != null || widget.existingEntry?.recipeId != null) {
      return 'servings';
    }
    final food = _food;
    if (food == null) return 'g';
    if (FoodPortion.isBeverage(food)) return 'ml';
    return FoodPortion.defaultUnit(food);
  }

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _editOriginalFood({bool autoStartAiScan = false}) async {
    var targetFood = _food;
    if (targetFood == null && widget.existingEntry?.foodId != null) {
      targetFood = await ref
          .read(nutritionRepositoryProvider)
          .foodById(widget.existingEntry!.foodId!);
    }
    if (targetFood == null || !mounted) return;
    final updated = await CustomFoodFormSheet.show(
      context,
      existingFood: targetFood,
      autoStartAiScan: autoStartAiScan,
    );
    if (updated == null || !mounted) return;
    if (widget.existingEntry != null) {
      await ref
          .read(nutritionRepositoryProvider)
          .refreshEntrySnapshotFromFood(widget.existingEntry!.id, updated);
    }
    ref.invalidate(foodByIdProvider(updated.id));
    ref.invalidate(foodSearchProvider);
    ref.invalidate(customFoodsProvider);
    ref.invalidate(recentFoodsProvider);
    ref.invalidate(entriesForDateProvider(widget.date));
    ref.invalidate(dailyTotalsProvider(widget.date));
    setState(() {
      _food = updated;
    });
    if (mounted) {
      AppNotice.show(
        context,
        'Original food "${updated.name}" updated',
        kind: AppNoticeKind.success,
      );
    }
  }

  Future<RecipeData?> _loadTargetRecipe() async {
    var targetRecipe = _recipe;
    if (targetRecipe == null && widget.existingEntry?.recipeId != null) {
      targetRecipe = await ref
          .read(nutritionRepositoryProvider)
          .recipeById(widget.existingEntry!.recipeId!);
    }
    return targetRecipe;
  }

  Future<void> _reloadRecipeAfterEdit(
    int recipeId, {
    required bool refreshSnapshot,
    String? notice,
  }) async {
    final repo = ref.read(nutritionRepositoryProvider);
    final updated = await repo.recipeById(recipeId);
    if (refreshSnapshot && widget.existingEntry != null && updated != null) {
      await repo.refreshEntrySnapshotFromRecipe(
        widget.existingEntry!.id,
        updated.id,
      );
    }
    ref.invalidate(recipeByIdProvider(recipeId));
    ref.invalidate(recipesProvider);
    ref.invalidate(recipeIngredientsProvider(recipeId));
    ref.invalidate(entriesForDateProvider(widget.date));
    ref.invalidate(dailyTotalsProvider(widget.date));
    if (!mounted) return;
    setState(() {
      if (updated != null) {
        _recipe = updated;
      }
      _recipeRevision++;
    });
    if (notice != null) {
      AppNotice.show(context, notice, kind: AppNoticeKind.success);
    }
  }

  Future<void> _editRecipe() async {
    final targetRecipe = await _loadTargetRecipe();
    if (targetRecipe == null || !mounted) return;
    final saved = await Navigator.of(context).push<RecipeData>(
      MaterialPageRoute(
        builder: (_) => RecipeBuilderView(existingRecipe: targetRecipe),
      ),
    );
    if (!mounted) return;
    await _reloadRecipeAfterEdit(
      targetRecipe.id,
      refreshSnapshot: saved != null,
      notice: saved != null ? 'Recipe "${saved.name}" updated' : null,
    );
  }

  Future<void> _editRecipeWithRambler() async {
    final targetRecipe = await _loadTargetRecipe();
    if (targetRecipe == null || !mounted) return;
    final result = await RamblerRecipeDialog.show(
      context,
      existingRecipeId: targetRecipe.id,
      initialRecipeName: targetRecipe.name,
      initialServings: targetRecipe.servings,
      initialNotes: targetRecipe.notes,
    );
    if (result == null || !mounted) return;
    await _reloadRecipeAfterEdit(
      targetRecipe.id,
      refreshSnapshot: true,
      notice: 'Recipe "${result.recipeName}" updated',
    );
  }

  Future<void> _deleteRecipe() async {
    final targetRecipe = await _loadTargetRecipe();
    if (targetRecipe == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete "${targetRecipe.name}"?'),
        content: const Text(
          'This hides it from your recipe list. Any logged history keeps its recorded nutrition and stays unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: context.hxSwap(
                Colors.red.shade700,
                (hx) => hx.danger,
              ),
              shape: const StadiumBorder(),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    Haptics.heavy();
    setState(() => _saving = true);
    await ref.read(nutritionRepositoryProvider).deleteRecipe(targetRecipe.id);
    ref.invalidate(recipesProvider);
    ref.invalidate(recipeByIdProvider(targetRecipe.id));
    if (!mounted) return;
    AppNotice.show(context, 'Deleted ${targetRecipe.name}');
    if (widget.existingEntry != null) {
      final refreshed = await ref
          .read(nutritionRepositoryProvider)
          .recipeById(targetRecipe.id);
      if (!mounted) return;
      setState(() {
        _recipe = refreshed;
        _saving = false;
      });
    } else {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _save() async {
    final textVal = _quantity.text.trim().replaceAll(',', '.');
    final parsed = parseDecimal(textVal);
    if (parsed == null || parsed <= 0) {
      AppNotice.show(
        context,
        'Please enter a valid amount',
        kind: AppNoticeKind.info,
      );
      return;
    }

    final total = parsed * _servings;
    if (!widget.isIngredient && widget.existingEntry == null) {
      final proceed = await confirmEndFastOnFoodLog(context, ref);
      if (!proceed || !mounted) return;
    }

    Haptics.success();
    setState(() => _saving = true);
    final repo = ref.read(nutritionRepositoryProvider);

    if (widget.isIngredient) {
      final grams = _food == null
          ? total * (_kUnitToGrams[_selectedUnit] ?? 1.0)
          : FoodPortion.massForAmount(_food!, total, _selectedUnit);
      if (grams == null) {
        AppNotice.show(
          context,
          'This serving has no verified weight. Use grams.',
          kind: AppNoticeKind.info,
        );
        setState(() => _saving = false);
        return;
      }
      if (widget.existingIngredient != null) {
        await repo.updateIngredient(
          id: widget.existingIngredient!.id,
          grams: grams,
        );
      } else if (widget.recipeId != null && _food != null) {
        await repo.addIngredient(
          recipeId: widget.recipeId!,
          foodId: _food!.id,
          grams: grams,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(grams);
      return;
    }

    final isFood =
        _food != null ||
        (widget.existingEntry != null && widget.existingEntry!.foodId != null);

    // Preserve named portions such as scoops and nuggets. The repository can
    // calculate them from their saved serving mass; storing a fake gram value
    // here would erase the measure selected by the user.
    final grams = isFood && _selectedUnit == 'g' ? total : null;

    if (widget.existingEntry != null) {
      final unit = isFood ? _selectedUnit : 'servings';
      await repo.updateEntry(
        id: widget.existingEntry!.id,
        mealKey: _mealKey,
        servings: isFood ? 1 : total,
        gramsOverride: grams ?? (unit == 'g' ? total : null),
        portionAmount: total,
        portionUnit: unit,
        eatenAt: _eatenAt,
        clearEatenAt: _eatenAt == null,
      );
    } else {
      for (final date in {widget.date, ..._extraDays}) {
        if (_food != null) {
          await repo.logFood(
            date: date,
            mealKey: _mealKey,
            foodId: _food!.id,
            grams: grams ?? (_selectedUnit == 'g' ? total : null),
            portionAmount: total,
            portionUnit: _selectedUnit,
            eatenAt: _eatenAtOn(date),
          );
        } else if (_recipe != null) {
          await repo.logRecipe(
            date: date,
            mealKey: _mealKey,
            recipeId: _recipe!.id,
            servings: total,
            eatenAt: _eatenAtOn(date),
          );
        }
      }
    }
    try {
      final currentTotals = await ref.read(
        dailyTotalsProvider(widget.date).future,
      );
      final targets = await ref.read(
        effectiveTargetsProvider(widget.date).future,
      );
      if (targets != null &&
          currentTotals.proteinG >= targets.proteinG &&
          targets.proteinG > 0) {
        ref
            .read(inAppNotificationControllerProvider.notifier)
            .show(
              InAppNotificationItem.proteinGoal(
                currentGrams: currentTotals.proteinG,
                targetGrams: targets.proteinG.toDouble(),
              ),
            );
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  String _eatenAtLabel(BuildContext context) {
    final eaten = _eatenAt;
    if (eaten == null) return 'Not set';
    final day = eaten.dateOnly;
    final note = day.isAfter(widget.date.dateOnly)
        ? ' (after midnight)'
        : day.isBefore(widget.date.dateOnly)
        ? ' (day before)'
        : '';
    return '${formatClockTime(context, eaten)}$note';
  }

  Future<void> _pickEatenAt() async {
    final choice = await EatenAtPickerSheet.show(
      context,
      diaryDate: widget.date,
      now: ref.read(clockProvider).now(),
      current: _eatenAt,
    );
    if (choice != null && mounted) setState(() => _eatenAt = choice.eatenAt);
  }

  /// The eating time for the copy on [date]: as picked on this sheet's own
  /// day, the same wall-clock time on the others.
  DateTime? _eatenAtOn(DateTime date) {
    final eaten = _eatenAt;
    if (eaten == null || date.dateOnly == widget.date.dateOnly) return eaten;
    return eatenAtFor(
      diaryDate: date,
      hour: eaten.hour,
      minute: eaten.minute,
      now: ref.read(clockProvider).now(),
    );
  }

  Future<void> _delete() async {
    if (widget.isIngredient) {
      if (widget.existingIngredient == null) return;
      Haptics.heavy();
      setState(() => _saving = true);
      final repo = ref.read(nutritionRepositoryProvider);
      await repo.removeIngredient(widget.existingIngredient!.id);
      widget.onIngredientDelete?.call();
      if (!mounted) return;
      Navigator.of(context).pop(null);
      return;
    }
    if (widget.existingEntry == null) return;
    Haptics.heavy();
    setState(() => _saving = true);
    final repo = ref.read(nutritionRepositoryProvider);
    await repo.deleteEntry(widget.existingEntry!.id);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _showMealPicker(
    BuildContext context,
    List<MealSlot> mealSlots,
  ) async {
    Haptics.selection();
    final picked = await showHxPicker<String>(
      context,
      title: 'Select meal',
      selected: _mealKey,
      options: [
        for (final m in mealSlots)
          HxPickerOption(value: m.key, label: m.label, icon: m.icon),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() => _mealKey = picked);
  }

  void _showServingsPicker(BuildContext context) {
    Haptics.selection();
    final ctrl = TextEditingController(text: _fmtAmount(_servings));
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Number of Servings',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filledTonal(
                        icon: const Icon(Icons.remove),
                        onPressed: _servings <= 0.5
                            ? null
                            : () {
                                Haptics.selection();
                                setState(
                                  () => _servings = (_servings - 0.5).clamp(
                                    0.5,
                                    999.0,
                                  ),
                                );
                                ctrl.text = _fmtAmount(_servings);
                                setModalState(() {});
                              },
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 100,
                        child: TextField(
                          controller: ctrl,
                          autofocus: true,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: const [DecimalInputFormatter()],
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: AppColors.surfaceVariant,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: AppColors.outlineVariant,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: AppColors.outlineVariant,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: AppColors.primary,
                                width: 1.5,
                              ),
                            ),
                          ),
                          onChanged: (val) {
                            final parsed = parseDecimal(val.trim());
                            if (parsed != null && parsed > 0) {
                              setState(() => _servings = parsed);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      IconButton.filledTonal(
                        icon: const Icon(Icons.add),
                        onPressed: () {
                          Haptics.selection();
                          setState(() => _servings = _servings + 0.5);
                          ctrl.text = _fmtAmount(_servings);
                          setModalState(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: context.hxSwap(
                          Colors.white,
                          (hx) => hx.onPrimary,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showServingSizePicker(
    BuildContext context,
    bool isFood,
    List<String> availableUnits, {
    bool keypad = false,
  }) async {
    Haptics.selection();
    final foodTitle =
        _food?.name ?? _recipe?.name ?? widget.existingEntry?.snapshotName;
    await ServingSizePickerSheet.show(
      context,
      quantityController: _quantity,
      isFood: isFood,
      selectedUnit: _selectedUnit,
      availableUnits: availableUnits,
      foodTitle: foodTitle,
      quantityVolumeMl: _food == null
          ? null
          : FoodPortion.servingVolume(_food!),
      initialKeypadMode: keypad,
      onUnitSelected: (u) {
        _switchFoodUnit(u);
      },
      onChanged: (val) {
        if (mounted) setState(() {});
      },
    );
    if (mounted) {
      setState(() {});
    }
  }

  void _switchFoodUnit(String nextUnit) {
    final food = _food;
    if (food == null || nextUnit == _selectedUnit) {
      setState(() => _selectedUnit = nextUnit);
      return;
    }
    final currentAmount = double.tryParse(
      _quantity.text.trim().replaceAll(',', '.'),
    );
    final mass = currentAmount == null
        ? null
        : FoodPortion.massForAmount(food, currentAmount, _selectedUnit);
    final massPerUnit = FoodPortion.massForAmount(food, 1, nextUnit);
    setState(() {
      _selectedUnit = nextUnit;
      if (mass == null || massPerUnit == null) return;
      final amount = mass / massPerUnit;
      _quantity.text = nextUnit == FoodPortion.quantityUnit
          ? FoodPortion.formatQuantity(amount)
          : _fmtAmount(amount);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mealSlots = ref.watch(mealSlotsProvider);
    final isFood =
        _food != null ||
        (widget.existingEntry != null && widget.existingEntry!.foodId != null);
    final isRecipe =
        !isFood &&
        (_recipe != null ||
            (widget.existingEntry != null &&
                widget.existingEntry!.recipeId != null));
    final canEditRecipe =
        isRecipe && _recipe != null && _recipe!.deletedAt == null;
    final isEditing = widget.isIngredient
        ? (widget.existingIngredient != null)
        : (widget.existingEntry != null);

    final String pageTitle;
    if (widget.isIngredient) {
      pageTitle = isEditing ? 'Edit Ingredient' : 'Add Ingredient';
    } else if (isEditing) {
      pageTitle = 'Edit Food';
    } else if (_recipe != null) {
      pageTitle = 'Log Recipe';
    } else {
      pageTitle = 'Add Food';
    }

    final title = _food?.name ?? _recipe?.name ?? 'Logged Item';
    final subtitle = isFood
        ? (_food != null
              ? '${FoodPortion.label(_food!)} · ${(_food!.kcalPer100g * FoodPortion.nutritionFactor(_food!, FoodPortion.defaultAmount(_food!), FoodPortion.defaultUnit(_food!))).toStringAsFixed(0)} kcal'
              : 'Food item entry')
        : (_recipe != null
              ? '${_recipe!.servings} servings per recipe'
              : 'Recipe entry');
    final baseAvailableUnits = _food == null
        ? const ['servings']
        : FoodPortion.availableUnits(_food!);
    final availableUnits = baseAvailableUnits.contains(_selectedUnit)
        ? baseAvailableUnits
        : [_selectedUnit, ...baseAvailableUnits];

    final currentMealLabel = mealSlots
        .firstWhere(
          (m) => m.key == _mealKey,
          orElse: () => MealSlot(key: _mealKey, label: _mealKey),
        )
        .label;

    final food = _food;
    final insights = food == null
        ? const <FoodInsight>[]
        : FoodInsights.forPer100g(
            kcal: food.kcalPer100g,
            proteinG: food.proteinPer100g,
            carbsG: food.carbsPer100g,
            fatG: food.fatPer100g,
            fiberG: food.fiberPer100g,
            sodiumMg: food.sodiumMgPer100g,
          );

    final String buttonText;
    if (_saving) {
      buttonText = 'Saving…';
    } else if (widget.isIngredient) {
      buttonText = isEditing ? 'Update Ingredient' : 'Add to Recipe';
    } else if (isEditing) {
      buttonText = 'Update Entry';
    } else if (_extraDays.isNotEmpty) {
      buttonText = 'Log to ${_extraDays.length + 1} Days';
    } else {
      buttonText = 'Log Food';
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Back',
        ),
        title: Text(
          pageTitle,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        actions: [
          PopupMenuButton<_LogEntryAction>(
            tooltip: 'More options',
            onSelected: (action) {
              switch (action) {
                case _LogEntryAction.changeMeasure:
                  _showServingSizePicker(context, isFood, availableUnits);
                case _LogEntryAction.editOriginalFood:
                  _editOriginalFood();
                case _LogEntryAction.scanNutritionAi:
                  _editOriginalFood(autoStartAiScan: true);
                case _LogEntryAction.editRecipe:
                  _editRecipe();
                case _LogEntryAction.addRecipeIngredientsAi:
                  _editRecipeWithRambler();
                case _LogEntryAction.deleteRecipe:
                  _deleteRecipe();
                case _LogEntryAction.delete:
                  _delete();
              }
            },
            itemBuilder: (_) => [
              if (isFood) ...[
                const PopupMenuItem(
                  value: _LogEntryAction.changeMeasure,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(Icons.straighten_outlined, size: 20),
                    title: Text('Change measure'),
                  ),
                ),
                const PopupMenuItem(
                  value: _LogEntryAction.editOriginalFood,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(Icons.edit_outlined, size: 20),
                    title: Text('Edit original food'),
                  ),
                ),
                const PopupMenuItem(
                  value: _LogEntryAction.scanNutritionAi,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(Icons.document_scanner_outlined, size: 20),
                    title: Text('Scan nutrition values (AI)'),
                  ),
                ),
              ],
              if (canEditRecipe) ...[
                const PopupMenuItem(
                  value: _LogEntryAction.changeMeasure,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(Icons.straighten_outlined, size: 20),
                    title: Text('Edit servings'),
                  ),
                ),
                const PopupMenuItem(
                  value: _LogEntryAction.editRecipe,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(Icons.edit_outlined, size: 20),
                    title: Text('Edit recipe'),
                  ),
                ),
                const PopupMenuItem(
                  value: _LogEntryAction.addRecipeIngredientsAi,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(Icons.mic_rounded, size: 20),
                    title: Text('Add ingredients (AI)'),
                  ),
                ),
                PopupMenuItem(
                  value: _LogEntryAction.deleteRecipe,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: context.hxSwap(
                        Colors.redAccent,
                        (hx) => hx.danger,
                      ),
                    ),
                    title: Text(
                      'Delete recipe',
                      style: TextStyle(
                        color: context.hxSwap(
                          Colors.redAccent,
                          (hx) => hx.danger,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (isEditing)
                PopupMenuItem(
                  value: _LogEntryAction.delete,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: context.hxSwap(
                        Colors.redAccent,
                        (hx) => hx.danger,
                      ),
                    ),
                    title: Text(
                      widget.isIngredient ? 'Remove from recipe' : 'Delete log',
                      style: TextStyle(
                        color: context.hxSwap(
                          Colors.redAccent,
                          (hx) => hx.danger,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: Material(
        key: LogEntrySheet.actionBarKey,
        color: context.hx.surfaceContainer,
        shape: Border(
          top: BorderSide(
            color: context.hx.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: PremiumButton(
              text: buttonText,
              onTap: _saving ? () {} : _save,
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          // ── Food Title & Subtitle ─────────────────────────────────────────
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),

          // ── Composition Badges ────────────────────────────────────────────
          if (insights.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final i in insights) _InsightBadge(insight: i)],
            ),
          ],
          const SizedBox(height: 14),

          // ── Grouped Settings Card (Meal, Servings, Serving Size, Time) ────
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              children: [
                if (!widget.isIngredient)
                  _SettingsRow(
                    label: 'Meal',
                    value: currentMealLabel,
                    onTap: () => _showMealPicker(context, mealSlots),
                  ),
                _SettingsRow(
                  label: 'Number of Servings',
                  value: _fmtAmount(_servings),
                  onTap: () => _showServingsPicker(context),
                ),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _quantity,
                  builder: (context, val, child) {
                    return _SettingsRow(
                      label: 'Serving Size',
                      value:
                          '${val.text.isEmpty ? '0' : val.text} ${isFood ? _selectedUnit : 'servings'}',
                      showDivider: !widget.isIngredient,
                      onTap: () => _showServingSizePicker(
                        context,
                        isFood,
                        availableUnits,
                      ),
                    );
                  },
                ),
                if (!widget.isIngredient)
                  _SettingsRow(
                    label: 'Eaten at',
                    value: _eatenAtLabel(context),
                    showDivider: false,
                    onTap: _pickEatenAt,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── Add to Multiple Days ───────────────────────────────────────────
          if (!widget.isIngredient && !isEditing) ...[
            _MultiDayPicker(
              baseDate: widget.date,
              selected: _extraDays,
              onToggle: (day) {
                Haptics.selection();
                setState(() {
                  if (!_extraDays.remove(day)) _extraDays.add(day);
                });
              },
            ),
            const SizedBox(height: 14),
          ],

          // ── Nutrition Breakdown & Goals Preview ────────────────────────────
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _quantity,
            builder: (context, _, _) {
              return _NutritionPreview(
                food: _food,
                recipe: _recipe,
                recipeRevision: _recipeRevision,
                amount: _totalAmount,
                unit: isFood ? _selectedUnit : 'servings',
                date: widget.date,
              );
            },
          ),
          if (_food != null && !widget.isIngredient) ...[
            const SizedBox(height: 12),
            _FrequentlyPairedFoods(
              food: _food!,
              date: widget.date,
              mealKey: _mealKey,
            ),
          ],
        ],
      ),
    );
  }
}

enum _LogEntryAction {
  changeMeasure,
  editOriginalFood,
  scanNutritionAi,
  editRecipe,
  addRecipeIngredientsAi,
  deleteRecipe,
  delete,
}

class _FrequentlyPairedFoods extends ConsumerWidget {
  const _FrequentlyPairedFoods({
    required this.food,
    required this.date,
    required this.mealKey,
  });

  final FoodData food;
  final DateTime date;
  final String mealKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pairedFoods = ref.watch(
      frequentlyPairedFoodsProvider(
        FoodPairingParams(foodId: food.id, mealKey: mealKey),
      ),
    );
    return pairedFoods.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (foods) {
        if (foods.isEmpty) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Usually added with ${food.name}',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final paired in foods)
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 16),
                      label: Text(paired.name),
                      onPressed: () => LogEntrySheet.forFood(
                        context,
                        food: paired,
                        date: date,
                        initialMealKey: mealKey,
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

String _fmtAmount(double v) =>
    v.truncateToDouble() == v ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

// ─── Settings Row ───────────────────────────────────────────────────────────
class _SettingsRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool showDivider;

  const _SettingsRow({
    required this.label,
    required this.value,
    required this.onTap,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: AppColors.primary.withValues(alpha: 0.7),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 1,
            indent: 16,
            endIndent: 16,
            color: AppColors.outlineVariant.withValues(alpha: 0.3),
          ),
      ],
    );
  }
}

// ─── Composition badge ───────────────────────────────────────────────────────
class _InsightBadge extends StatelessWidget {
  final FoodInsight insight;
  const _InsightBadge({required this.insight});

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (insight.tone) {
      InsightTone.positive => (
        context.hxSwap(const Color(0xFF30D158), (hx) => hx.success),
        Icons.check_circle,
      ),
      InsightTone.caution => (
        context.hxSwap(Colors.orangeAccent, (hx) => hx.warning),
        Icons.info_outline,
      ),
      InsightTone.neutral => (AppColors.secondary, Icons.circle_outlined),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: context.hxInk(color, tint: 0.14)),
          const SizedBox(width: 5),
          Text(
            insight.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: context.hxInk(color, tint: 0.14),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Add to Multiple Days Picker ─────────────────────────────────────────────
class _MultiDayPicker extends StatelessWidget {
  final DateTime baseDate;
  final Set<DateTime> selected;
  final ValueChanged<DateTime> onToggle;

  const _MultiDayPicker({
    required this.baseDate,
    required this.selected,
    required this.onToggle,
  });

  List<DateTime> get _candidates {
    final cleanBase = DateUtils.dateOnly(baseDate);
    final weekday = cleanBase.weekday;
    final DateTime startMonday;
    if (weekday >= 5) {
      startMonday = DateUtils.addDaysToDate(cleanBase, 8 - weekday);
    } else {
      startMonday = DateUtils.addDaysToDate(cleanBase, -(weekday - 1));
    }
    return [
      for (var i = 0; i < 7; i++) DateUtils.addDaysToDate(startMonday, i),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cleanBase = DateUtils.dateOnly(baseDate);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Add to Multiple Days',
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.secondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final day in _candidates) ...[
              _buildDayChip(
                context,
                day,
                isBase: DateUtils.isSameDay(day, cleanBase),
                isSelected: selected.contains(day),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildDayChip(
    BuildContext context,
    DateTime day, {
    required bool isBase,
    required bool isSelected,
  }) {
    final dayName = DateFormat('EEE').format(day);
    final dayNum = DateFormat('d').format(day);
    final active = isBase || isSelected;

    return GestureDetector(
      onTap: isBase ? null : () => onToggle(day),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            dayName,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: active ? AppColors.primary : AppColors.secondary,
            ),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? AppColors.primary : AppColors.surfaceContainer,
              border: Border.all(
                color: active
                    ? AppColors.primary
                    : AppColors.outlineVariant.withValues(alpha: 0.5),
                width: active ? 1.5 : 1,
              ),
            ),
            child: Center(
              child: Text(
                dayNum,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: active
                      ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
                      : AppColors.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Live Nutrition Preview & Donut Breakdown ────────────────────────────────
class _NutritionPreview extends ConsumerStatefulWidget {
  final FoodData? food;
  final RecipeData? recipe;
  final int recipeRevision;
  final double amount;
  final String unit;
  final DateTime date;

  const _NutritionPreview({
    required this.food,
    required this.recipe,
    this.recipeRevision = 0,
    required this.amount,
    required this.unit,
    required this.date,
  });

  @override
  ConsumerState<_NutritionPreview> createState() => _NutritionPreviewState();
}

class _NutritionPreviewState extends ConsumerState<_NutritionPreview> {
  bool _showMicros = false;
  Future<DailyTotals>? _future;
  String? _futureKey;

  Future<DailyTotals> _cachedResolve() {
    final f = widget.food;
    final foodStamp = f == null
        ? 'null'
        : '${f.id}:${f.kcalPer100g}:${f.proteinPer100g}:${f.carbsPer100g}:${f.fatPer100g}:${f.fiberPer100g}:${f.servingGrams}:${f.servingAmount}:${f.servingUnit}:${f.referenceBasis}:${f.sourceMetadataJson}';
    final key =
        '$foodStamp|${widget.recipe?.id}:${widget.recipe?.servings}:${widget.recipeRevision}|${widget.amount}|${widget.unit}';
    if (_futureKey != key || _future == null) {
      _futureKey = key;
      _future = _resolve();
    }
    return _future!;
  }

  Future<DailyTotals> _resolve() async {
    final repo = ref.read(nutritionRepositoryProvider);
    if (widget.amount <= 0) return DailyTotals.empty;

    final draft = FoodEntryData(
      id: -1,
      dateIso: DateFormat('yyyy-MM-dd').format(widget.date),
      meal: 'preview',
      foodId: widget.food?.id,
      recipeId: widget.recipe?.id,
      servings: widget.recipe != null ? widget.amount : 1,
      gramsOverride: widget.unit == 'g' ? widget.amount : null,
      portionAmount: widget.food != null ? widget.amount : null,
      portionUnit: widget.food != null ? widget.unit : null,
      loggedAt: widget.date,
    );
    return repo.macrosForEntry(draft);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final targets =
        ref.watch(effectiveTargetsProvider(widget.date)).asData?.value ??
        ref.watch(baselineTargetsProvider);

    return FutureBuilder<DailyTotals>(
      future: _cachedResolve(),
      builder: (context, snap) {
        final t = snap.data;
        if (t == null || t.kcal <= 0) {
          return const SizedBox.shrink();
        }
        final split = MacroSplit.fromGrams(
          proteinG: t.proteinG,
          carbsG: t.carbsG,
          fatG: t.fatG,
        );

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Macro Donut Ring + 3 Macro Columns ────────────────────────
              Row(
                children: [
                  SizedBox(
                    width: 74,
                    height: 74,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(74, 74),
                          painter: _MacroDonutPainter(
                            proteinG: t.proteinG,
                            carbsG: t.carbsG,
                            fatG: t.fatG,
                            proteinColor: AppColors.macroProtein,
                            carbsColor: AppColors.macroCarbs,
                            fatColor: AppColors.macroFat,
                            trackColor: AppColors.outlineVariant.withValues(
                              alpha: 0.25,
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${t.kcal.round()}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              'Cal',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.secondary,
                                fontSize: 9,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _macroColumn(
                          theme,
                          share: split.carbsShare,
                          grams: t.carbsG,
                          label: 'Net Carbs',
                          color: AppColors.macroCarbs,
                        ),
                        _macroColumn(
                          theme,
                          share: split.fatShare,
                          grams: t.fatG,
                          label: 'Fat',
                          color: AppColors.macroFat,
                        ),
                        _macroColumn(
                          theme,
                          share: split.proteinShare,
                          grams: t.proteinG,
                          label: 'Protein',
                          color: AppColors.macroProtein,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── Percent of Your Daily Goals Header & Bars ─────────────────
              Text(
                'Percent of Your Daily Goals',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _goalBarCell(
                      theme,
                      label: 'Calories',
                      value: t.kcal,
                      target: targets?.kcal.toDouble(),
                      color: AppColors.macroKcal,
                      isKcal: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _goalBarCell(
                      theme,
                      label: 'Net Carbs',
                      value: t.carbsG,
                      target: targets?.carbsG.toDouble(),
                      color: AppColors.macroCarbs,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _goalBarCell(
                      theme,
                      label: 'Fat',
                      value: t.fatG,
                      target: targets?.fatG.toDouble(),
                      color: AppColors.macroFat,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _goalBarCell(
                      theme,
                      label: 'Protein',
                      value: t.proteinG,
                      target: targets?.proteinG.toDouble(),
                      color: AppColors.macroProtein,
                    ),
                  ),
                ],
              ),

              // ── Optional Micronutrients Accordion ─────────────────────────
              if (t.hasMicros) ...[
                const SizedBox(height: 10),
                InkWell(
                  onTap: () => setState(() => _showMicros = !_showMicros),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'More nutrients',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: _showMicros ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.expand_more,
                            size: 18,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.topLeft,
                  child: !_showMicros
                      ? const SizedBox.shrink()
                      : _microsList(theme, t),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _macroColumn(
    ThemeData theme, {
    required double share,
    required double grams,
    required String label,
    required Color color,
  }) {
    final pct = (share * 100).round();
    return Column(
      children: [
        Text(
          '$pct%',
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.hxInk(color),
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${_fmtAmount(grams)}g',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.secondary,
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _goalBarCell(
    ThemeData theme, {
    required String label,
    required double value,
    required double? target,
    required Color color,
    bool isKcal = false,
  }) {
    final pct = (target != null && target > 0)
        ? (value / target).clamp(0.0, 1.0)
        : 0.0;
    final pctInt = (pct * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.secondary,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 5,
            color: AppColors.outlineVariant.withValues(alpha: 0.3),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: pct > 0 ? pct : 0.01,
                child: Container(color: color),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '$pctInt%',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
            Text(
              target != null && target > 0
                  ? isKcal
                        ? NumberFormat('#,###').format(target.round())
                        : '${target.round()}g'
                  : '--',
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.secondary,
                fontSize: 9,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _microsList(ThemeData theme, DailyTotals t) {
    final rows = <(String, String)>[
      if (t.fiberG > 0) ('Fibre', '${t.fiberG.toStringAsFixed(1)} g'),
      if (t.sodiumMg > 0) ('Sodium', '${t.sodiumMg.round()} mg'),
      if (t.potassiumMg > 0) ('Potassium', '${t.potassiumMg.round()} mg'),
      if (t.cholesterolMg > 0) ('Cholesterol', '${t.cholesterolMg.round()} mg'),
      for (final e in t.micros.entries)
        if (e.value > 0) (e.key, e.value.toStringAsFixed(1)),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          for (final (name, val) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    name,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                  Text(
                    val,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Custom Painter for Macro Donut Ring ──────────────────────────────────────
class _MacroDonutPainter extends CustomPainter {
  final double proteinG;
  final double carbsG;
  final double fatG;
  final Color proteinColor;
  final Color carbsColor;
  final Color fatColor;
  final Color trackColor;

  _MacroDonutPainter({
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.proteinColor,
    required this.carbsColor,
    required this.fatColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final strokeWidth = 6.0;
    final radius = (size.width - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    final totalGrams = proteinG + carbsG + fatG;
    if (totalGrams <= 0) return;

    final pShare = proteinG / totalGrams;
    final cShare = carbsG / totalGrams;
    final fShare = fatG / totalGrams;

    final rect = Rect.fromCircle(center: center, radius: radius);
    double startAngle = -math.pi / 2;

    if (cShare > 0) {
      final sweepAngle = 2 * math.pi * cShare;
      final paint = Paint()
        ..color = carbsColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        startAngle + 0.04,
        math.max(0, sweepAngle - 0.08),
        false,
        paint,
      );
      startAngle += sweepAngle;
    }

    if (fShare > 0) {
      final sweepAngle = 2 * math.pi * fShare;
      final paint = Paint()
        ..color = fatColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        startAngle + 0.04,
        math.max(0, sweepAngle - 0.08),
        false,
        paint,
      );
      startAngle += sweepAngle;
    }

    if (pShare > 0) {
      final sweepAngle = 2 * math.pi * pShare;
      final paint = Paint()
        ..color = proteinColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        startAngle + 0.04,
        math.max(0, sweepAngle - 0.08),
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MacroDonutPainter oldDelegate) =>
      oldDelegate.proteinG != proteinG ||
      oldDelegate.carbsG != carbsG ||
      oldDelegate.fatG != fatG ||
      oldDelegate.proteinColor != proteinColor ||
      oldDelegate.carbsColor != carbsColor ||
      oldDelegate.fatColor != fatColor;
}
