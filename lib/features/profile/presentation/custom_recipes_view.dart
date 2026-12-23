import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/domain/daily_totals.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/rambler_recipe_dialog.dart';
import 'package:herculex/features/nutrition/presentation/views/recipe_builder_view.dart';

class CustomRecipesView extends ConsumerWidget {
  const CustomRecipesView({super.key});

  Future<void> _deleteRecipe(
    BuildContext context,
    WidgetRef ref,
    RecipeData recipe,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete "${recipe.name}"?'),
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

    if (confirmed == true) {
      await ref.read(nutritionRepositoryProvider).deleteRecipe(recipe.id);
      if (!context.mounted) return;
      AppNotice.show(context, 'Deleted ${recipe.name}');
    }
  }

  void _openRecipeBuilder(BuildContext context, {RecipeData? recipe}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RecipeBuilderView(existingRecipe: recipe),
      ),
    );
  }

  Future<void> _openRamblerRecipe(BuildContext context, WidgetRef ref) async {
    final result = await RamblerRecipeDialog.show(context);
    if (result == null || !context.mounted) return;

    if (result.recipeId != null) {
      final recipes = await ref.read(recipesProvider.future);
      final created = recipes.firstWhere(
        (r) => r.id == result.recipeId,
        orElse: () => RecipeData(
          id: result.recipeId!,
          name: result.recipeName,
          servings: result.servings,
          notes: result.instructions,
          createdAt: DateTime.now(),
        ),
      );
      if (!context.mounted) return;
      AppNotice.show(
        context,
        'Recipe "${created.name}" created with Rambler AI',
      );
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RecipeBuilderView(existingRecipe: created),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final recipesAsync = ref.watch(recipesProvider);

    return HxScreenShell(
      title: 'Custom Recipes',
      pinnedBottom: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: PremiumButton(
                text: 'RAMBLER AI',
                isPrimary: false,
                icon: Icons.mic_rounded,
                onTap: () => _openRamblerRecipe(context, ref),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: PremiumButton(
                text: 'NEW RECIPE',
                isPrimary: true,
                icon: Icons.add_rounded,
                onTap: () => _openRecipeBuilder(context),
              ),
            ),
          ],
        ),
      ),
      children: [
        recipesAsync.when(
          data: (recipes) {
            if (recipes.isEmpty) {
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
                        icon: Icons.menu_book_rounded,
                        iconSize: 48,
                        iconColor: hx.secondary.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No custom recipes yet',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Speak or describe a recipe with Rambler AI to add ingredients and servings automatically, or build one manually.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: hx.secondary,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FilledButton.icon(
                            icon: const Icon(Icons.mic_rounded, size: 18),
                            label: const Text('Rambler AI'),
                            style: FilledButton.styleFrom(
                              backgroundColor: context.hxSwap(
                                const Color(0xFF64B5F6),
                                (hx) => hx.primary,
                              ),
                              foregroundColor: context.hxSwap(
                                Colors.black87,
                                (hx) => hx.onPrimary,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () => _openRamblerRecipe(context, ref),
                          ),
                          const SizedBox(width: 10),
                          FilledButton.tonalIcon(
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Manual'),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () => _openRecipeBuilder(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }

            return Column(
              children: [
                for (final recipe in recipes) ...[
                  _RecipeTile(
                    recipe: recipe,
                    onTap: () => _openRecipeBuilder(context, recipe: recipe),
                    onDelete: () => _deleteRecipe(context, ref, recipe),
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
          error: (e, stack) => Center(child: Text('Error loading recipes: $e')),
        ),
      ],
    );
  }
}

final _recipeMacrosViewProvider = FutureProvider.family<DailyTotals, int>((
  ref,
  recipeId,
) async {
  ref.watch(recipeIngredientsProvider(recipeId));
  return ref.read(nutritionRepositoryProvider).recipeMacrosPerServing(recipeId);
});

class _RecipeTile extends ConsumerWidget {
  final RecipeData recipe;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _RecipeTile({
    required this.recipe,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ingredientsAsync = ref.watch(recipeIngredientsProvider(recipe.id));
    final macrosAsync = ref.watch(_recipeMacrosViewProvider(recipe.id));

    final count = ingredientsAsync.asData?.value.length ?? 0;

    return Container(
      decoration: BoxDecoration(
        color: context.hx.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: context.hx.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        onTap: onTap,
        title: Row(
          children: [
            Expanded(
              child: Text(
                recipe.name,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            macrosAsync.when(
              data: (per) {
                final kcal = per.kcal.round();
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: context.hx.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$kcal kcal / serving',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.hx.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (err, stack) => const SizedBox.shrink(),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.room_service_outlined,
                  size: 14,
                  color: context.hx.secondary,
                ),
                const SizedBox(width: 4),
                Text(
                  '${recipe.servings} ${recipe.servings == 1 ? 'serving' : 'servings'} • $count ${count == 1 ? 'ingredient' : 'ingredients'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.hx.secondary,
                  ),
                ),
              ],
            ),
            if (recipe.notes != null && recipe.notes!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                recipe.notes!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.hx.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 8),
            macrosAsync.when(
              data: (per) {
                final p = per.proteinG.toStringAsFixed(1);
                final c = per.carbsG.toStringAsFixed(1);
                final f = per.fatG.toStringAsFixed(1);
                return Row(
                  children: [
                    _MacroBadge(
                      label: 'P',
                      value: '${p}g',
                      color: context.hxSwap(
                        Colors.blue.shade600,
                        (hx) => hx.macroProtein,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _MacroBadge(
                      label: 'C',
                      value: '${c}g',
                      color: context.hxSwap(
                        Colors.amber.shade700,
                        (hx) => hx.warning,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _MacroBadge(
                      label: 'F',
                      value: '${f}g',
                      color: context.hxSwap(
                        Colors.pink.shade600,
                        (hx) => hx.macroFatText,
                      ),
                    ),
                  ],
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (err, stack) => const SizedBox.shrink(),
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
