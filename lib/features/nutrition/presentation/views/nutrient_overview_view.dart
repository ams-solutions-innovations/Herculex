import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/progress_scale.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';
import 'package:herculex/features/nutrition/domain/nutrient_definitions.dart';
import 'package:herculex/features/nutrition/presentation/widgets/energy_hero_card.dart';
import 'package:herculex/features/supplements/application/supplement_providers.dart';
import 'package:herculex/features/supplements/domain/supplement_intake.dart';
import 'package:intl/intl.dart';

/// Full graphical breakdown of everything eaten on the selected day (§3):
/// the energy split, macros against target, and every tracked nutrient with
/// its share of the reference intake.
class NutrientOverviewView extends ConsumerWidget {
  const NutrientOverviewView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final date = ref.watch(selectedDateProvider);
    final foodTotals =
        ref.watch(dailyTotalsProvider(date)).asData?.value ?? DailyTotals.empty;
    final targets =
        ref.watch(effectiveTargetsProvider(date)).asData?.value ??
        ref.watch(baselineTargetsProvider);

    // Supplement doses count towards micronutrients (§4), but only for today —
    // the taken-set is stored per day and pruned after a week.
    final now = ref.watch(clockProvider).now();
    final isToday = DateUtils.isSameDay(
      date,
      DateTime(now.year, now.month, now.day),
    );
    final intake = isToday
        ? ref.watch(supplementIntakeTodayProvider)
        : SupplementIntake.empty;
    final totals = intake.nutrients.isEmpty
        ? foodTotals
        : foodTotals.plus(micros: intake.nutrients);

    final isEmpty = totals.kcal <= 0 && intake.nutrients.isEmpty;

    return HxScreenShell(
      title: 'Nutrient Overview',
      children: isEmpty
          ? [
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 48,
                  horizontal: 24,
                ),
                child: Center(
                  child: Text(
                    'Nothing logged on ${DateFormat('EEE, MMM d').format(date)} yet.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                ),
              ),
            ]
          : [
              Text(
                DateFormat('EEEE, d MMMM').format(date),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(height: 20),
              EnergyHeroCard(totals: totals, targets: targets),
              const SizedBox(height: 20),
              _SectionTitle('Macronutrients'),
              const SizedBox(height: 2),
              Text(
                'Each bar is your progress towards today\'s goal for it.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(height: 8),
              _MacroBars(totals: totals, targets: targets),
              const SizedBox(height: 24),
              _SectionTitle('Micronutrients'),
              const SizedBox(height: 4),
              Text(
                intake.nutrients.isEmpty
                    ? 'Shown as a share of the daily reference intake. Bars '
                          'are capped at 100%; foods without data contribute '
                          'nothing.'
                    : 'Includes today\'s ticked supplements. Shown as a '
                          'share of the daily reference intake.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
              if (intake.untrackedNames.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '${intake.untrackedNames.join(', ')} '
                  '${intake.untrackedNames.length == 1 ? 'has' : 'have'} no '
                  'per-dose nutrients set, so nothing is counted for '
                  '${intake.untrackedNames.length == 1 ? 'it' : 'them'}.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _NutrientBars(totals: totals),
            ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
  );
}

class _MacroBars extends StatelessWidget {
  final DailyTotals totals;
  final MacroTargets? targets;

  const _MacroBars({required this.totals, required this.targets});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _NutrientBar(
          label: 'Protein',
          value: totals.proteinG,
          target: targets?.proteinG.toDouble(),
          unit: 'g',
          color: AppColors.macroProtein,
          vsGoal: true,
        ),
        _NutrientBar(
          label: 'Carbohydrate',
          value: totals.carbsG,
          target: targets?.carbsG.toDouble(),
          unit: 'g',
          color: AppColors.macroCarbs,
          vsGoal: true,
        ),
        _NutrientBar(
          label: 'Fat',
          value: totals.fatG,
          target: targets?.fatG.toDouble(),
          unit: 'g',
          color: AppColors.macroFat,
          vsGoal: true,
        ),
      ],
    );
  }
}

class _NutrientBars extends StatelessWidget {
  final DailyTotals totals;
  const _NutrientBars({required this.totals});

  /// Resolves a tracked nutrient's total, preferring the dedicated column
  /// where one exists and falling back to the free-form micros map.
  double? _valueFor(NutrientDefinition d) => switch (d.id) {
    'fiber' => totals.fiberG > 0 ? totals.fiberG : totals.nutrient('fiber'),
    'sodium' =>
      totals.sodiumMg > 0 ? totals.sodiumMg : totals.nutrient('sodium'),
    'potassium' =>
      totals.potassiumMg > 0
          ? totals.potassiumMg
          : totals.nutrient('potassium'),
    'cholesterol' =>
      totals.cholesterolMg > 0
          ? totals.cholesterolMg
          : totals.nutrient('cholesterol'),
    _ => totals.nutrient(d.id),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = [
      for (final d in trackedNutrients)
        if ((_valueFor(d) ?? 0) > 0) (d, _valueFor(d)!),
    ];

    if (rows.isEmpty) {
      return Text(
        'None of today\'s foods carry micronutrient data.',
        style: theme.textTheme.bodySmall?.copyWith(color: AppColors.secondary),
      );
    }

    return Column(
      children: [
        for (final (d, value) in rows)
          _NutrientBar(
            label: d.label,
            value: value,
            target: d.dailyTarget,
            unit: d.unit,
            color: AppColors.primary,
          ),
      ],
    );
  }
}

class _NutrientBar extends StatelessWidget {
  final String label;
  final double value;
  final double? target;
  final String unit;
  final Color color;

  /// A daily goal (macros) rather than a reference intake (micronutrients):
  /// goals run green → amber → red only over; a reference intake is not a
  /// budget, so going past it is flagged softly instead.
  final bool vsGoal;

  const _NutrientBar({
    required this.label,
    required this.value,
    required this.target,
    required this.unit,
    required this.color,
    this.vsGoal = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final t = target;
    final pct = t == null || t <= 0 ? null : value / t;
    final over =
        pct != null && HxProgressScale.isOver(value.round(), t!.round());
    final barColor = vsGoal && pct != null
        ? HxProgressScale.colorOf(hx, value: value.round(), goal: t!.round())
        : over
        ? context.hxSwap(Colors.orangeAccent, (hx) => hx.warning)
        : color;
    final difference = t == null ? 0.0 : (t - value).abs();
    final noun = vsGoal ? 'goal' : 'daily reference';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (pct != null)
                Text(
                  '${(pct * 100).round()}% of $noun',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: barColor,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (pct ?? 0).clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: AppColors.surfaceVariant,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_fmt(value)} $unit'
                  '${t == null ? '' : ' of ${_fmt(t)} $unit'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ),
              if (vsGoal && t != null)
                Text(
                  over
                      ? '${_fmt(difference)} $unit over'
                      : '${_fmt(difference)} $unit left',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: over ? hx.danger : AppColors.secondary,
                    fontWeight: over ? FontWeight.w700 : FontWeight.normal,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _fmt(double v) =>
      v >= 100 ? v.round().toString() : v.toStringAsFixed(1);
}
