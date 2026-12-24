import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/macro_card_prefs_provider.dart';
import 'package:herculex/features/dashboard/domain/macro_card_config.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/domain/macro_targets.dart';

/// Live calorie/macro grid: a config-driven grid of macro tiles.
/// Full weekly stats & average daily intake live in the Calorie Trends view.
class LiveMacrosGrid extends ConsumerWidget {
  final DailyTotals totals;
  final MacroTargets? targets;
  const LiveMacrosGrid({
    super.key,
    required this.totals,
    required this.targets,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = targets;
    final macroConfig = ref.watch(macroCardPrefsProvider);
    final visible = macroConfig.visibleMacros;

    if (visible.isEmpty) return const SizedBox.shrink();

    final tiles = [
      for (final macro in visible) _tileFor(macro, totals, t, context),
    ];
    if (context.hxLook.tintedCards) return _GrowingGrid(tiles);
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.5,
      children: tiles,
    );
  }

  Widget _tileFor(
    DashboardMacro macro,
    DailyTotals totals,
    MacroTargets? t,
    BuildContext context,
  ) {
    final food = context.hxBlock(HxBlock.food);
    return switch (macro) {
      DashboardMacro.kcal => HxStatTile(
        fill: food,
        label: 'CALORIES',
        icon: Icons.local_fire_department,
        accent: AppColors.macroKcal,
        value: totals.kcal.round().toString(),
        // The Sage tile is narrow for both, and its label already says what
        // the figures are.
        secondaryValue: t == null
            ? null
            : food == null
            ? '/ ${t.kcal} kcal'
            : '/ ${t.kcal}',
        progress: t == null ? null : totals.kcal / t.kcal,
        onTap: () {
          Haptics.selection();
          context.push(AppRoutes.nutritionWeeklyStats);
        },
      ),
      DashboardMacro.protein => HxStatTile(
        fill: food,
        label: 'PROTEIN',
        icon: Icons.egg_alt,
        accent: AppColors.macroProtein,
        value: '${totals.proteinG.round()}g',
        secondaryValue: t == null ? null : '/ ${t.proteinG}g',
        progress: t == null ? null : totals.proteinG / t.proteinG,
        onTap: () {
          Haptics.selection();
          context.push(AppPaths.macroTrends('protein'));
        },
      ),
      DashboardMacro.carbs => HxStatTile(
        fill: food,
        label: 'CARBS',
        icon: Icons.bakery_dining,
        // Sage's carbs yellow is too pale for a bar on the green tile.
        accent: context.hxSwap(AppColors.macroCarbs, (hx) => hx.warning),
        value: '${totals.carbsG.round()}g',
        secondaryValue: t == null ? null : '/ ${t.carbsG}g',
        progress: t == null ? null : totals.carbsG / t.carbsG,
        onTap: () {
          Haptics.selection();
          context.push(AppPaths.macroTrends('carbs'));
        },
      ),
      DashboardMacro.fat => HxStatTile(
        fill: food,
        label: 'FATS',
        icon: Icons.water_drop,
        accent: AppColors.macroFat,
        iconColor: AppColors.macroFatText,
        value: '${totals.fatG.round()}g',
        secondaryValue: t == null ? null : '/ ${t.fatG}g',
        progress: t == null ? null : totals.fatG / t.fatG,
        onTap: () {
          Haptics.selection();
          context.push(AppPaths.macroTrends('fat'));
        },
      ),
    };
  }
}

/// Two tiles to a row in the usual 3:2 shape, taller only when the text needs
/// it: a fixed shape overflows on a narrow phone.
class _GrowingGrid extends StatelessWidget {
  const _GrowingGrid(this.tiles);

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = (box.maxWidth - 16) / 2;
      final shape = BoxConstraints(minHeight: width / 1.5);
      return Column(
        children: [
          for (var i = 0; i < tiles.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 16),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: width,
                    child: ConstrainedBox(constraints: shape, child: tiles[i]),
                  ),
                  const SizedBox(width: 16),
                  if (i + 1 < tiles.length)
                    SizedBox(
                      width: width,
                      child: ConstrainedBox(
                        constraints: shape,
                        child: tiles[i + 1],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}
