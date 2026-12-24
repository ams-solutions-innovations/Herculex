import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/decimal_input.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/presentation/widgets/ghost_mode_guard.dart';
import 'package:herculex/features/nutrition/application/goals_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/application/phase_targets_applier.dart';
import 'package:herculex/features/nutrition/application/tdee_providers.dart';
import 'package:herculex/features/nutrition/data/carb_cycle_service.dart';
import 'package:herculex/features/nutrition/domain/carb_cycling.dart';
import 'package:herculex/features/nutrition/domain/diet_phase.dart';
import 'package:herculex/features/nutrition/domain/meal.dart' show dateIso;
import 'package:herculex/features/nutrition/presentation/dialogs/target_start_date_dialog.dart';
import 'package:herculex/features/nutrition/presentation/widgets/tdee_estimate_badge.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/physique/presentation/widgets/restriction_notice.dart';

/// Presentation-only chip/card styling for a [DietPhase]. Kept as a single
/// extension so the quick planner card and its chip buttons can't drift
/// apart on color or icon the way they previously did as two hand-copied
/// switch statements.
extension DietPhaseUi on DietPhase {
  // fixed-colour-start: diet phase data colours, inked where drawn
  Color get uiColor => switch (this) {
    DietPhase.cut => AppColors.macroKcal,
    DietPhase.bulk => const Color(0xFF30D158),
    DietPhase.maingain => const Color(0xFFBF5AF2),
    DietPhase.maintain => const Color(0xFF64D2FF),
    DietPhase.recomp => const Color(0xFFFF9F0A),
  };
  // fixed-colour-end

  IconData get uiIcon => switch (this) {
    DietPhase.cut => Icons.trending_down_rounded,
    DietPhase.bulk => Icons.trending_up_rounded,
    DietPhase.maingain => Icons.auto_awesome_rounded,
    DietPhase.maintain => Icons.balance_rounded,
    DietPhase.recomp => Icons.change_circle_rounded,
  };
}

/// Hub for everything target-related (§5).
class NutritionTargetsView extends ConsumerWidget {
  /// Pre-selects the quick planner's phase, e.g. when arriving from the
  /// Dream Physique "Optional next nutrition phase" card so the chosen
  /// direction isn't silently dropped in favor of the active plan's phase.
  final DietPhase? initialPhase;

  const NutritionTargetsView({super.key, this.initialPhase});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isGhostModeProvider)) {
      return const GhostModeScreen(title: 'Goals & nutrition');
    }
    final hx = context.hx;
    final targets = ref.watch(nutritionTargetsProvider).asData?.value;
    final schedule = ref.watch(activeDietScheduleProvider).asData?.value;

    return HxScreenShell(
      title: 'Goals & nutrition',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
          child: Text(
            'Set your calorie target, pick a nutrition phase quickly and '
            'adjust macros to your lifestyle and training.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: hx.onSurfaceVariant,
              fontSize: 14,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: HxSpace.x5),

        // ── Quick Phase & Calorie Planner ──
        _QuickPhasePlannerSection(initialPhase: initialPhase),

        const SizedBox(height: HxSpace.x6),
        _SectionHeaderTitle('ADVANCED SETTINGS AND SCHEDULES'),
        const SizedBox(height: HxSpace.x3),

        _HubTile(
          icon: Icons.flag_rounded,
          title: 'Daily targets',
          subtitle: targets == null || targets.isEmpty
              ? 'Using targets calculated from your profile'
              : 'Custom targets: ${targets.length}',
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const DailyTargetsView())),
        ),
        const SizedBox(height: HxSpace.x3),
        _HubTile(
          icon: Icons.timeline_rounded,
          title: 'Active schedule',
          subtitle: schedule == null
              ? 'Automatic calorie adjustment is off'
              : schedule.reducePct < 0
              ? 'Bulk · +${(-schedule.reducePct).toStringAsFixed(1)} % '
                    'every ${schedule.intervalDays} days'
              : 'Cut · −${schedule.reducePct.toStringAsFixed(1)} % '
                    'every ${schedule.intervalDays} days',
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const ActiveScheduleView())),
        ),
        const SizedBox(height: HxSpace.x3),
        _HubTile(
          icon: Icons.bakery_dining_rounded,
          title: 'Carb cycling',
          subtitle: 'Hardest workouts get the most carbs',
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const CarbCycleView())),
        ),
      ],
    );
  }
}

class _SectionHeaderTitle extends StatelessWidget {
  final String text;
  const _SectionHeaderTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Text(
      text,
      style: TextStyle(
        color: hx.onSurfaceVariant,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 1,
      ),
    );
  }
}

/// Interactive quick calorie and phase planning section right on the main Targets view.
class _QuickPhasePlannerSection extends ConsumerStatefulWidget {
  final DietPhase? initialPhase;

  const _QuickPhasePlannerSection({this.initialPhase});

  @override
  ConsumerState<_QuickPhasePlannerSection> createState() =>
      _QuickPhasePlannerSectionState();
}

