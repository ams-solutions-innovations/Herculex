import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A labelled figure: caption, value (with optional target) and an optional
/// progress bar, all color-coded to [accent].
///
/// Generalised from the dashboard's macro cards so stat grids elsewhere stop
/// re-implementing the same layout.
class HxStatTile extends StatelessWidget {
  const HxStatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.secondaryValue,
    this.subtitle,
    this.progress,
    this.iconColor,
    this.fill,
    this.onTap,
  });

  final String label;
  final String value;

  /// Rendered smaller next to [value], e.g. "/ 2400".
  final String? secondaryValue;

  /// Rendered below [value], e.g. "+17080 kg vs last week".
  final String? subtitle;
  final IconData icon;

  /// Drives the icon bubble and the progress bar.
  final Color accent;

  /// Overrides the icon color when [accent] is too light to read at icon size.
  final Color? iconColor;

  /// The tile's own colour. Replaces the [accent] wash and border; the icon
  /// and the bar keep [accent].
  final Color? fill;
  final double? progress;
  final VoidCallback? onTap;

  /// The value and its target. A tile with its own [fill] shrinks the two
  /// together, so the target is never cut off.
  Widget _figures(ThemeData theme, HxColors hx) {
    final number = Text(
      value,
      maxLines: 1,
      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
    );
    final target = secondaryValue == null
        ? null
        : Text(
            secondaryValue!,
            maxLines: 1,
            overflow: fill == null ? TextOverflow.ellipsis : null,
            style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
          );
    final row = Row(
      mainAxisSize: fill == null ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        if (fill == null)
          Flexible(
            fit: FlexFit.loose,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: number,
            ),
          )
        else
          number,
        if (target != null) ...[
          const SizedBox(width: HxSpace.x1),
          if (fill == null) Flexible(child: target) else target,
        ],
      ],
    );
    if (fill == null) return row;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final iconTint = iconColor ?? accent;

    return HxCard(
      padding: const EdgeInsets.all(HxSpace.x4 - 2),
      radius: HxRadius.md,
      accent: fill == null ? accent : null,
      fill: fill,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Flexible so a long caption wraps instead of overflowing next
              // to the icon bubble in a narrow tile or at a large text scale.
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.secondary,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              const SizedBox(width: HxSpace.x2),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: iconTint.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: iconTint),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _figures(theme, hx),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: hx.secondary,
                  ),
                ),
              ],
              if (progress != null) ...[
                const SizedBox(height: HxSpace.x2),
                LinearProgressIndicator(
                  value: progress!.clamp(0.0, 1.0),
                  backgroundColor:
                      (fill == null ? null : context.hxTrack) ??
                      hx.surfaceVariant,
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                  borderRadius: BorderRadius.circular(4),
                  minHeight: 4,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
