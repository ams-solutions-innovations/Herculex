import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The chosen avatar's name and title, under the display name.
class AvatarTitlePill extends StatelessWidget {
  const AvatarTitlePill({
    required this.name,
    required this.title,
    required this.accent,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    super.key,
  });

  final String name;
  final String title;
  final Color accent;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ink = context.hxInk(accent);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt_rounded, size: 14, color: ink),
          const SizedBox(width: 4),
          // Titles run to 40-odd characters: wrap rather than run past the
          // pill's edge.
          Flexible(
            child: Text(
              '$name · $title',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
