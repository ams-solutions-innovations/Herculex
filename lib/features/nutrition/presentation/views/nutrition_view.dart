import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/theme/progress_scale.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/application/goals_providers.dart';
import 'package:herculex/features/nutrition/application/meal_slots_provider.dart';
import 'package:herculex/features/nutrition/application/nutrient_settings_provider.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/application/tdee_providers.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/domain/carb_cycling.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/food_insights.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/nutrition/domain/meal.dart';
import 'package:herculex/features/nutrition/domain/meal_slots.dart';
import 'package:herculex/features/nutrition/domain/nutrient_definitions.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/rambler_food_dialog.dart';
import 'package:herculex/features/nutrition/presentation/sheets/custom_food_form_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/food_picker_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/log_entry_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/quick_add_sheet.dart';
import 'package:herculex/features/nutrition/presentation/sheets/tdee_estimate_sheet.dart';
import 'package:herculex/features/nutrition/presentation/views/barcode_scanner_view.dart';
import 'package:herculex/features/nutrition/presentation/widgets/alcohol_coach_card.dart';
import 'package:herculex/features/nutrition/presentation/widgets/food_nutrition_gradient.dart';
import 'package:herculex/features/nutrition/presentation/widgets/macro_rings.dart';
import 'package:herculex/features/nutrition/presentation/widgets/tdee_estimate_badge.dart';
import 'package:intl/intl.dart';

class NutritionView extends ConsumerStatefulWidget {
  const NutritionView({super.key});

  @override
  ConsumerState<NutritionView> createState() => _NutritionViewState();
}

class _NutritionViewState extends ConsumerState<NutritionView> {
  // Large virtual page space; page 5000 == today.
  static const int _kCenter = 5000;
  late final PageController _pageCtrl;
  bool _settling = false;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController(initialPage: _kCenter);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  DateTime _pageToDate(int page) {
    final today = DateUtils.dateOnly(DateTime.now());
    return DateUtils.addDaysToDate(today, page - _kCenter);
  }

  int _dateToPage(DateTime date) {
    final today = DateUtils.dateOnly(DateTime.now());
    return _kCenter + today.calendarDaysUntil(date);
  }

