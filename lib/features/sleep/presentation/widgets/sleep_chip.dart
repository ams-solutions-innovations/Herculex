import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A toggle chip for something that happened. A [footnote] marks one the logs
/// already show, with an outline, until the user taps it.
class SleepChip extends StatelessWidget {
  const SleepChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.footnote,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final accent = hx.domainRecovery;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: HxRadius.pillAll,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.18) : null,
            borderRadius: HxRadius.pillAll,
            border: Border.all(
              color: selected || footnote != null
                  ? accent
                  : context.hxTrack ?? hx.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
              if (footnote != null)
                Text(
                  footnote!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontSize: 9,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