class _QuickPhasePlannerSectionState
    extends ConsumerState<_QuickPhasePlannerSection> {
  late DietPhase _selectedPhase;
  int _selectedPaceIndex = 1;
  bool _initialized = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final activePlan = ref.read(activeDietPlanProvider);
      _selectedPhase = widget.initialPhase ?? activePlan.phase;
      final options = DietPhaseCalculator.paceOptionsFor(_selectedPhase);
      final idx = options.indexWhere(
        (o) =>
            (o.weeklyKg - activePlan.weeklyRateKg).abs() < 0.01 ||
            o.kcalDelta == activePlan.kcalDelta,
      );
      _selectedPaceIndex = (idx >= 0 && idx < options.length)
          ? idx
          : (options.length > 1 ? 1 : 0);
      _initialized = true;
    }
  }

  /// Live-coerced, never captured, so an allowed phase returns once the
  /// profile arrives (PHYS-04).
  DietPhase get _effectivePhase =>
      ref.read(physiqueEditorEligibilityProvider).coerce(_selectedPhase);

  void _onPhaseSelected(DietPhase phase) {
    if (!ref.read(physiqueEditorEligibilityProvider).allows(phase)) {
      return;
    }
    if (_selectedPhase == phase) {
      return;
    }
    setState(() {
      _selectedPhase = phase;
      final options = DietPhaseCalculator.paceOptionsFor(phase);
      _selectedPaceIndex = (options.length > 1) ? 1 : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final profile = ref.watch(profileProvider).asData?.value;
    final baselineKcal = ref.watch(maintenanceKcalProvider) ?? 2500;
    final bwKg = profile?.weightKg;

    final eligibility = ref.watch(physiqueEditorEligibilityProvider);
    final paceOptions = DietPhaseCalculator.paceOptionsFor(_effectivePhase);
    final currentPace =
        (_selectedPaceIndex >= 0 && _selectedPaceIndex < paceOptions.length)
        ? paceOptions[_selectedPaceIndex]
        : paceOptions.first;

    final minTargets = ref.watch(minimumTargetsProvider);
    final minProteinG = minTargets.resolvedMinProteinG(bwKg);
    final minKcal = minTargets.effectiveMinCaloriesKcal;

    // PHYS-04: eligibility clamps the delta for restricted members.
    final targets = DietPhaseCalculator.apply(
      phase: _effectivePhase,
      eligibility: eligibility,
      baselineKcal: baselineKcal,
      bodyweightKg: bwKg,
      calorieDeltaOverride: currentPace.kcalDelta,
      minProteinG: minProteinG,
      minCaloriesKcal: minKcal,
    );

    final phaseColor = context.hxInk(_effectivePhase.uiColor);
    final phaseIcon = _effectivePhase.uiIcon;
    final phaseSubtitle = _effectivePhase.subtitle;

    return Container(
      decoration: context.hxFlat(
        BoxDecoration(
          gradient: LinearGradient(
            colors: [
              phaseColor.withValues(alpha: hx.isDark ? 0.16 : 0.12),
              hx.surfaceContainerLowest,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: phaseColor.withValues(alpha: 0.35),
            width: 1.5,
          ),
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: phaseColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(phaseIcon, color: phaseColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quick calorie and phase plan',
                      style: TextStyle(
                        color: hx.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Baseline: $baselineKcal kcal (TDEE)',
                      style: TextStyle(
                        color: hx.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          RestrictionNoticeList(
            eligibility: eligibility,
            onAddAge: () => context.push(AppRoutes.profile),
          ),
          if (eligibility.isRestricted) const SizedBox(height: 12),
          // ── Phase selector (opens a bottom sheet) ──
          HxPickerPill(
            caption: 'GOAL',
            label: _effectivePhase.label,
            icon: phaseIcon,
            color: phaseColor,
            onTap: () async {
              final picked = await showHxPicker<DietPhase>(
                context,
                title: 'Goal',
                selected: _effectivePhase,
                options: [
                  for (final phase in DietPhase.values)
                    HxPickerOption<DietPhase>(
                      value: phase,
                      label: phase.label,
                      description: phase.subtitle,
                      icon: phase.uiIcon,
                      color: context.hxInk(phase.uiColor),
                      enabled: eligibility.allows(phase),
                    ),
                ],
              );
              if (picked != null) {
                _onPhaseSelected(picked);
              }
            },
          ),

          const SizedBox(height: 10),

          // ── Pace / aggressiveness selector (opens a bottom sheet) ──
          HxPickerPill(
            caption: _effectivePhase == DietPhase.maintain
                ? 'PACE AND INTENSITY'
                : 'WEEKLY PACE / AGGRESSIVENESS',
            label: currentPace.label,
            icon: Icons.speed_rounded,
            color: phaseColor,
            onTap: () async {
              final picked = await showHxPicker<int>(
                context,
                title: 'Weekly pace',
                selected: _selectedPaceIndex,
                options: [
                  for (int i = 0; i < paceOptions.length; i++)
                    HxPickerOption<int>(
                      value: i,
                      label: paceOptions[i].label,
                      description: paceOptions[i].description,
                      color: phaseColor,
                    ),
                ],
              );
              if (picked != null) {
                setState(() => _selectedPaceIndex = picked);
              }
            },
          ),

          const SizedBox(height: 6),
          Text(
            currentPace.description,
            style: TextStyle(
              color: hx.onSurfaceVariant,
              fontSize: 12,
              height: 1.3,
            ),
          ),

          const SizedBox(height: 16),

          // ── Live Calculated Target & Macros Card ──
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: hx.surfaceContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: hx.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${targets.kcal} kcal',
                          style: TextStyle(
                            color: hx.onSurface,
                            fontWeight: FontWeight.w900,
                            fontSize: 24,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          'Daily target intake',
                          style: TextStyle(
                            color: hx.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: phaseColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: phaseColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        targets.deltaKcal == 0
                            ? 'TDEE maintenance'
                            : '${targets.deltaKcal > 0 ? '+' : ''}${targets.deltaKcal} kcal / day',
                        style: TextStyle(
                          color: phaseColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: hx.outlineVariant.withValues(alpha: 0.3),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MacroStatBox(
                        label: 'Protein',
                        value: '${targets.proteinG}g',
                        subtext: bwKg != null
                            ? '${(targets.proteinG / bwKg).toStringAsFixed(1)} g/kg'
                            : '${((targets.proteinG * 4 / targets.kcal) * 100).round()}%',
                        color: AppColors.macroProtein,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MacroStatBox(
                        label: 'Carbs',
                        value: '${targets.carbsG}g',
                        subtext:
                            '${((targets.carbsG * 4 / targets.kcal) * 100).round()}%',
                        color: AppColors.macroCarbs,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MacroStatBox(
                        label: 'Fat',
                        value: '${targets.fatG}g',
                        subtext:
                            '${((targets.fatG * 9 / targets.kcal) * 100).round()}%',
                        color: AppColors.macroFat,
                      ),
                    ),
                  ],
                ),
                if (minTargets.enabled &&
                    (minProteinG != null || minKcal != null)) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (minProteinG != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.macroProtein.withValues(
                              alpha: 0.15,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.macroProtein.withValues(
                                alpha: 0.3,
                              ),
                            ),
                          ),
                          child: Text(
                            'Min. protein: ${minProteinG} g',
                            style: TextStyle(
                              color: context.hxInk(
                                AppColors.macroProtein,
                                tint: 0.15,
                              ),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      if (minKcal != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.macroKcal.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.macroKcal.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            'Min. calories: $minKcal kcal',
                            style: TextStyle(
                              color: context.hxInk(
                                AppColors.macroKcal,
                                tint: 0.15,
                              ),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),
          Text(
            phaseSubtitle,
            style: TextStyle(
              color: hx.onSurfaceVariant,
              fontSize: 12,
              height: 1.35,
            ),
          ),

          const SizedBox(height: 16),

          // ── Minimum Targets & Floor Limits ──
          _MinimumTargetsSection(bwKg: bwKg),

          const SizedBox(height: 16),

          // ── Save / Apply Button ──
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: phaseColor,
                foregroundColor: context.hxSwap(
                  Colors.white,
                  (hx) => hx.onPrimary,
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: _saving
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.hxSwap(
                          Colors.white,
                          (hx) => hx.onPrimary,
                        ),
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded, size: 20),
              label: Text(
                _saving
                    ? 'Saving …'
                    : 'Apply: ${_effectivePhase.label} (${targets.kcal} kcal)',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      final start = await chooseTargetStartDate(
                        context,
                        now: ref.read(clockProvider).now(),
                      );
                      if (!mounted) {
                        return;
                      }
                      if (start == null) {
                        setState(() => _saving = false);
                        return;
                      }
                      try {
                        await ref
                            .read(phaseTargetsApplierProvider)
                            .apply(
                              phase: _effectivePhase,
                              pace: currentPace,
                              targets: targets,
                              effectiveFrom: start,
                            );
                        if (!mounted) {
                          return;
                        }
                        AppNotice.showWith(
                          ref,
                          '${_effectivePhase.label} • ${targets.kcal} kcal',
                          title: 'Targets updated',
                        );
                      } on Object {
                        if (context.mounted) {
                          AppNotice.show(
                            context,
                            'Could not save your goals. Please try again.',
                            kind: AppNoticeKind.error,
                          );
                        }
                      } finally {
                        if (mounted) {
                          setState(() => _saving = false);
                        }
                      }
                    },
            ),
          ),
        ],
      ),
    );
  }
}

class _MacroStatBox extends StatelessWidget {
  final String label;
  final String value;
  final String subtext;
  final Color color;

  const _MacroStatBox({
    required this.label,
    required this.value,
    required this.subtext,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: context.hxInk(color, tint: 0.12),
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: hx.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            subtext,
            style: TextStyle(
              color: context.hxInk(color, tint: 0.12),
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// One polished entry tile on the Targets & Dieting hub.
class _HubTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      decoration: BoxDecoration(
        color: hx.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: hx.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: hx.primary, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: hx.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: hx.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: hx.onSurfaceVariant.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Daily Targets screen ────────────────────────────────────────────────────

class DailyTargetsView extends ConsumerWidget {
  const DailyTargetsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final targets = ref.watch(visibleNutritionTargetsProvider);

    return HxScreenShell(
      title: 'Daily targets',
      pinnedBottom: SizedBox(
        width: double.infinity,
        child: PremiumButton(
          text: 'ADD / EDIT TARGET',
          isPrimary: true,
          icon: Icons.add_rounded,
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const TargetEditorView())),
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
          child: Text(
            'The most specific target wins: date > weekday > training/rest > general.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: hx.onSurfaceVariant,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: HxSpace.x4),
        targets.when(
          data: (rows) => rows.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: hx.surfaceContainer,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: hx.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.flag_outlined,
                        size: 40,
                        color: hx.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No custom targets yet',
                        style: TextStyle(
                          color: hx.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Baseline calories and macros calculated from your profile currently apply.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: hx.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final t in rows)
                      _TargetCard(
                        target: t,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => TargetEditorView(initialTarget: t),
                          ),
                        ),
                        onDelete: () async {
                          final repo = ref.read(nutritionRepositoryProvider);
                          await repo.deleteTarget(t.id);
                          if (context.mounted) {
                            AppNotice.show(
                              context,
                              'Target "${t.label}" deleted',
                              actionLabel: 'Undo',
                              onAction: () {
                                repo.upsertTarget(
                                  label: t.label,
                                  appliesTo: t.appliesTo,
                                  kcal: t.kcal,
                                  proteinG: t.proteinG,
                                  carbsG: t.carbsG,
                                  fatG: t.fatG,
                                  fiberG: t.fiberG,
                                  effectiveFrom: DateTime.parse(
                                    t.effectiveFromDateIso,
                                  ),
                                );
                              },
                            );
                          }
                        },
                      ),
                  ],
                ),
          loading: () => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Center(child: HxLoadError(e)),
        ),
      ],
    );
  }
}

class _TargetCard extends StatelessWidget {
  final NutritionTargetData target;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _TargetCard({
    required this.target,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: hx.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: hx.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.flag_rounded,
                        color: hx.primary,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        target.effectiveFromDateIso == '0001-01-01'
                            ? target.label
                            : '${target.label} · from ${target.effectiveFromDateIso}',
                        style: TextStyle(
                          color: hx.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Text(
                      '${target.kcal} kcal',
                      style: TextStyle(
                        color: hx.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: hx.onSurfaceVariant,
                      ),
                      onPressed: onDelete,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _MacroBadge(
                      label: 'P',
                      grams: target.proteinG,
                      color: AppColors.macroProtein,
                    ),
                    _MacroBadge(
                      label: 'C',
                      grams: target.carbsG,
                      color: AppColors.macroCarbs,
                    ),
                    _MacroBadge(
                      label: 'F',
                      grams: target.fatG,
                      color: AppColors.macroFat,
                    ),
                    if (target.fiberG != null && target.fiberG! > 0)
                      _MacroBadge(
                        label: 'Fiber',
                        grams: target.fiberG!,
                        color: hx.tertiary,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MacroBadge extends StatelessWidget {
  final String label;
  final int grams;
  final Color color;

  const _MacroBadge({
    required this.label,
    required this.grams,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              color: context.hxInk(color, tint: 0.15),
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          Text(
            '${grams}g',
            style: TextStyle(
              color: context.hxInk(color, tint: 0.15),
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Active Schedule screen ──────────────────────────────────────────────────

class ActiveScheduleView extends ConsumerWidget {
  const ActiveScheduleView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final schedule = ref.watch(activeDietScheduleProvider);

    return HxScreenShell(
      title: 'Active schedule',
      pinnedBottom: Row(
        children: [
          Expanded(
            child: PremiumButton(
              text: 'START CUT',
              isPrimary: false,
              icon: Icons.trending_down_rounded,
              onTap: () => _showCutBulkSheet(context, ref, isBulk: false),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: PremiumButton(
              text: 'START BULK',
              isPrimary: true,
              icon: Icons.trending_up_rounded,
              onTap: () => _showCutBulkSheet(context, ref, isBulk: true),
            ),
          ),
        ],
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
          child: Text(
            'A schedule automatically raises or lowers calories at fixed '
            'intervals so you do not have to re-enter targets.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: hx.onSurfaceVariant,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: HxSpace.x4),
        schedule.when(
          data: (s) {
            if (s == null) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: hx.surfaceContainer,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: hx.outlineVariant.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.timeline_rounded,
                      size: 40,
                      color: hx.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No active schedule',
                      style: TextStyle(
                        color: hx.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Automatic gradual calorie adjustment: start a cut or bulk cycle below.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: hx.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              );
            }
            final isBulk = s.reducePct < 0;
            final color = isBulk
                ? context.hxSwap(const Color(0xFF30D158), (hx) => hx.success)
                : hx.primary;
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: hx.surfaceContainer,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isBulk
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          color: context.hxInk(color, tint: 0.15),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isBulk ? 'Active bulk' : 'Active cut',
                              style: TextStyle(
                                color: hx.onSurface,
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isBulk
                                  ? '+${(-s.reducePct).toStringAsFixed(1)} % every ${s.intervalDays} days'
                                  : '−${s.reducePct.toStringAsFixed(1)} % every ${s.intervalDays} days',
                              style: TextStyle(
                                color: context.hxInk(color),
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Divider(color: hx.outlineVariant.withValues(alpha: 0.3)),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Started ${s.startDateIso}',
                        style: TextStyle(
                          color: hx.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.stop_circle_outlined, size: 18),
                        label: const Text('Stop'),
                        style: TextButton.styleFrom(foregroundColor: hx.danger),
                        onPressed: () => ref
                            .read(nutritionRepositoryProvider)
                            .stopDietSchedules(),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
          loading: () => const SizedBox.shrink(),
          error: (e, _) => Center(child: HxLoadError(e)),
        ),
      ],
    );
  }

  Future<void> _showCutBulkSheet(
    BuildContext context,
    WidgetRef ref, {
    required bool isBulk,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CutBulkSheet(ref: ref, isBulk: isBulk),
    );
  }
}

// ── Carb Cycle screen ───────────────────────────────────────────────────────

class CarbCycleView extends ConsumerWidget {
  const CarbCycleView({super.key});

  static DateTime _mondayOf(DateTime d) {
    final local = DateTime(d.year, d.month, d.day);
    return local.addDays(-(local.weekday - DateTime.monday));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final today = DateTime.now();
    final carbCycle = ref.watch(
      generatedCarbCycleProvider(DateTime(today.year, today.month, today.day)),
    );

    return HxScreenShell(
      title: 'Carb cycling',
      pinnedBottom: SizedBox(
        width: double.infinity,
        child: PremiumButton(
          text: 'SAVE WEEKLY PLAN',
          isPrimary: true,
          icon: Icons.auto_awesome_rounded,
          onTap: () async {
            final levels = carbCycle.asData?.value;
            if (levels == null) {
              return;
            }
            await ref
                .read(nutritionRepositoryProvider)
                .saveCarbCyclePlan(
                  weekStart: _mondayOf(today),
                  dayLevelsJson: CarbCycleService.encodeLevels(levels),
                );
            if (context.mounted) {
              AppNotice.showWith(
                ref,
                'Carb cycling saved',
                title: 'Weekly plan is ready',
              );
            }
          },
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: HxSpace.x2),
          child: Text(
            'Generated from your training: the hardest days get the most carbs for better performance.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: hx.onSurfaceVariant,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: HxSpace.x5),
        carbCycle.when(
          data: (levels) => _CarbCycleRow(levels: levels),
          loading: () => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Center(child: HxLoadError(e)),
        ),
      ],
    );
  }
}

// ── Add / Edit Target screen ───────────────────────────────────────────────

/// Which macro input mode the user is working in.
enum _MacroMode { grams, percent, perLb }

/// Full-screen target editor (§5).
class TargetEditorView extends ConsumerStatefulWidget {
  final NutritionTargetData? initialTarget;

  const TargetEditorView({super.key, this.initialTarget});

  @override
  ConsumerState<TargetEditorView> createState() => _TargetEditorViewState();
}

class _TargetEditorViewState extends ConsumerState<TargetEditorView> {
  bool _saving = false;
  String _scope = 'global';
  int? _weekday;
  _MacroMode _mode = _MacroMode.grams;

  /// The dieting phase the entered numbers represent (§5).
  DietPhase _phase = DietPhase.maintain;

  /// Maintenance calories the phase adjustment is derived from.
  final _maintenanceKcal = TextEditingController();

  final _kcal = TextEditingController();
  final _protein = TextEditingController();
  final _carbs = TextEditingController();
  final _fat = TextEditingController();
  final _fiber = TextEditingController();
  // % mode
  final _proteinPct = TextEditingController(text: '30');
  final _carbsPct = TextEditingController(text: '40');
  final _fatPct = TextEditingController(text: '30');
  // g/lb mode
  final _proteinPerLb = TextEditingController(text: '1.0');

  @override
  void initState() {
    super.initState();
    final baseline = ref.read(baselineTargetsProvider);
    final maintenance = ref.read(maintenanceKcalProvider);

    if (widget.initialTarget != null) {
      final t = widget.initialTarget!;
      if (t.appliesTo.startsWith('weekday:')) {
        _scope = 'weekday';
        _weekday = int.tryParse(t.appliesTo.split(':').last) ?? 1;
      } else {
        _scope = t.appliesTo;
      }
      _kcal.text = t.kcal.toString();
      _protein.text = t.proteinG.toString();
      _carbs.text = t.carbsG.toString();
      _fat.text = t.fatG.toString();
      if (t.fiberG != null && t.fiberG! > 0) {
        _fiber.text = t.fiberG.toString();
      }
      _maintenanceKcal.text = (maintenance ?? baseline?.kcal ?? t.kcal)
          .toString();
    } else {
      final today = dateIso(ref.read(clockProvider).now());
      final stored =
          ref
              .read(nutritionTargetsProvider)
              .valueOrNull
              ?.where(
                (t) =>
                    t.appliesTo == 'global' &&
                    t.effectiveFromDateIso.compareTo(today) <= 0,
              )
              .toList()
            ?..sort(
              (a, b) =>
                  b.effectiveFromDateIso.compareTo(a.effectiveFromDateIso),
            );
      final saved = stored == null || stored.isEmpty ? null : stored.first;
      if (saved != null) {
        _maintenanceKcal.text = (maintenance ?? saved.kcal).toString();
        _kcal.text = saved.kcal.toString();
        _protein.text = saved.proteinG.toString();
        _carbs.text = saved.carbsG.toString();
        _fat.text = saved.fatG.toString();
        if (saved.fiberG != null) {
          _fiber.text = saved.fiberG.toString();
        }
      } else if (baseline != null) {
        _maintenanceKcal.text = (maintenance ?? baseline.kcal).toString();
        _kcal.text = baseline.kcal.toString();
        _protein.text = baseline.proteinG.toString();
        _carbs.text = baseline.carbsG.toString();
        _fat.text = baseline.fatG.toString();
      }
    }
  }

  @override
  void dispose() {
    for (final c in [
      _maintenanceKcal,
      _kcal,
      _protein,
      _carbs,
      _fat,
      _fiber,
      _proteinPct,
      _carbsPct,
      _fatPct,
      _proteinPerLb,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // Returns bodyweight in kg from profile, or null.
  double? get _bodyweightKg =>
      ref.read(profileProvider).asData?.value?.weightKg;

  /// Recomputes every field from the maintenance figure for [_phase] (§5).
  void _applyPhase(DietPhase phase) {
    final eligibility = ref.read(physiqueEditorEligibilityProvider);
    if (!eligibility.allows(phase)) {
      return;
    }
    final baseline = int.tryParse(_maintenanceKcal.text.trim());
    setState(() {
      _phase = phase;
      if (baseline == null || baseline <= 0) {
        return;
      }
      final t = DietPhaseCalculator.apply(
        phase: phase,
        eligibility: eligibility,
        baselineKcal: baseline,
        bodyweightKg: _bodyweightKg,
      );
      _mode = _MacroMode.grams;
      _kcal.text = t.kcal.toString();
      _protein.text = t.proteinG.toString();
      _carbs.text = t.carbsG.toString();
      _fat.text = t.fatG.toString();
    });
  }

  // Converts current mode inputs into final gram values. Returns null if inputs incomplete.
  ({int kcal, int protein, int carbs, int fat})? _resolve() {
    final kcal = int.tryParse(_kcal.text);
    if (kcal == null || kcal <= 0) {
      return null;
    }

    if (_mode == _MacroMode.grams) {
      final p = int.tryParse(_protein.text);
      final c = int.tryParse(_carbs.text);
      final f = int.tryParse(_fat.text);
      if (p == null || c == null || f == null) {
        return null;
      }
      return (kcal: kcal, protein: p, carbs: c, fat: f);
    }

    if (_mode == _MacroMode.percent) {
      final pp = parseDecimal(_proteinPct.text) ?? 0;
      final cp = parseDecimal(_carbsPct.text) ?? 0;
      final fp = parseDecimal(_fatPct.text) ?? 0;
      if ((pp + cp + fp - 100).abs() > 1) {
        return null;
      }
      final p = (kcal * pp / 100 / 4).round();
      final c = (kcal * cp / 100 / 4).round();
      final f = (kcal * fp / 100 / 9).round();
      return (kcal: kcal, protein: p, carbs: c, fat: f);
    }

    // _MacroMode.perLb
    final bwKg = _bodyweightKg;
    if (bwKg == null) {
      return null;
    }
    final bwLb = bwKg * 2.20462;
    final gPerLb = parseDecimal(_proteinPerLb.text) ?? 1.0;
    final p = (bwLb * gPerLb).round();
    // Remaining kcal split 55% carbs / rest fat.
    final remainingKcal = kcal - p * 4;
    if (remainingKcal < 0) {
      return null;
    }
    final c = (remainingKcal * 0.55 / 4).round();
    final f = ((remainingKcal - c * 4) / 9).round().clamp(0, 9999).toInt();
    return (kcal: kcal, protein: p, carbs: c, fat: f);
  }

  double get _pctSum =>
      (parseDecimal(_proteinPct.text) ?? 0) +
      (parseDecimal(_carbsPct.text) ?? 0) +
      (parseDecimal(_fatPct.text) ?? 0);

  String get _scopeKey {
    if (_scope == 'weekday' && _weekday != null) {
      return 'weekday:$_weekday';
    }
    return _scope;
  }

  String get _scopeLabel {
    if (_scope == 'global') {
      return 'General';
    }
    if (_scope == 'training_day') {
      return 'Training day';
    }
    if (_scope == 'rest_day') {
      return 'Rest day';
    }
    if (_scope == 'weekday' && _weekday != null) {
      const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return names[(_weekday! - 1).clamp(0, 6)];
    }
    return _scope;
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final resolved = _resolve();
    if (resolved == null) {
      String msg = 'Fill in calories and all macro fields.';
      if (_mode == _MacroMode.percent && (_pctSum - 100).abs() > 1) {
        msg =
            'Macro percentages must add up to 100 % (currently ${_pctSum.round()} %).';
      } else if (_mode == _MacroMode.perLb && _bodyweightKg == null) {
        msg = 'Add your body weight in your profile first.';
      }
      AppNotice.show(context, msg, kind: AppNoticeKind.info);
      return;
    }
    setState(() => _saving = true);
    try {
      final start = await chooseTargetStartDate(
        context,
        now: ref.read(clockProvider).now(),
      );
      if (start == null || !mounted) {
        return;
      }
      await ref
          .read(nutritionRepositoryProvider)
          .upsertTarget(
            label: _scopeLabel,
            appliesTo: _scopeKey,
            kcal: resolved.kcal,
            proteinG: resolved.protein,
            carbsG: resolved.carbs,
            fatG: resolved.fat,
            fiberG: int.tryParse(_fiber.text),
            effectiveFrom: start,
          );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on Object {
      if (mounted) {
        AppNotice.show(
          context,
          'Could not save your goals. Please try again.',
          kind: AppNoticeKind.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final eligibility = ref.watch(physiqueEditorEligibilityProvider);
    final bwKg = _bodyweightKg;
    final bwLb = bwKg != null ? bwKg * 2.20462 : null;

    final kcalVal = int.tryParse(_kcal.text) ?? 0;
    final resolved = kcalVal > 0 ? _resolve() : null;

    return HxScreenShell(
      title: widget.initialTarget != null ? 'Edit target' : 'Add target',
      pinnedBottom: SizedBox(
        width: double.infinity,
        child: PremiumButton(
          text: _phase.saveLabel.toUpperCase(),
          isPrimary: true,
          icon: Icons.check_circle_outline_rounded,
          onTap: _save,
        ),
      ),
      children: [
        Center(
          child: Text(
            'Saving for the same scope replaces the existing target for that scope.',
            textAlign: TextAlign.center,
            style: TextStyle(color: hx.onSurfaceVariant, fontSize: 13),
          ),
        ),
        const SizedBox(height: HxSpace.x5),

        // ── Dieting phase (§5) ──
        _SectionTitle('NUTRITION PHASE'),
        const SizedBox(height: HxSpace.x2),
        RestrictionNoticeList(
          eligibility: eligibility,
          onAddAge: () => context.push(AppRoutes.profile),
        ),
        if (eligibility.isRestricted) const SizedBox(height: HxSpace.x3),
        Wrap(
          spacing: 8,
          children: [
            for (final phase in DietPhase.values)
              ChoiceChip(
                label: Text(phase.label),
                selected: _phase == phase,
                onSelected: eligibility.allows(phase)
                    ? (_) => _applyPhase(phase)
                    : null,
              ),
          ],
        ),
        const SizedBox(height: HxSpace.x3),
        _NumField(
          controller: _maintenanceKcal,
          label: 'Maintenance calories',
          suffix: 'kcal',
          onChanged: (_) => _applyPhase(_phase),
        ),
        const SizedBox(height: HxSpace.x2),
        const TdeeEstimateBadge(),
        const SizedBox(height: HxSpace.x2),
        Text(
          _phase.subtitle,
          style: TextStyle(color: hx.onSurfaceVariant, fontSize: 12),
        ),

        const SizedBox(height: HxSpace.x6),

        // ── Scope ──
        _SectionTitle('APPLIES TO'),
        const SizedBox(height: HxSpace.x2),
        Wrap(
          spacing: 8,
          children: [
            for (final entry in {
              'global': 'General (every day)',
              'training_day': 'Training day',
              'rest_day': 'Rest day',
              'weekday': 'Specific weekday',
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: _scope == entry.key,
                onSelected: (_) => setState(() {
                  _scope = entry.key;
                  _weekday ??= 1;
                }),
              ),
          ],
        ),
        if (_scope == 'weekday') ...[
          const SizedBox(height: HxSpace.x3),
          Text(
            'CHOOSE DAY',
            style: TextStyle(
              color: hx.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: HxSpace.x2),
          Wrap(
            spacing: 6,
            children: [
              for (var i = 1; i <= 7; i++)
                ChoiceChip(
                  label: Text(
                    ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][i - 1],
                  ),
                  selected: _weekday == i,
                  onSelected: (_) => setState(() => _weekday = i),
                ),
            ],
          ),
        ],

        const SizedBox(height: HxSpace.x6),

        // ── Calories ──
        _SectionTitle('CALORIES'),
        const SizedBox(height: HxSpace.x2),
        _NumField(
          controller: _kcal,
          label: 'Daily target calories',
          suffix: 'kcal',
          onChanged: (_) => setState(() {}),
        ),

        const SizedBox(height: HxSpace.x6),

        // ── Macro input mode ──
        _SectionTitle('MACRO INPUT MODE'),
        const SizedBox(height: HxSpace.x2),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Grams'),
              selected: _mode == _MacroMode.grams,
              onSelected: (_) => setState(() => _mode = _MacroMode.grams),
            ),
            ChoiceChip(
              label: const Text('% of calories'),
              selected: _mode == _MacroMode.percent,
              onSelected: (_) => setState(() => _mode = _MacroMode.percent),
            ),
            ChoiceChip(
              label: const Text('g / lb body weight'),
              selected: _mode == _MacroMode.perLb,
              onSelected: (_) => setState(() => _mode = _MacroMode.perLb),
            ),
          ],
        ),

        const SizedBox(height: HxSpace.x4),

        // ── Mode-specific inputs ──
        if (_mode == _MacroMode.grams) ...[
          Row(
            children: [
              Expanded(
                child: _NumField(
                  controller: _protein,
                  label: 'Protein',
                  suffix: 'g',
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumField(
                  controller: _carbs,
                  label: 'OH',
                  suffix: 'g',
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _NumField(
                  controller: _fat,
                  label: 'Fat',
                  suffix: 'g',
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumField(
                  controller: _fiber,
                  label: 'Fiber (optional)',
                  suffix: 'g',
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          if (int.tryParse(_protein.text) != null &&
              int.tryParse(_carbs.text) != null &&
              int.tryParse(_fat.text) != null) ...[
            const SizedBox(height: 8),
            _MacroKcalSummary(
              proteinG: int.tryParse(_protein.text) ?? 0,
              carbsG: int.tryParse(_carbs.text) ?? 0,
              fatG: int.tryParse(_fat.text) ?? 0,
              targetKcal: int.tryParse(_kcal.text) ?? 0,
            ),
          ],
        ],

        if (_mode == _MacroMode.percent) ...[
          Text(
            'Set the share of total calories for each macro. Must add up to 100 %.',
            style: TextStyle(color: hx.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _NumField(
                  controller: _proteinPct,
                  label: 'Protein',
                  suffix: '%',
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumField(
                  controller: _carbsPct,
                  label: 'OH',
                  suffix: '%',
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumField(
                  controller: _fatPct,
                  label: 'Fat',
                  suffix: '%',
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                'Total: ${_pctSum.round()} %',
                style: TextStyle(
                  color: (_pctSum - 100).abs() <= 1
                      ? context.hxSwap(
                          const Color(0xFF30D158),
                          (hx) => hx.success,
                        )
                      : hx.danger,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 150,
                child: _NumField(
                  controller: _fiber,
                  label: 'Fiber (optional)',
                  suffix: 'g',
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
        ],

        if (_mode == _MacroMode.perLb) ...[
          if (bwLb != null)
            Text(
              'Your body weight: ${bwLb.toStringAsFixed(1)} lb (${bwKg!.toStringAsFixed(1)} kg)',
              style: TextStyle(color: hx.onSurfaceVariant, fontSize: 13),
            )
          else
            Text(
              'Add your body weight in your profile to use this mode.',
              style: TextStyle(color: hx.danger, fontSize: 13),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _NumField(
                  controller: _proteinPerLb,
                  label: 'Protein',
                  suffix: 'g/lb',
                  hint: '1.0',
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumField(
                  controller: _fiber,
                  label: 'Fiber (optional)',
                  suffix: 'g',
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          if (bwLb != null) ...[
            const SizedBox(height: 6),
            Text(
              'Suggestion: 1.0 g/lb = ${(bwLb * 1.0).round()} g protein',
              style: TextStyle(color: hx.onSurfaceVariant, fontSize: 12),
            ),
          ],
          Text(
            'Remaining calories are split: 55 % carbs / 45 % fat.',
            style: TextStyle(color: hx.onSurfaceVariant, fontSize: 12),
          ),
        ],

        // ── Live preview ──
        if (resolved != null && _mode != _MacroMode.grams) ...[
          const SizedBox(height: HxSpace.x4),
          _LivePreviewCard(resolved: resolved),
        ],

        const SizedBox(height: HxSpace.x6),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Text(
      text,
      style: TextStyle(
        color: hx.onSurfaceVariant,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 1,
      ),
    );
  }
}

class _MacroKcalSummary extends StatelessWidget {
  final int proteinG;
  final int carbsG;
  final int fatG;
  final int targetKcal;

  const _MacroKcalSummary({
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.targetKcal,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final totalMacroKcal = (proteinG * 4) + (carbsG * 4) + (fatG * 9);
    final diff = totalMacroKcal - targetKcal;
    final isMatch = targetKcal > 0 && diff.abs() <= 15;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isMatch
            ? context
                  .hxSwap(const Color(0xFF30D158), (hx) => hx.success)
                  .withValues(alpha: 0.1)
            : hx.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            isMatch
                ? Icons.check_circle_outline_rounded
                : Icons.info_outline_rounded,
            size: 16,
            color: isMatch
                ? context.hxSwap(const Color(0xFF30D158), (hx) => hx.success)
                : hx.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Macro total: $totalMacroKcal kcal ${targetKcal > 0 ? '(target: $targetKcal kcal · ${diff >= 0 ? '+' : ''}$diff)' : ''}',
              style: TextStyle(
                color: isMatch
                    ? context.hxSwap(
                        const Color(0xFF30D158),
                        (hx) => hx.success,
                      )
                    : hx.onSurfaceVariant,
                fontSize: 12,
                fontWeight: isMatch ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LivePreviewCard extends StatelessWidget {
  final ({int kcal, int protein, int carbs, int fat}) resolved;

  const _LivePreviewCard({required this.resolved});

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: hx.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: hx.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _PreviewItem(
            label: 'Protein',
            value: '${resolved.protein}g',
            color: AppColors.macroProtein,
          ),
          _PreviewItem(
            label: 'OH',
            value: '${resolved.carbs}g',
            color: AppColors.macroCarbs,
          ),
          _PreviewItem(
            label: 'Fat',
            value: '${resolved.fat}g',
            color: AppColors.macroFat,
          ),
          _PreviewItem(
            label: 'Calories',
            value: '${resolved.kcal} kcal',
            color: hx.primary,
          ),
        ],
      ),
    );
  }
}

class _PreviewItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _PreviewItem({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: context.hxInk(color),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(color: hx.onSurfaceVariant, fontSize: 11)),
      ],
    );
  }
}

// ── Cut / Bulk schedule sheet ──────────────────────────────────────────────

class _CutBulkSheet extends StatefulWidget {
  final WidgetRef ref;
  final bool isBulk;
  const _CutBulkSheet({required this.ref, required this.isBulk});

  @override
  State<_CutBulkSheet> createState() => _CutBulkSheetState();
}

class _CutBulkSheetState extends State<_CutBulkSheet> {
  final _pct = TextEditingController();
  final _interval = TextEditingController();

  @override
  void initState() {
    super.initState();
    _pct.text = widget.isBulk ? '3' : '5';
    _interval.text = '14';
  }

  @override
  void dispose() {
    _pct.dispose();
    _interval.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final pct = parseDecimal(_pct.text);
    final interval = int.tryParse(_interval.text);
    if (pct == null || interval == null || pct <= 0 || interval <= 0) {
      AppNotice.show(
        context,
        'Enter valid positive numbers',
        kind: AppNoticeKind.info,
      );
      return;
    }
    final effectivePct = widget.isBulk ? -pct : pct;
    await widget.ref
        .read(nutritionRepositoryProvider)
        .startDietSchedule(
          startDate: DateTime.now(),
          reducePct: effectivePct,
          intervalDays: interval,
        );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final mq = MediaQuery.of(context);
    final color = widget.isBulk
        ? context.hxSwap(const Color(0xFF30D158), (hx) => hx.success)
        : hx.primary;
    final title = widget.isBulk ? 'Start bulk' : 'Start cut';
    final verb = widget.isBulk ? 'Increase' : 'Decrease';

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        decoration: BoxDecoration(
          color: hx.surfaceContainer,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: hx.outlineVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    widget.isBulk
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                    color: context.hxInk(color),
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: TextStyle(
                      color: hx.onSurface,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                widget.isBulk
                    ? 'Calories increase by the set % every interval. Protein stays the same; the surplus goes to carbs and fat.'
                    : 'Calories decrease by the set % every interval. Protein stays the same; the deficit comes from carbs and fat.',
                style: TextStyle(color: hx.onSurfaceVariant, fontSize: 13),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _NumField(
                      controller: _pct,
                      label: '$verb by (%)',
                      suffix: '%',
                      hint: widget.isBulk ? '3' : '5',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _NumField(
                      controller: _interval,
                      label: 'Every (days)',
                      suffix: 'dni',
                      hint: '14',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: PremiumButton(
                  text: title.toUpperCase(),
                  isPrimary: true,
                  onTap: _start,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Shared widgets ──────────────────────────────────────────────────────────

class _NumField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? suffix;
  final ValueChanged<String>? onChanged;

  const _NumField({
    required this.controller,
    required this.label,
    this.hint,
    this.suffix,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
      style: TextStyle(
        color: hx.onSurface,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: hx.onSurfaceVariant, fontSize: 13),
        hintText: hint,
        hintStyle: TextStyle(color: hx.onSurfaceVariant.withValues(alpha: 0.5)),
        suffixText: suffix,
        suffixStyle: TextStyle(
          color: hx.primary,
          fontWeight: FontWeight.bold,
          fontSize: 13,
        ),
        filled: true,
        fillColor: hx.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: hx.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: hx.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: hx.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
      ),
    );
  }
}

class _CarbCycleRow extends StatelessWidget {
  final List<CarbLevel> levels;
  const _CarbCycleRow({required this.levels});

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hx.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < levels.length && i < 7; i++)
            Expanded(
              child: Column(
                children: [
                  Text(
                    days[i],
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: hx.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 48,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: context
                          .hxInk(_color(levels[i]))
                          .withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: context
                            .hxInk(_color(levels[i]))
                            .withValues(alpha: 0.6),
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          levels[i].label[0],
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: context.hxInk(_color(levels[i])),
                          ),
                        ),
                        Text(
                          levels[i].label,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w500,
                            color: context.hxInk(_color(levels[i])),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // fixed-colour-start: carb level data colours, inked where drawn
  Color _color(CarbLevel l) => switch (l) {
    CarbLevel.high => const Color(0xFF30D158),
    CarbLevel.medium => const Color(0xFFFF9F0A),
    CarbLevel.low => const Color(0xFFFF453A),
  };
  // fixed-colour-end
}

class _MinimumTargetsSection extends ConsumerStatefulWidget {
  final double? bwKg;
  const _MinimumTargetsSection({required this.bwKg});

  @override
  ConsumerState<_MinimumTargetsSection> createState() =>
      __MinimumTargetsSectionState();
}

class __MinimumTargetsSectionState
    extends ConsumerState<_MinimumTargetsSection> {
  late TextEditingController _kcalController;
  late TextEditingController _customGramsController;

  @override
  void initState() {
    super.initState();
    final state = ref.read(minimumTargetsProvider);
    _kcalController = TextEditingController(
      text: state.minCaloriesKcal?.toString() ?? '',
    );
    _customGramsController = TextEditingController(
      text: state.proteinValue.toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _kcalController.dispose();
    _customGramsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final minTargets = ref.watch(minimumTargetsProvider);
    final notifier = ref.read(minimumTargetsProvider.notifier);
    final bwKg = widget.bwKg;
    final bwLb = bwKg != null ? bwKg * 2.20462 : null;
    final resolvedMinP = minTargets.resolvedMinProteinG(bwKg);

    return Container(
      decoration: BoxDecoration(
        color: hx.surfaceContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: minTargets.enabled
              ? hx.primary.withValues(alpha: 0.4)
              : hx.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: false,
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 4,
            ),
            title: Row(
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 20,
                  color: minTargets.enabled ? hx.primary : hx.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Minimum targets (protein and calories)',
                        style: TextStyle(
                          color: hx.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      if (minTargets.enabled && resolvedMinP != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Min. protein: ${resolvedMinP} g'
                          '${minTargets.minCaloriesKcal != null ? ' • Min. ${minTargets.minCaloriesKcal} kcal' : ''}',
                          style: TextStyle(
                            color: hx.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ] else if (!minTargets.enabled) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Set a lower limit for protein and calories',
                          style: TextStyle(
                            color: hx.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Switch(
                  value: minTargets.enabled,
                  onChanged: (val) => notifier.setEnabled(val),
                ),
              ],
            ),
            children: [
              if (minTargets.enabled)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Divider(color: hx.outlineVariant.withValues(alpha: 0.2)),
                      const SizedBox(height: 8),

                      // ── Minimum Protein Presets & Formulas ──
                      Text(
                        'MINIMUM PROTEIN (FORMULA)',
                        style: TextStyle(
                          color: hx.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _MinProteinChip(
                            label: '1.0 g/lb (Optimal)',
                            selected:
                                minTargets.mode == MinProteinMode.perLb &&
                                (minTargets.proteinValue - 1.0).abs() < 0.05,
                            onTap: () {
                              notifier.setMode(MinProteinMode.perLb);
                              notifier.setProteinValue(1.0);
                            },
                          ),
                          _MinProteinChip(
                            label: '0.8 g/lb',
                            selected:
                                minTargets.mode == MinProteinMode.perLb &&
                                (minTargets.proteinValue - 0.8).abs() < 0.05,
                            onTap: () {
                              notifier.setMode(MinProteinMode.perLb);
                              notifier.setProteinValue(0.8);
                            },
                          ),
                          _MinProteinChip(
                            label: '1.2 g/lb (High)',
                            selected:
                                minTargets.mode == MinProteinMode.perLb &&
                                (minTargets.proteinValue - 1.2).abs() < 0.05,
                            onTap: () {
                              notifier.setMode(MinProteinMode.perLb);
                              notifier.setProteinValue(1.2);
                            },
                          ),
                          _MinProteinChip(
                            label: '2.2 g/kg',
                            selected:
                                minTargets.mode == MinProteinMode.perKg &&
                                (minTargets.proteinValue - 2.2).abs() < 0.05,
                            onTap: () {
                              notifier.setMode(MinProteinMode.perKg);
                              notifier.setProteinValue(2.2);
                            },
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),
                      if (bwLb != null && resolvedMinP != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.macroProtein.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.fitness_center_rounded,
                                size: 14,
                                color: context.hxInk(
                                  AppColors.macroProtein,
                                  tint: 0.12,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Calculated minimum: ${resolvedMinP}g '
                                  '(${bwLb.toStringAsFixed(1)} lb @ ${minTargets.proteinValue} ${minTargets.mode.label})',
                                  style: TextStyle(
                                    color: context.hxInk(
                                      AppColors.macroProtein,
                                      tint: 0.12,
                                    ),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Text(
                          'Add your weight in your profile for automatic g/lb calculation.',
                          style: TextStyle(
                            color: hx.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),

                      const SizedBox(height: 14),

                      // ── Minimum Calories Floor ──
                      Text(
                        'MINIMUM CALORIES (DEFICIT LIMIT)',
                        style: TextStyle(
                          color: hx.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _NumField(
                              controller: _kcalController,
                              label: 'Minimum calories',
                              suffix: 'kcal',
                              hint: 'e.g. 1500',
                              onChanged: (val) {
                                final parsed = int.tryParse(val.trim());
                                notifier.setMinCalories(parsed);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MinProteinChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MinProteinChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: hx.primary.withValues(alpha: 0.2),
      labelStyle: TextStyle(
        color: selected ? hx.primary : hx.onSurfaceVariant,
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        fontSize: 11,
      ),
      side: BorderSide(
        color: selected ? hx.primary : hx.outlineVariant.withValues(alpha: 0.4),
      ),
      onSelected: (_) => onTap(),
    );
  }
}
