import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_pill.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Full-width pill that adds exercises to a template. Shown above the list
/// and again below it, so a long template never needs a scroll back up.
class TemplateAddExerciseButton extends StatelessWidget {
  const TemplateAddExerciseButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Semantics(
      button: true,
      label: 'Add Exercise',
      excludeSemantics: true,
      child: HxPill(
        onTap: onTap,
        selected: true,
        accent: hx.primary,
        padding: const EdgeInsets.symmetric(
          horizontal: HxSpace.x4,
          vertical: HxSpace.x3,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add, size: 18),
            const SizedBox(width: HxSpace.x2),
            Text(
              'Add Exercise',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: hx.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the list where the template's exercises change places.
class TemplateReorderPill extends StatelessWidget {
  const TemplateReorderPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HxPill(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(
      horizontal: HxSpace.x3,
      vertical: HxSpace.x1 + 2,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.swap_vert_rounded, size: 16),
        const SizedBox(width: HxSpace.x1 + 2),
        Text('Reorder', style: Theme.of(context).textTheme.labelSmall),
      ],
    ),
  );
}

/// Sits between two exercise cards: links them into a superset, or, when they
/// already are one, cuts the link.
class TemplateSupersetLink extends StatelessWidget {
  const TemplateSupersetLink({
    super.key,
    required this.linked,
    required this.onTap,
  });

  final bool linked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: HxSpace.x3),
      child: Center(
        child: HxPill(
          onTap: onTap,
          selected: linked,
          padding: const EdgeInsets.symmetric(
            horizontal: HxSpace.x3,
            vertical: HxSpace.x1 + 2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                linked ? Icons.link_off_rounded : Icons.link_rounded,
                size: 14,
              ),
              const SizedBox(width: HxSpace.x1 + 2),
              Text(
                linked ? 'Superset · tap to split' : 'Superset with next',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
