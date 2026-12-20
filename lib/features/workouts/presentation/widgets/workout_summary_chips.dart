import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Text for the calories chip, or null when there is nothing worth saying.
///
/// A session with no sets, or one still being worked out, comes back as 0 or
/// not at all. "≈0 kcal" reads as a measurement ("you burned nothing"), so
/// the chip is left out instead.
String? caloriesChipLabel(int? kcal) {
  if (kcal == null || kcal <= 0) return null;
  return '≈$kcal kcal';
}

/// One pill of the workout summary row (icon, calories, duration).
///
/// Its label may shrink and ellipsize, so a long value or a large system font
/// can never push the pill past the edge of the row: the row it sits in is a
/// [Wrap] and moves whole pills onto the next line instead.
class WorkoutSummaryChip extends StatelessWidget {
  final Widget? leading;
  final IconData? leadingIcon;
  final String label;
  final IconData? trailingIcon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool tinted;

  const WorkoutSummaryChip({
    super.key,
    required this.label,
    this.leading,
    this.leadingIcon,
    this.trailingIcon,
    this.trailing,
    this.onTap,
    this.tooltip,
    this.tinted = false,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final color = tinted ? hx.primaryText : hx.onSurfaceVariant;
    final lead =
        leading ??
        (leadingIcon == null
            ? null
            : Icon(leadingIcon, size: 14, color: color));
    final trail =
        trailing ??
        (trailingIcon == null
            ? null
            : Icon(trailingIcon, size: 12, color: color));
    final chip = Material(
      color: tinted ? hx.primary.withValues(alpha: 0.12) : hx.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: HxRadius.smAll,
        side: BorderSide(color: hx.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: HxRadius.smAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (lead != null) lead,
                if (lead != null && label.isNotEmpty) const SizedBox(width: 6),
                if (label.isNotEmpty)
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (trail != null) ...[const SizedBox(width: 6), trail],
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip, child: chip);
  }
}

/// The workout's emoji, large enough to read, with an edit mark so it is
/// clear it can be changed. Tapping it opens the picker via [onTap].
class WorkoutIconChip extends StatelessWidget {
  final String icon;
  final VoidCallback onTap;

  const WorkoutIconChip({super.key, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Semantics(
      button: true,
      label: 'Change workout icon',
      child: ExcludeSemantics(
        child: WorkoutSummaryChip(
          label: '',
          tooltip: 'Change workout icon',
          onTap: onTap,
          leading: Text(
            icon,
            style: const TextStyle(fontSize: 22, height: 1.1),
          ),
          trailing: Icon(
            Icons.edit_outlined,
            size: 13,
            color: hx.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
