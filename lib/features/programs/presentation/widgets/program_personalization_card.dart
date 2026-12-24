import 'package:flutter/material.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/domain/program_personalizer.dart';

/// Collapsible dropdown card at the bottom of [ProgramPreviewView] that lets
/// the user adapt a preset program using their biomechanics (height & limb
/// ratios) and exercise preferences (Liked / Core / Never).
class ProgramPersonalizationCard extends StatefulWidget {
  final ProgramPersonalizationOptions options;
  final PersonalizedProgramResult result;
  final ValueChanged<ProgramPersonalizationOptions> onOptionsChanged;
  final bool initialExpanded;

  const ProgramPersonalizationCard({
    super.key,
    required this.options,
    required this.result,
    required this.onOptionsChanged,
    this.initialExpanded = false,
  });

  @override
  State<ProgramPersonalizationCard> createState() =>
      _ProgramPersonalizationCardState();
}

class _ProgramPersonalizationCardState
    extends State<ProgramPersonalizationCard> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initialExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = widget.options;
    final result = widget.result;
    final activeCount = result.activeSwapCount;
    final traits = result.biomechanics.traitSummary;

    final subtitleParts = <String>[
      if (options.adaptBiomechanics && traits.isNotEmpty) traits.first,
      if (options.replaceDisliked) 'No disliked',
      if (options.preferLiked) 'Prefer liked',
    ];
    final subtitle = subtitleParts.isEmpty
        ? 'Original prescription'
        : subtitleParts.join(' · ');

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Personalize Program',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: activeCount > 0
                          ? AppColors.primary.withValues(alpha: 0.14)
                          : AppColors.surfaceContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      activeCount > 0
                          ? '$activeCount ${activeCount == 1 ? 'swap' : 'swaps'}'
                          : 'Original',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: activeCount > 0
                            ? AppColors.primary
                            : AppColors.secondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.secondary,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(
              height: 1,
              color: AppColors.outlineVariant.withValues(alpha: 0.3),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _TogglePill(
                        icon: Icons.accessibility_new_rounded,
                        label: 'Biomechanics',
                        selected: options.adaptBiomechanics,
                        onTap: () => widget.onOptionsChanged(
                          options.copyWith(
                            adaptBiomechanics: !options.adaptBiomechanics,
                          ),
                        ),
                      ),
                      _TogglePill(
                        icon: Icons.block_rounded,
                        label: 'Replace disliked',
                        selected: options.replaceDisliked,
                        onTap: () => widget.onOptionsChanged(
                          options.copyWith(
                            replaceDisliked: !options.replaceDisliked,
                          ),
                        ),
                      ),
                      _TogglePill(
                        icon: Icons.favorite_rounded,
                        label: 'Prefer liked',
                        selected: options.preferLiked,
                        onTap: () => widget.onOptionsChanged(
                          options.copyWith(preferLiked: !options.preferLiked),
                        ),
                      ),
                    ],
                  ),
                  if (options.adaptBiomechanics) ...[
                    const SizedBox(height: 10),
                    Text(
                      traits.isNotEmpty
                          ? 'Profile: ${traits.join(' · ')}'
                          : 'Add your height or limb proportions in Profile for biomechanical adaptations.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                  if (result.swaps.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Divider(
                      height: 1,
                      color: AppColors.outlineVariant.withValues(alpha: 0.25),
                    ),
                    const SizedBox(height: 8),
                    for (final swap in result.swaps)
                      _SwapTile(
                        swap: swap,
                        onChanged: (enabled) {
                          final nextDisabled = {...options.disabledOriginals};
                          if (enabled) {
                            nextDisabled.remove(swap.key);
                          } else {
                            nextDisabled.add(swap.key);
                          }
                          widget.onOptionsChanged(
                            options.copyWith(disabledOriginals: nextDisabled),
                          );
                        },
                      ),
                  ] else if (options.isAnyEnabled) ...[
                    const SizedBox(height: 10),
                    Text(
                      'No substitutions needed — this program already fits your profile and exercise preferences.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TogglePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TogglePill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.14)
              : AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : AppColors.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? AppColors.primary : AppColors.secondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? AppColors.primary : AppColors.secondary,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwapTile extends StatelessWidget {
  final ProgramExerciseSwap swap;
  final ValueChanged<bool> onChanged;

  const _SwapTile({required this.swap, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badgeColor = switch (swap.reason) {
      PersonalizationReason.biomechanics => AppColors.primary,
      PersonalizationReason.disliked => context.hxSwap(
        Colors.redAccent,
        (hx) => hx.danger,
      ),
      PersonalizationReason.coreLift => context.hxSwap(
        Colors.amber.shade800,
        (hx) => hx.warning,
      ),
      PersonalizationReason.liked => context.hxInk(Colors.pinkAccent),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        swap.reason.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: context.hxInk(badgeColor, tint: 0.14),
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${swap.occurrences}× in block',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.secondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                RichText(
                  text: TextSpan(
                    style: theme.textTheme.bodySmall,
                    children: [
                      TextSpan(
                        text: swap.originalName,
                        style: TextStyle(
                          color: AppColors.secondary,
                          decoration: swap.enabled
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                        ),
                      ),
                      TextSpan(
                        text: '  →  ',
                        style: TextStyle(color: AppColors.secondary),
                      ),
                      TextSpan(
                        text: swap.replacementName,
                        style: TextStyle(
                          color: swap.enabled
                              ? theme.colorScheme.onSurface
                              : AppColors.secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  swap.explanation,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch.adaptive(
            value: swap.enabled,
            onChanged: onChanged,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }
}