  void _onPageChanged(int page) {
    if (_settling) return;
    ref.read(selectedDateProvider.notifier).state = _pageToDate(page);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = ref.watch(selectedDateProvider);

    // If date was changed externally (date picker), sync the page controller.
    final targetPage = _dateToPage(date);
    if (_pageCtrl.hasClients &&
        _pageCtrl.page?.round() != targetPage &&
        !_settling) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _settling = true;
        _pageCtrl
            .animateToPage(
              targetPage,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
            )
            .then((_) {
              if (mounted) {
                setState(() => _settling = false);
              }
            });
      });
    }

    final isToday = DateUtils.isSameDay(date, DateTime.now());
    final isWide = HxBreakpoints.isWide(context);
    final showMicronutrients = ref.watch(micronutrientsVisibleProvider);
    final totals =
        ref.watch(dailyTotalsProvider(date)).asData?.value ?? DailyTotals.empty;
    final hasMicros = showMicronutrients && totals.hasMicros;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final navBarTopInSafeArea = bottomInset > 0 ? 68.0 : 76.0;
    final buttonBottom = hasMicros
        ? (navBarTopInSafeArea + HxSpace.x2)
        : (HxNavBar.clearanceOf(context) + 12);

    return Scaffold(
      // Edge to edge at the bottom so the day scrolls on under the home
      // indicator; the lists and the "Go to today" button add the inset.
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: _buildDateHeader(context, date, theme, isWide),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageCtrl,
                    physics: isWide
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    onPageChanged: _onPageChanged,
                    itemBuilder: (context, page) {
                      final pageDate = _pageToDate(page);
                      return _DayPage(date: pageDate);
                    },
                  ),
                ),
              ],
            ),
            if (!isWide)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: 0,
                right: 0,
                bottom: buttonBottom + bottomInset,
                child: Center(
                  child: IgnorePointer(
                    ignoring: isToday,
                    child: AnimatedSlide(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      offset: isToday ? const Offset(0, 0.6) : Offset.zero,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 180),
                        opacity: isToday ? 0 : 1,
                        child: FilledButton.icon(
                          onPressed: () {
                            Haptics.selection();
                            ref.read(selectedDateProvider.notifier).state =
                                DateUtils.dateOnly(DateTime.now());
                          },
                          icon: const Icon(Icons.today_rounded, size: 18),
                          label: const Text('Go to today'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateHeader(
    BuildContext context,
    DateTime date,
    ThemeData theme,
    bool isWide,
  ) {
    final today = DateTime.now();
    final isToday =
        date.year == today.year &&
        date.month == today.month &&
        date.day == today.day;
    final label = isToday ? 'Today' : DateFormat('EEE, MMM d').format(date);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: HxBreakpoints.wideMax),
        child: SizedBox(
          height: 48,
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.donut_small_outlined),
                tooltip: 'Nutrient overview',
                onPressed: () => context.push(AppRoutes.nutrientOverview),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      tooltip: 'Previous day',
                      onPressed: () {
                        final prev = DateUtils.addDaysToDate(date, -1);
                        ref.read(selectedDateProvider.notifier).state = prev;
                      },
                    ),
                    TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: date,
                          firstDate: DateTime(2020),
                          lastDate: today.addDays(30),
                        );
                        if (picked != null) {
                          ref.read(selectedDateProvider.notifier).state =
                              DateUtils.dateOnly(picked);
                        }
                      },
                      child: Text(
                        label,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      tooltip: 'Next day',
                      onPressed: () {
                        final next = DateUtils.addDaysToDate(date, 1);
                        ref.read(selectedDateProvider.notifier).state = next;
                      },
                    ),
                    if (isWide && !isToday) ...[
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.today_rounded, size: 16),
                        label: const Text('Today'),
                        onPressed: () {
                          Haptics.selection();
                          ref.read(selectedDateProvider.notifier).state =
                              DateUtils.dateOnly(DateTime.now());
                        },
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                tooltip: 'Nutrition options',
                onSelected: (value) {
                  switch (value) {
                    case 'targets':
                      context.push(AppRoutes.nutritionTargets);
                      break;
                    case 'nutrients':
                      context.push(AppRoutes.nutritionNutrients);
                      break;
                    case 'meal_slots':
                      context.push(AppRoutes.nutritionMealSlots);
                      break;
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'targets',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 20),
                        SizedBox(width: 12),
                        Text('Targets & dieting'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'nutrients',
                    child: Row(
                      children: [
                        Icon(Icons.science_outlined, size: 20),
                        SizedBox(width: 12),
                        Text('Edit nutrients shown'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'meal_slots',
                    child: Row(
                      children: [
                        Icon(Icons.tune_outlined, size: 20),
                        SizedBox(width: 12),
                        Text('Edit meal slots'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Per-day page rendered inside the PageView ────────────────────────────────

class _DayPage extends ConsumerWidget {
  final DateTime date;
  const _DayPage({required this.date});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final totalsAsync = ref.watch(dailyTotalsProvider(date));
    final totals = totalsAsync.asData?.value ?? DailyTotals.empty;
    final entriesByMealAsync = ref.watch(entriesByMealProvider(date));
    final configuredSlots = ref.watch(mealSlotsProvider);
    final visibleNutrients = ref.watch(visibleNutrientIdsProvider);
    final showMicronutrients = ref.watch(micronutrientsVisibleProvider);
    final targets =
        ref.watch(effectiveTargetsProvider(date)).asData?.value ??
        ref.watch(baselineTargetsProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;

        // 1. Mobile layout (< 768px): clean vertical flow as before
        if (width < HxBreakpoints.tablet) {
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              140 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: MacroRings(totals: totals, targets: targets),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: AlcoholCoachCard(date: date),
              ),
              if (targets == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                  child: Text(
                    'Add your weight, height, and age in profile to compute macro targets.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                ),
              if (showMicronutrients && totals.hasMicros)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: _MineralsRow(
                    totals: totals,
                    theme: theme,
                    visibleIds: visibleNutrients,
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final defaultMealKey = configuredSlots.isNotEmpty
                            ? configuredSlots.first.key
                            : 'snack';
                        QuickAddSheet.show(
                          context,
                          date: date,
                          mealKey: defaultMealKey,
                        );
                      },
                      icon: const Icon(Icons.bolt_rounded, size: 16),
                      label: const Text('Quick Add'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final defaultMealKey = configuredSlots.isNotEmpty
                            ? configuredSlots.last.key
                            : 'snack';
                        QuickAddSheet.show(
                          context,
                          date: date,
                          mealKey: defaultMealKey,
                          isFullDay: true,
                        );
                      },
                      icon: const Icon(Icons.today_rounded, size: 16),
                      label: const Text('Quick Full Day'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => RamblerFoodDialog.show(
                    context,
                    date: date,
                    initialMealKey: Meal.forTimeOfDay(
                      ref.read(clockProvider).now(),
                    ).name,
                  ),
                  icon: const Icon(Icons.mic_rounded, size: 16),
                  label: const Text('Rambler'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              entriesByMealAsync.when(
                data: (byMeal) {
                  final slots = [
                    ...configuredSlots,
                    for (final key in byMeal.keys)
                      if (!configuredSlots.any((slot) => slot.key == key))
                        MealSlot(key: key, label: key),
                  ];
                  return Column(
                    children: [
                      for (final meal in slots) ...[
                        _MealAccordion(
                          meal: meal,
                          entries: byMeal[meal.key] ?? const [],
                          date: date,
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  );
                },
                loading: () => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => HxLoadError(e),
              ),
            ],
          );
        }

        // 2. Tablet / Medium layout (768px - 1080px): 2 responsive columns
        if (width < HxBreakpoints.desktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: HxBreakpoints.wideMax,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 80),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 340,
                      child: Column(
                        children: [
                          _DesktopMacroCard(
                            date: date,
                            totals: totals,
                            targets: targets,
                          ),
                          const SizedBox(height: 16),
                          _DesktopQuickLogCard(date: date),
                          const SizedBox(height: 16),
                          _DesktopWeeklyOverviewCard(
                            date: date,
                            targets: targets,
                          ),
                          const SizedBox(height: 16),
                          _DesktopTdeeStatusCard(date: date, targets: targets),
                          const SizedBox(height: 16),
                          _DesktopCarbCyclingCard(date: date),
                          if (showMicronutrients && totals.hasMicros) ...[
                            const SizedBox(height: 16),
                            _MineralsRow(
                              totals: totals,
                              theme: theme,
                              visibleIds: visibleNutrients,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: _DesktopMainPanel(
                        date: date,
                        configuredSlots: configuredSlots,
                        byMealAsync: entriesByMealAsync,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        // 3. Wide Desktop layout (>= 1080px): multi-column layout
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: HxBreakpoints.wideMax),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 80),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left / Primary Column (Macro summary, targets, quick log)
                  SizedBox(
                    width: 320,
                    child: Column(
                      children: [
                        _DesktopMacroCard(
                          date: date,
                          totals: totals,
                          targets: targets,
                        ),
                        const SizedBox(height: 16),
                        _DesktopQuickLogCard(date: date),
                        if (showMicronutrients && totals.hasMicros) ...[
                          const SizedBox(height: 16),
                          _MineralsRow(
                            totals: totals,
                            theme: theme,
                            visibleIds: visibleNutrients,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  // Main Column (Meals & itemized food entries)
                  Expanded(
                    child: _DesktopMainPanel(
                      date: date,
                      configuredSlots: configuredSlots,
                      byMealAsync: entriesByMealAsync,
                    ),
                  ),
                  const SizedBox(width: 20),
                  // Side Column (Weekly overview, TDEE status, carb cycling)
                  SizedBox(
                    width: 310,
                    child: Column(
                      children: [
                        _DesktopWeeklyOverviewCard(
                          date: date,
                          targets: targets,
                        ),
                        const SizedBox(height: 16),
                        _DesktopTdeeStatusCard(date: date, targets: targets),
                        const SizedBox(height: 16),
                        _DesktopCarbCyclingCard(date: date),
                        const SizedBox(height: 16),
                        const _DesktopNavigationCard(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Desktop Panels & Responsive Widgets ──────────────────────────────────────

class _DesktopMacroCard extends StatelessWidget {
  final DateTime date;
  final DailyTotals totals;
  final MacroTargets? targets;

  const _DesktopMacroCard({
    required this.date,
    required this.totals,
    required this.targets,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final t = targets;

    final remaining = t != null ? (t.kcal - totals.kcal).round() : null;
    final isOver = remaining != null && remaining < 0;

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.donut_large_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'DAILY TARGETS',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.tune_outlined, size: 18),
                tooltip: 'Adjust targets',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => context.push(AppRoutes.nutritionTargets),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: MacroRings(totals: totals, targets: targets),
          ),
          const SizedBox(height: 16),
          if (t == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                children: [
                  Text(
                    'Add your weight, height, and age in profile to compute macro targets.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => context.push(AppRoutes.nutritionTargets),
                      child: const Text('Set Targets'),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // Calorie summary bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    '${totals.kcal.round()} of ${t.kcal} kcal',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  isOver
                      ? '${remaining.abs()} kcal over'
                      : '$remaining kcal left',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isOver ? hx.danger : hx.success,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (totals.kcal / t.kcal).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: AppColors.surfaceVariant,
                valueColor: AlwaysStoppedAnimation<Color>(
                  HxProgressScale.colorOf(
                    hx,
                    value: totals.kcal.round(),
                    goal: t.kcal,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            // Individual Macro Bars
            _MacroProgressRow(
              label: 'Protein',
              current: totals.proteinG.round(),
              target: t.proteinG,
              unit: 'g',
              color: AppColors.macroProtein,
            ),
            const SizedBox(height: 8),
            _MacroProgressRow(
              label: 'Carbs',
              current: totals.carbsG.round(),
              target: t.carbsG,
              unit: 'g',
              color: AppColors.macroCarbs,
            ),
            const SizedBox(height: 8),
            _MacroProgressRow(
              label: 'Fats',
              current: totals.fatG.round(),
              target: t.fatG,
              unit: 'g',
              color: AppColors.macroFat,
            ),
          ],
        ],
      ),
    );
  }
}

class _MacroProgressRow extends StatelessWidget {
  final String label;
  final int current;
  final int target;
  final String unit;
  final Color color;

  const _MacroProgressRow({
    required this.label,
    required this.current,
    required this.target,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = target > 0 ? (current / target).clamp(0.0, 1.0) : 0.0;
    final pctInt = target > 0 ? (current / target * 100).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$current / $target $unit ($pctInt%)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 4,
            backgroundColor: AppColors.surfaceVariant,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _DesktopQuickLogCard extends ConsumerWidget {
  final DateTime date;
  const _DesktopQuickLogCard({required this.date});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final slots = ref.watch(mealSlotsProvider);
    final defaultMealKey = slots.isNotEmpty ? slots.first.key : 'breakfast';

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'QUICK ACTIONS',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => FoodPickerSheet.show(
                context,
                date: date,
                mealKey: defaultMealKey,
              ),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Log Food'),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => CustomFoodFormSheet.show(context),
                  icon: const Icon(Icons.restaurant_menu_outlined, size: 16),
                  label: const Text('Custom'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => BarcodeScannerView.show(context),
                  icon: const Icon(Icons.qr_code_scanner, size: 16),
                  label: const Text('Barcode'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => QuickAddSheet.show(
                    context,
                    date: date,
                    mealKey: defaultMealKey,
                  ),
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('Quick Add'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => QuickAddSheet.show(
                    context,
                    date: date,
                    mealKey: slots.isNotEmpty ? slots.last.key : 'snack',
                    isFullDay: true,
                  ),
                  icon: const Icon(Icons.today_rounded, size: 16),
                  label: const Text('Full Day'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DesktopWeeklyOverviewCard extends ConsumerWidget {
  final DateTime date;
  final MacroTargets? targets;

  const _DesktopWeeklyOverviewCard({required this.date, required this.targets});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final avgKcal = ref.watch(averageWeeklyCaloriesProvider);
    final history = ref.watch(nutritionHistoryProvider).asData?.value;
    final targetKcal = targets?.kcal;

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'WEEKLY OVERVIEW',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                tooltip: 'View trends',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => context.push(AppPaths.macroTrends('kcal')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (avgKcal != null) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(
                  '${avgKcal.round()}',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  'kcal / day avg',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
            if (targetKcal != null) ...[
              const SizedBox(height: 4),
              Builder(
                builder: (context) {
                  final diff = (avgKcal - targetKcal).round();
                  final isUnder = diff <= 0;
                  final text = isUnder
                      ? '${diff.abs()} kcal under'
                      : '+$diff kcal over';
                  final color = diff.abs() <= 50
                      ? context.hxSwap(Colors.greenAccent, (hx) => hx.success)
                      : (isUnder
                            ? context.hxSwap(
                                Colors.lightBlueAccent,
                                (hx) => hx.domainRecovery,
                              )
                            : context.hxSwap(
                                Colors.orangeAccent,
                                (hx) => hx.warning,
                              ));
                  return Row(
                    children: [
                      Icon(
                        isUnder ? Icons.trending_down : Icons.trending_up,
                        size: 14,
                        color: context.hxInk(color),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          text,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.hxInk(color),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ] else ...[
            Text(
              'Log across 7 days to see weekly average intake.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondary,
              ),
            ),
          ],
          const SizedBox(height: 14),
          _MiniWeekBars(
            selectedDate: date,
            history: history,
            targetKcal: targetKcal,
          ),
        ],
      ),
    );
  }
}

class _MiniWeekBars extends ConsumerWidget {
  final DateTime selectedDate;
  final Map<String, DailyTotals>? history;
  final int? targetKcal;

  const _MiniWeekBars({
    required this.selectedDate,
    required this.history,
    required this.targetKcal,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final days = <DateTime>[];
    for (int i = 6; i >= 0; i--) {
      days.add(today.addDays(-i));
    }

    final target = targetKcal ?? 2000;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (final d in days)
            _DayBarItem(
              date: d,
              isSelected: DateUtils.isSameDay(d, selectedDate),
              totals: history?[DateFormat('yyyy-MM-dd').format(d)],
              targetKcal: target,
              onTap: () {
                Haptics.selection();
                ref.read(selectedDateProvider.notifier).state = d;
              },
            ),
        ],
      ),
    );
  }
}

class _DayBarItem extends StatelessWidget {
  final DateTime date;
  final bool isSelected;
  final DailyTotals? totals;
  final int targetKcal;
  final VoidCallback onTap;

  const _DayBarItem({
    required this.date,
    required this.isSelected,
    required this.totals,
    required this.targetKcal,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final kcal = totals?.kcal.round() ?? 0;
    final pct = (kcal / targetKcal).clamp(0.0, 1.2);
    final barHeight = (pct * 32).clamp(4.0, 36.0);
    final dayLetter = DateFormat('E').format(date).substring(0, 1);

    final color = kcal == 0
        ? AppColors.surfaceVariant
        : (kcal > targetKcal * 1.1
              ? context.hxSwap(Colors.orangeAccent, (hx) => hx.warning)
              : AppColors.macroKcal);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              kcal > 0 ? '$kcal' : '—',
              style: TextStyle(
                fontSize: 9,
                color: isSelected ? AppColors.primary : AppColors.secondary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: 16,
              height: 36,
              alignment: Alignment.bottomCenter,
              child: Container(
                width: 14,
                height: barHeight,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : color,
                  borderRadius: BorderRadius.circular(4),
                  border: isSelected
                      ? Border.all(
                          color: context.hxSwap(
                            Colors.white,
                            (hx) => hx.onSurface,
                          ),
                          width: 1.5,
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              dayLetter,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.primary : AppColors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopTdeeStatusCard extends ConsumerWidget {
  final DateTime date;
  final MacroTargets? targets;

  const _DesktopTdeeStatusCard({required this.date, required this.targets});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final estimate = ref.watch(tdeeEstimateProvider);

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                size: 18,
                color: context.hxSwap(
                  Colors.deepOrangeAccent,
                  (hx) => hx.macroFatText,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ENERGY & METABOLISM',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.info_outline, size: 16),
                tooltip: 'TDEE calibration details',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => showTdeeEstimateSheet(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const TdeeEstimateBadge(alignment: Alignment.centerLeft),
          if (estimate != null) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Maintenance:',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${estimate.kcal} kcal',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (targets != null) ...[
              const SizedBox(height: 4),
              Builder(
                builder: (context) {
                  final diff = targets!.kcal - estimate.kcal;
                  final isDeficit = diff < -50;
                  final isSurplus = diff > 50;
                  final text = isDeficit
                      ? '${diff.abs()} kcal deficit'
                      : (isSurplus ? '+$diff kcal surplus' : 'Maintenance');
                  final color = isDeficit
                      ? context.hxSwap(
                          Colors.lightBlueAccent,
                          (hx) => hx.domainRecovery,
                        )
                      : (isSurplus
                            ? context.hxSwap(
                                Colors.amberAccent,
                                (hx) => hx.warning,
                              )
                            : context.hxSwap(
                                Colors.greenAccent,
                                (hx) => hx.success,
                              ));
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Target Goal:',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.secondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        text,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.hxInk(color),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DesktopCarbCyclingCard extends ConsumerWidget {
  final DateTime date;
  const _DesktopCarbCyclingCard({required this.date});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final cycleAsync = ref.watch(generatedCarbCycleProvider(date));

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.swap_horiz_rounded,
                size: 18,
                color: context.hxInk(AppColors.macroCarbs),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'CARB CYCLING',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          cycleAsync.when(
            data: (levels) {
              if (levels.length != 7) return const SizedBox.shrink();
              final dayIndex = (date.weekday - DateTime.monday) % 7;
              final todayLevel = levels[dayIndex];
              final levelColor = switch (todayLevel) {
                CarbLevel.high => context.hxInk(Colors.orangeAccent),
                CarbLevel.medium => AppColors.primary,
                CarbLevel.low => context.hxInk(Colors.tealAccent),
              };

              const dayNames = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: levelColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: levelColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          '${todayLevel.label} Carbs Today',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: levelColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (int i = 0; i < 7; i++)
                        _CarbDayChip(
                          letter: dayNames[i],
                          level: levels[i],
                          isToday: i == dayIndex,
                        ),
                    ],
                  ),
                ],
              );
            },
            loading: () => const SizedBox(height: 32),
            error: (_, _) => Text(
              'Dynamic carb cycling based on training schedule',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CarbDayChip extends StatelessWidget {
  final String letter;
  final CarbLevel level;
  final bool isToday;

  const _CarbDayChip({
    required this.letter,
    required this.level,
    required this.isToday,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (level) {
      CarbLevel.high => context.hxInk(Colors.orangeAccent),
      CarbLevel.medium => AppColors.primary,
      CarbLevel.low => context.hxInk(Colors.tealAccent),
    };

    return Container(
      width: 28,
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: isToday
            ? color.withValues(alpha: 0.25)
            : AppColors.surfaceVariant.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(6),
        border: isToday ? Border.all(color: color, width: 1.5) : null,
      ),
      child: Column(
        children: [
          Text(
            letter,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
              color: isToday ? AppColors.onSurface : AppColors.secondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            level.id.substring(0, 1).toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: context.hxInk(color),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopNavigationCard extends StatelessWidget {
  const _DesktopNavigationCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;

    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MANAGE & EXPLORE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: hx.onSurfaceVariant,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          _NavLinkTile(
            icon: Icons.donut_small_outlined,
            title: 'Nutrient Overview',
            onTap: () => context.push(AppRoutes.nutrientOverview),
          ),
          _NavLinkTile(
            icon: Icons.tune_outlined,
            title: 'Meal Slots',
            onTap: () => context.push(AppRoutes.nutritionMealSlots),
          ),
          _NavLinkTile(
            icon: Icons.science_outlined,
            title: 'Nutrients Displayed',
            onTap: () => context.push(AppRoutes.nutritionNutrients),
          ),
          _NavLinkTile(
            icon: Icons.edit_note_rounded,
            title: 'Custom Foods',
            onTap: () => context.push(AppRoutes.customFoods),
          ),
        ],
      ),
    );
  }
}

class _NavLinkTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _NavLinkTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Icon(Icons.chevron_right, size: 14, color: AppColors.secondary),
          ],
        ),
      ),
    );
  }
}

class _DesktopMainPanel extends StatelessWidget {
  final DateTime date;
  final List<MealSlot> configuredSlots;
  final AsyncValue<Map<String, List<FoodEntryData>>> byMealAsync;

  const _DesktopMainPanel({
    required this.date,
    required this.configuredSlots,
    required this.byMealAsync,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return byMealAsync.when(
      data: (byMeal) {
        final slots = [
          ...configuredSlots,
          for (final key in byMeal.keys)
            if (!configuredSlots.any((slot) => slot.key == key))
              MealSlot(key: key, label: key),
        ];

        int totalEntries = 0;
        for (final list in byMeal.values) {
          totalEntries += list.length;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Text(
                    "TODAY'S MEALS",
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$totalEntries logged',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => context.push(AppRoutes.nutritionMealSlots),
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: const Text('Edit slots'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.secondary,
                      textStyle: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            for (final meal in slots) ...[
              _MealAccordion(
                meal: meal,
                entries: byMeal[meal.key] ?? const [],
                date: date,
                initialExpanded: true,
              ),
              const SizedBox(height: 12),
            ],
          ],
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) =>
          Padding(padding: const EdgeInsets.all(16), child: HxLoadError(e)),
    );
  }
}

/// Expandable meal accordion. Header shows macro percentages or grams; tapping the macro row
/// toggles between % and g for all meals. The "+ Add" button lives at the
/// bottom of the expanded body.
class _MealAccordion extends ConsumerStatefulWidget {
  final MealSlot meal;
  final List<FoodEntryData> entries;
  final DateTime date;
  final bool initialExpanded;

  const _MealAccordion({
    required this.meal,
    required this.entries,
    required this.date,
    this.initialExpanded = false,
  });

  @override
  ConsumerState<_MealAccordion> createState() => _MealAccordionState();
}

/// What the meal header's macro chip shows. Tapping the chip toggles between
/// share of the meal's energy (%) and grams (g).
enum MacroDisplayMode {
  percent,
  grams;

  MacroDisplayMode get next => switch (this) {
    percent => grams,
    grams => percent,
  };
}

final mealMacroDisplayModeProvider = StateProvider<MacroDisplayMode>(
  (ref) => MacroDisplayMode.percent,
);

class _MealAccordionState extends ConsumerState<_MealAccordion>
    with SingleTickerProviderStateMixin {
  late bool _expanded;

  late final AnimationController _ctrl;
  late final Animation<double> _expandAnim;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initialExpanded;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: _expanded ? 1.0 : 0.0,
    );
    _expandAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void didUpdateWidget(_MealAccordion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialExpanded != oldWidget.initialExpanded &&
        _expanded != widget.initialExpanded) {
      _expanded = widget.initialExpanded;
      if (_expanded) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
  }

  /// Compute per-meal macro totals synchronously from entry metadata stored
  /// on FoodEntryData. Full precision requires async repo calls; we approximate
  /// here using the cached kcal-equivalent fields when available, but the
  /// accurate path is the async _EntryTile which resolves per-food macros.
  /// For the header summary we use a FutureBuilder per accordion.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final macroMode = ref.watch(mealMacroDisplayModeProvider);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Header row ──────────────────────────────────────────────────
          InkWell(
            onTap: _toggle,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
              child: Row(
                children: [
                  Icon(widget.meal.icon, size: 20, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                widget.meal.label,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${widget.entries.length} item${widget.entries.length == 1 ? '' : 's'}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ),
                        _MealCalorieGoal(
                          entries: widget.entries,
                          mealKey: widget.meal.key,
                          date: widget.date,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Macro summary — tapping cycles % ↔ g across all meals
                  if (widget.entries.isNotEmpty)
                    _MealMacroSummary(
                      entries: widget.entries,
                      mealKey: widget.meal.key,
                      date: widget.date,
                      mode: macroMode,
                      onToggle: () => ref
                          .read(mealMacroDisplayModeProvider.notifier)
                          .update((mode) => mode.next),
                    ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      Icons.expand_more,
                      size: 20,
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ── Body (animated) ─────────────────────────────────────────────
          SizeTransition(
            sizeFactor: _expandAnim,
            alignment: Alignment.topCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Divider(height: 1, indent: 16, endIndent: 16),
                if (widget.entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      'Nothing logged.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Column(
                      children: [
                        for (final e in widget.entries) _EntryTile(entry: e),
                      ],
                    ),
                  ),
                // ── + Add button at bottom ───────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => FoodPickerSheet.show(
                        context,
                        date: widget.date,
                        mealKey: widget.meal.key,
                      ),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add food'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: BorderSide(
                          color: AppColors.primary.withValues(alpha: 0.4),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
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

final mealMacroTotalsProvider = FutureProvider.autoDispose
    .family<DailyTotals, ({DateTime date, String mealKey})>((ref, arg) async {
      final repo = ref.watch(nutritionRepositoryProvider);
      final allEntries = await ref.watch(
        entriesForDateProvider(arg.date).future,
      );
      final entries = allEntries.where((e) => e.meal == arg.mealKey).toList();
      var t = DailyTotals.empty;
      for (final e in entries) {
        final m = await repo.macrosForEntry(e);
        t = t.plus(
          kcal: m.kcal,
          proteinG: m.proteinG,
          carbsG: m.carbsG,
          fatG: m.fatG,
        );
      }
      return t;
    });

/// Resolves per-meal macro totals asynchronously and renders a compact
/// "P · C · F" chip. Tapping cycles between grams and % of meal kcal.
/// What the P / C / F chips on a meal say.
///
/// Percentages are each macro's share of the energy the three macros add up
/// to (4 / 4 / 9 kcal per gram), so they always sum to 100 %. They used to
/// divide by the entry's stored kcal, which food data routinely disagrees with
/// (fibre, polyols, rounding): a 10 kcal snack read "C 180%".
@visibleForTesting
({String protein, String carbs, String fat}) mealMacroChipValues({
  required double proteinG,
  required double carbsG,
  required double fatG,
  required MacroDisplayMode mode,
}) {
  final split = MacroSplit.fromGrams(
    proteinG: proteinG,
    carbsG: carbsG,
    fatG: fatG,
  );
  String one(double grams, double share) => switch (mode) {
    MacroDisplayMode.percent =>
      split.totalKcal > 0 ? '${(share * 100).round()}%' : '—',
    MacroDisplayMode.grams => '${grams.toStringAsFixed(0)}g',
  };
  return (
    protein: one(proteinG, split.proteinShare),
    carbs: one(carbsG, split.carbsShare),
    fat: one(fatG, split.fatShare),
  );
}

class _MealMacroSummary extends ConsumerWidget {
  final List<FoodEntryData> entries;
  final String mealKey;
  final DateTime date;
  final MacroDisplayMode mode;
  final VoidCallback onToggle;

  const _MealMacroSummary({
    required this.entries,
    required this.mealKey,
    required this.date,
    required this.mode,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final asyncTotals = ref.watch(
      mealMacroTotalsProvider((date: date, mealKey: mealKey)),
    );

    return asyncTotals.when(
      data: (t) {
        final chips = mealMacroChipValues(
          proteinG: t.proteinG,
          carbsG: t.carbsG,
          fatG: t.fatG,
          mode: mode,
        );

        return Tooltip(
          message: mode == MacroDisplayMode.percent
              ? "Share of this meal's energy. Tap for grams."
              : 'Grams. Tap for share of the meal\'s energy.',
          child: GestureDetector(
            onTap: onToggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MacroChip('P', chips.protein, AppColors.macroProtein, theme),
                  const SizedBox(width: 6),
                  _MacroChip('C', chips.carbs, AppColors.macroCarbs, theme),
                  const SizedBox(width: 6),
                  _MacroChip('F', chips.fat, AppColors.macroFat, theme),
                ],
              ),
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

/// `320 of 600 kcal` under the meal name (§3). Renders just the consumed
/// figure when the slot has no configured goal, and a slim bar once it does.
class _MealCalorieGoal extends ConsumerWidget {
  final List<FoodEntryData> entries;
  final String mealKey;
  final DateTime date;

  const _MealCalorieGoal({
    required this.entries,
    required this.mealKey,
    required this.date,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final goal = ref.watch(
      mealGoalKcalProvider((mealKey: mealKey, date: date)),
    );

    if (entries.isEmpty && goal == null) return const SizedBox.shrink();

    final asyncTotals = ref.watch(
      mealMacroTotalsProvider((date: date, mealKey: mealKey)),
    );

    return asyncTotals.when(
      data: (t) {
        final eaten = t.kcal.round();
        final over = goal != null && HxProgressScale.isOver(eaten, goal);
        final label = goal == null
            ? '$eaten kcal'
            : over
            ? '$eaten of $goal kcal · ${eaten - goal} over'
            : '$eaten of $goal kcal';
        final hx = context.hx;

        return Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: over ? hx.danger : AppColors.secondary,
                  fontWeight: over ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              if (goal != null && goal > 0) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    width: 110,
                    child: LinearProgressIndicator(
                      value: (eaten / goal).clamp(0.0, 1.0),
                      minHeight: 3,
                      backgroundColor: AppColors.surfaceVariant,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        HxProgressScale.colorOf(hx, value: eaten, goal: goal),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
      loading: () => const SizedBox(height: 16),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _MacroChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final ThemeData theme;

  const _MacroChip(this.label, this.value, this.color, this.theme);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: context.hxInk(color),
            fontWeight: FontWeight.bold,
            fontSize: 10,
          ),
        ),
        const SizedBox(width: 2),
        Text(
          value,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

final entryDisplayProvider = FutureProvider.autoDispose
    .family<_EntryDisplay, FoodEntryData>((ref, entry) async {
      final repo = ref.watch(nutritionRepositoryProvider);
      final macros = await repo.macrosForEntry(entry);

      String name = entry.snapshotName ?? '—';
      bool isDeleted = false;
      double? kcalPer100g;

      if (entry.foodId != null) {
        final food = await ref.watch(foodByIdProvider(entry.foodId!).future);
        name = entry.snapshotName ?? (food ?? _placeholderFood()).name;
        isDeleted = food?.deletedAt != null;
        kcalPer100g = food?.kcalPer100g;
      } else if (entry.recipeId != null) {
        final recipe = await ref.watch(
          recipeByIdProvider(entry.recipeId!).future,
        );
        name = entry.snapshotName ?? (recipe ?? _placeholderRecipe()).name;
        isDeleted = recipe?.deletedAt != null;
      }

      if (kcalPer100g == null &&
          (entry.snapshotBasis == '100 g' || entry.snapshotBasis == '100 ml')) {
        kcalPer100g = entry.snapshotKcal;
      }

      final portionText = entry.foodId != null
          ? _foodEntryPortionText(entry)
          : entry.recipeId != null
          ? '${entry.servings.toStringAsFixed(entry.servings.truncateToDouble() == entry.servings ? 0 : 1)} serv'
          : entry.snapshotBasis == NutritionRepository.quickAddDayBasis
          ? 'Full day estimate'
          : 'Quick add';

      return _EntryDisplay(
        name: name,
        isDeleted: isDeleted,
        portionText: portionText,
        kcal: macros.kcal,
        proteinG: macros.proteinG,
        carbsG: macros.carbsG,
        fatG: macros.fatG,
        sodiumMg: macros.sodiumMg,
        potassiumMg: macros.potassiumMg,
        cholesterolMg: macros.cholesterolMg,
        kcalPer100g: kcalPer100g,
      );
    });

String _foodEntryPortionText(FoodEntryData entry) {
  final amount =
      entry.portionAmount ??
      entry.gramsOverride ??
      entry.snapshotServingAmount ??
      entry.snapshotServingGrams ??
      0;
  final unit =
      entry.portionUnit ??
      (entry.gramsOverride != null ? 'g' : entry.snapshotServingUnit ?? 'g');
  final formatted = amount == amount.roundToDouble()
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(1);
  return '$formatted $unit';
}

FoodData _placeholderFood() => FoodData(
  id: 0,
  name: '—',
  kcalPer100g: 0,
  proteinPer100g: 0,
  carbsPer100g: 0,
  fatPer100g: 0,
  referenceBasis: '100 g',
  source: 'local',
  isCustom: false,
  createdAt: DateTime.now(),
);

RecipeData _placeholderRecipe() =>
    RecipeData(id: 0, name: '—', servings: 1, createdAt: DateTime.now());

enum _EntryTileAction {
  editEntry,
  moveToMeal,
  editOriginalFood,
  scanNutritionAi,
  deleteEntry,
}

class _EntryTile extends ConsumerWidget {
  final FoodEntryData entry;
  const _EntryTile({required this.entry});

  Future<void> _openEditPortion(BuildContext context, WidgetRef ref) async {
    if (entry.foodId == null && entry.recipeId == null) {
      await QuickAddSheet.show(
        context,
        date: DateTime.tryParse(entry.dateIso) ?? DateTime.now(),
        mealKey: entry.meal,
        isFullDay: entry.snapshotBasis == NutritionRepository.quickAddDayBasis,
        existingEntry: entry,
      );
      return;
    }
    final repo = ref.read(nutritionRepositoryProvider);
    FoodData? food;
    RecipeData? recipe;
    if (entry.foodId != null) {
      food = await repo.foodById(entry.foodId!);
    } else if (entry.recipeId != null) {
      recipe = await repo.recipeById(entry.recipeId!);
    }
    if (!context.mounted) return;
    await LogEntrySheet.forEntry(
      context,
      entry: entry,
      food: food,
      recipe: recipe,
      date: DateTime.tryParse(entry.dateIso) ?? DateTime.now(),
    );
  }

  Future<void> _openEditOriginalFood(
    BuildContext context,
    WidgetRef ref, {
    bool autoStartAiScan = false,
  }) async {
    final foodId = entry.foodId;
    if (foodId == null) return;
    final repo = ref.read(nutritionRepositoryProvider);
    final food = await repo.foodById(foodId);
    if (food == null || !context.mounted) return;
    final updated = await CustomFoodFormSheet.show(
      context,
      existingFood: food,
      autoStartAiScan: autoStartAiScan,
    );
    if (updated == null) return;
    await repo.refreshEntrySnapshotFromFood(entry.id, updated);
    final entryDate = DateTime.tryParse(entry.dateIso);
    ref.invalidate(foodByIdProvider(updated.id));
    ref.invalidate(foodSearchProvider);
    ref.invalidate(customFoodsProvider);
    ref.invalidate(entryDisplayProvider);
    if (entryDate != null) {
      ref.invalidate(entriesForDateProvider(entryDate));
      ref.invalidate(dailyTotalsProvider(entryDate));
    }
    if (context.mounted) {
      AppNotice.show(
        context,
        'Original food "${updated.name}" updated',
        kind: AppNoticeKind.success,
      );
    }
  }

  Future<void> _deleteWithUndo(
    BuildContext context,
    WidgetRef ref,
    String itemName,
  ) async {
    final repo = ref.read(nutritionRepositoryProvider);
    final entryToRestore = entry;
    await repo.deleteEntry(entry.id);
    if (context.mounted) {
      AppNotice.show(
        context,
        'Deleted "$itemName"',
        actionLabel: 'Undo',
        onAction: () async {
          await repo.restoreEntry(entryToRestore);
        },
      );
    }
  }

  Future<bool> _showMoveToMealSheet(
    BuildContext context,
    WidgetRef ref, {
    required String itemName,
  }) async {
    final mealSlots = ref.read(mealSlotsProvider);
    final repo = ref.read(nutritionRepositoryProvider);
    final theme = Theme.of(context);

    final selectedSlot = await showModalBottomSheet<MealSlot>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            decoration: BoxDecoration(
              color:
                  theme.bottomSheetTheme.backgroundColor ??
                  AppColors.surfaceContainer,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.outlineVariant.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Move to Meal',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (itemName.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      itemName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 16),
                  for (final slot in mealSlots)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: slot.key == entry.meal
                              ? AppColors.primary.withValues(alpha: 0.15)
                              : AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          slot.icon,
                          size: 20,
                          color: slot.key == entry.meal
                              ? AppColors.primary
                              : AppColors.secondary,
                        ),
                      ),
                      title: Text(
                        slot.label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: slot.key == entry.meal
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: slot.key == entry.meal
                              ? AppColors.primary
                              : AppColors.onSurface,
                        ),
                      ),
                      trailing: slot.key == entry.meal
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'Current',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.arrow_forward_ios,
                              size: 14,
                              color: AppColors.secondary,
                            ),
                      onTap: slot.key == entry.meal
                          ? null
                          : () => Navigator.of(sheetContext).pop(slot),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (selectedSlot == null || selectedSlot.key == entry.meal) {
      return false;
    }

    Haptics.selection();
    await repo.updateEntry(id: entry.id, mealKey: selectedSlot.key);
    AppNotice.showWith(ref, 'Moved to ${selectedSlot.label}', title: itemName);
    return true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final asyncDisplay = ref.watch(entryDisplayProvider(entry));

    return asyncDisplay.when(
      data: (display) {
        final style = FoodNutritionStyle.resolve(
          context,
          display.nutritionGrade,
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: HxStickyDismissible(
            key: ValueKey('entry_${entry.id}'),
            borderRadius: BorderRadius.circular(18),
            onDismissed: () => _deleteWithUndo(context, ref, display.name),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: Ink(
                decoration: context.hxFlat(
                  BoxDecoration(
                    color: style.gradient == null ? style.color : null,
                    gradient: style.gradient,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: style.borderColor),
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _showEntryDetail(context, theme, display, ref),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      display.name,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ),
                                  if (display.isDeleted) ...[
                                    const SizedBox(width: 6),
                                    const _DeletedBadge(),
                                  ],
                                ],
                              ),
                              Text(
                                display.subtitleWithMacros,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.secondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${display.kcal.toStringAsFixed(0)} kcal',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        PopupMenuButton<_EntryTileAction>(
                          tooltip: 'Entry options',
                          icon: Icon(
                            Icons.more_vert,
                            size: 20,
                            color: AppColors.secondary,
                          ),
                          padding: EdgeInsets.zero,
                          onSelected: (action) {
                            switch (action) {
                              case _EntryTileAction.editEntry:
                                _openEditPortion(context, ref);
                              case _EntryTileAction.moveToMeal:
                                _showMoveToMealSheet(
                                  context,
                                  ref,
                                  itemName: display.name,
                                );
                              case _EntryTileAction.editOriginalFood:
                                _openEditOriginalFood(context, ref);
                              case _EntryTileAction.scanNutritionAi:
                                _openEditOriginalFood(
                                  context,
                                  ref,
                                  autoStartAiScan: true,
                                );
                              case _EntryTileAction.deleteEntry:
                                _deleteWithUndo(context, ref, display.name);
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: _EntryTileAction.editEntry,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: Icon(Icons.tune_outlined, size: 20),
                                title: Text('Edit logged portion'),
                              ),
                            ),
                            const PopupMenuItem(
                              value: _EntryTileAction.moveToMeal,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: Icon(
                                  Icons.drive_file_move_outlined,
                                  size: 20,
                                ),
                                title: Text('Move to another meal'),
                              ),
                            ),
                            if (entry.foodId != null) ...[
                              const PopupMenuItem(
                                value: _EntryTileAction.editOriginalFood,
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  leading: Icon(Icons.edit_outlined, size: 20),
                                  title: Text('Edit original food'),
                                ),
                              ),
                              const PopupMenuItem(
                                value: _EntryTileAction.scanNutritionAi,
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  leading: Icon(
                                    Icons.document_scanner_outlined,
                                    size: 20,
                                  ),
                                  title: Text('Scan nutrition values (AI)'),
                                ),
                              ),
                            ],
                            PopupMenuItem(
                              value: _EntryTileAction.deleteEntry,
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
                                  'Delete entry',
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
                  ),
                ),
              ),
            ),
          ),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text('Error loading entry: $e'),
      ),
    );
  }

  void _showEntryDetail(
    BuildContext context,
    ThemeData theme,
    _EntryDisplay display,
    WidgetRef ref,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        final repo = ref.read(nutritionRepositoryProvider);
        final mealSlots = ref.read(mealSlotsProvider);
        final currentSlot = mealSlots.firstWhere(
          (s) => s.key == entry.meal,
          orElse: () => MealSlot(key: entry.meal, label: entry.meal),
        );
        final hasMicros =
            display.sodiumMg > 0 ||
            display.potassiumMg > 0 ||
            display.cholesterolMg > 0;
        return Container(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          decoration: BoxDecoration(
            color: theme.bottomSheetTheme.backgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.outlineVariant.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  display.name,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (display.isDeleted) ...[
                                const SizedBox(width: 8),
                                const _DeletedBadge(),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            display.subtitleWithMacros,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.edit, color: AppColors.primary),
                      tooltip: 'Edit entry',
                      onPressed: () {
                        Navigator.of(modalContext).pop();
                        _openEditPortion(context, ref);
                      },
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline,
                        color: context.hxSwap(
                          Colors.redAccent,
                          (hx) => hx.danger,
                        ),
                      ),
                      tooltip: 'Delete entry',
                      onPressed: () {
                        Navigator.of(modalContext).pop();
                        _deleteWithUndo(context, ref, display.name);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  '${display.kcal.toStringAsFixed(0)} kcal',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () async {
                    final moved = await _showMoveToMealSheet(
                      modalContext,
                      ref,
                      itemName: display.name,
                    );
                    if (moved && modalContext.mounted) {
                      Navigator.of(modalContext).pop();
                    }
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          currentSlot.icon,
                          size: 20,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Meal',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                            color: AppColors.secondary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          currentSlot.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.onSurface,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: AppColors.secondary,
                        ),
                      ],
                    ),
                  ),
                ),
                if (hasMicros) ...[
                  const SizedBox(height: 16),
                  Text(
                    'MINERALS',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.secondary,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  microRow('Sodium', display.sodiumMg, 'mg', theme),
                  microRow('Potassium', display.potassiumMg, 'mg', theme),
                  microRow('Cholesterol', display.cholesterolMg, 'mg', theme),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(modalContext).pop();
                      FoodData? food;
                      RecipeData? recipe;
                      if (entry.foodId != null) {
                        food = await repo.foodById(entry.foodId!);
                      } else if (entry.recipeId != null) {
                        recipe = await repo.recipeById(entry.recipeId!);
                      }
                      if (!context.mounted) return;
                      LogEntrySheet.forEntry(
                        context,
                        entry: entry,
                        food: food,
                        recipe: recipe,
                        date:
                            DateTime.tryParse(entry.dateIso) ?? DateTime.now(),
                      );
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit Quantity or Meal'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// RB-05: flags an entry whose food/recipe has been soft-deleted from the
/// catalogue. Matches the rounded-chip idiom used elsewhere for entry-row
/// badges (e.g. the kcal chip in the custom-foods list tile).
class _DeletedBadge extends StatelessWidget {
  const _DeletedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.secondary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Deleted',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: AppColors.secondary,
        ),
      ),
    );
  }
}

class _EntryDisplay {
  final String name;
  final bool isDeleted;
  final String portionText;
  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double sodiumMg;
  final double potassiumMg;
  final double cholesterolMg;
  final double? kcalPer100g;

  _EntryDisplay({
    required this.name,
    this.isDeleted = false,
    required this.portionText,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.sodiumMg = 0,
    this.potassiumMg = 0,
    this.cholesterolMg = 0,
    this.kcalPer100g,
  });

  FoodNutritionGrade get nutritionGrade => FoodInsights.gradeFor(
    name: name,
    kcal: kcal,
    proteinG: proteinG,
    carbsG: carbsG,
    fatG: fatG,
    kcalPer100g: kcalPer100g,
  );

  String get subtitleWithMacros {
    final p = proteinG.toStringAsFixed(0);
    final c = carbsG.toStringAsFixed(0);
    final f = fatG.toStringAsFixed(0);
    return '$portionText  •  P: ${p}g  C: ${c}g  F: ${f}g';
  }
}

class _MineralsRow extends StatefulWidget {
  final DailyTotals totals;
  final ThemeData theme;
  final Set<String> visibleIds;
  const _MineralsRow({
    required this.totals,
    required this.theme,
    required this.visibleIds,
  });

  @override
  State<_MineralsRow> createState() => _MineralsRowState();
}

class _MineralsRowState extends State<_MineralsRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.totals;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            GestureDetector(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.science_outlined,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'MICRONUTRIENTS',
                      style: widget.theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.secondary,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      size: 16,
                      color: AppColors.secondary,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              child: !_expanded
                  ? const SizedBox(width: double.infinity, height: 0)
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        children: [
                          for (final definition in trackedNutrients)
                            if (widget.visibleIds.contains(definition.id)) ...[
                              _NutrientProgressBar(
                                definition: definition,
                                value:
                                    t.nutrient(definition.id) ??
                                    _fallbackValue(t, definition.id),
                                theme: widget.theme,
                              ),
                              const SizedBox(height: 10),
                            ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  double? _fallbackValue(DailyTotals t, String id) {
    switch (id) {
      case 'fiber':
        return t.fiberG > 0 ? t.fiberG : null;
      case 'sodium':
        return t.sodiumMg > 0 ? t.sodiumMg : null;
      case 'potassium':
        return t.potassiumMg > 0 ? t.potassiumMg : null;
      case 'cholesterol':
        return t.cholesterolMg > 0 ? t.cholesterolMg : null;
      default:
        return null;
    }
  }
}

class _NutrientProgressBar extends StatelessWidget {
  final NutrientDefinition definition;
  final double? value;
  final ThemeData theme;

  const _NutrientProgressBar({
    required this.definition,
    required this.value,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final current = value ?? 0.0;
    final target = definition.dailyTarget;
    final hasTarget = target != null && target > 0;
    final pct = hasTarget ? (current / target * 100).round() : null;
    final progress = hasTarget ? (current / target).clamp(0.0, 1.0) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              definition.label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              value == null
                  ? '0 / ${target?.toStringAsFixed(0) ?? '—'} ${definition.unit} (0%)'
                  : '${current.toStringAsFixed(definition.unit == 'g' || definition.unit == 'µg' ? 1 : 0)} / ${target != null ? target.toStringAsFixed(definition.unit == 'g' || definition.unit == 'µg' ? 1 : 0) : '—'} ${definition.unit} ${pct != null ? '($pct%)' : ''}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: value == null ? AppColors.secondary : AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: AppColors.surfaceVariant,
            valueColor: AlwaysStoppedAnimation<Color>(
              progress >= 1.0
                  ? context.hxSwap(Colors.green, (hx) => hx.success)
                  : AppColors.primary,
            ),
          ),
        ),
      ],
    );
  }
}

Widget microRow(String label, double value, String unit, ThemeData theme) {
  if (value <= 0) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.secondary,
          ),
        ),
        Text(
          '${value.toStringAsFixed(0)} $unit',
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}
