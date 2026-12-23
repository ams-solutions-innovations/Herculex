import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/presentation/sheets/custom_food_form_sheet.dart';

class CustomFoodsView extends ConsumerStatefulWidget {
  const CustomFoodsView({super.key});

  @override
  ConsumerState<CustomFoodsView> createState() => _CustomFoodsViewState();
}

class _CustomFoodsViewState extends ConsumerState<CustomFoodsView> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() => _query = _searchCtrl.text.trim());
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _deleteFood(FoodData food) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete "${food.name}"?'),
        content: const Text(
          'This hides it from your food catalogue and search. Any logged history keeps its recorded nutrition and stays unchanged.',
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

    if (confirmed == true) {
      await ref.read(nutritionRepositoryProvider).deleteFood(food.id);
      if (!mounted) return;
      AppNotice.show(context, 'Deleted ${food.name}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final foodsAsync = ref.watch(
      customFoodsProvider(_query.isEmpty ? null : _query),
    );

    return HxScreenShell(
      title: 'Custom Foods',
      pinnedBottom: SizedBox(
        width: double.infinity,
        child: PremiumButton(
          text: 'ADD FOOD',
          isPrimary: true,
          icon: Icons.add_rounded,
          onTap: () => CustomFoodFormSheet.show(context),
        ),
      ),
      children: [
        TextField(
          controller: _searchCtrl,
          decoration: InputDecoration(
            hintText: 'Search custom foods…',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded),
                    onPressed: () => _searchCtrl.clear(),
                  )
                : null,
            filled: true,
            fillColor: hx.surfaceContainer,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: HxSpace.x4),
        foodsAsync.when(
          data: (foods) {
            if (foods.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 48,
                    horizontal: 24,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      HxEmptyFigure(
                        doodle: HxDoodleId.meals,
                        icon: Icons.restaurant_rounded,
                        iconSize: 48,
                        iconColor: hx.secondary.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _query.isEmpty
                            ? 'No custom foods yet'
                            : 'No custom foods found',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _query.isEmpty
                            ? 'Tap the button below to create your first custom food.'
                            : 'Try searching for another keyword.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: hx.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Column(
              children: [
                for (final food in foods) ...[
                  _CustomFoodTile(
                    food: food,
                    onTap: () =>
                        CustomFoodFormSheet.show(context, existingFood: food),
                    onDelete: () => _deleteFood(food),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
          loading: () => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) =>
              Center(child: Text('Error loading custom foods: $e')),
        ),
      ],
    );
  }
}

class _CustomFoodTile extends StatelessWidget {
  final FoodData food;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _CustomFoodTile({
    required this.food,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = food.proteinPer100g.toStringAsFixed(1);
    final c = food.carbsPer100g.toStringAsFixed(1);
    final f = food.fatPer100g.toStringAsFixed(1);
    final kcal = food.kcalPer100g.round();

    return Container(
      decoration: BoxDecoration(
        color: context.hx.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: context.hx.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onTap: onTap,
        title: Row(
          children: [
            Expanded(
              child: Text(
                food.name,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: context.hx.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$kcal kcal',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: context.hx.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (food.brand != null && food.brand!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                food.brand!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.hx.secondary,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _MacroBadge(
                  label: 'P',
                  value: '${p}g',
                  color: context.hxSwap(
                    Colors.blue.shade600,
                    (hx) => hx.macroProtein,
                  ),
                ),
                _MacroBadge(
                  label: 'C',
                  value: '${c}g',
                  color: context.hxSwap(
                    Colors.amber.shade700,
                    (hx) => hx.warning,
                  ),
                ),
                _MacroBadge(
                  label: 'F',
                  value: '${f}g',
                  color: context.hxSwap(
                    Colors.pink.shade600,
                    (hx) => hx.macroFatText,
                  ),
                ),
                Text(
                  '/ 100g',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: context.hx.secondary,
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 20),
              color: context.hx.onSurfaceVariant,
              onPressed: onTap,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              color: context.hxSwap(Colors.red.shade400, (hx) => hx.danger),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _MacroBadge extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MacroBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
