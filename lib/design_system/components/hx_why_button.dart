import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A secondary action for the reasoning behind an insight.
class HxWhyButton extends StatelessWidget {
  const HxWhyButton({
    super.key,
    required this.onPressed,
    this.label = 'Why?',
    this.expanded,
  });

  final VoidCallback? onPressed;
  final String label;
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Semantics(
      expanded: expanded,
      child: FilledButton.tonalIcon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: hx.surfaceVariant,
          foregroundColor: hx.onSurface,
          side: BorderSide(color: hx.outline),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: HxSpace.x3),
        ),
        icon: Icon(
          expanded == true ? Icons.expand_less : Icons.info_outline,
          size: 17,
        ),
        label: Text(label),
      ),
    );
  }
}
