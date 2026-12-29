import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// What a dialog button does: the way forward, the one that destroys
/// something, or the way out.
enum HxDialogTone { primary, danger, quiet }

/// A full-width dialog choice. All tones share one shape and height, so a
/// stack of them reads as one set.
class HxDialogButton extends StatelessWidget {
  const HxDialogButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = HxDialogTone.primary,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final HxDialogTone tone;

  /// Shows a spinner in place of the label.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final (background, foreground) = switch (tone) {
      HxDialogTone.primary => (hx.primary, hx.onPrimary),
      HxDialogTone.danger => (hx.danger.withValues(alpha: 0.18), hx.danger),
      HxDialogTone.quiet => (
        hx.onSurface.withValues(alpha: 0.08),
        hx.onSurface,
      ),
    };
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: HxRadius.lgAll),
        // The family is named: a button's own style replaces the theme's text
        // style, so without it the label falls back to the system font.
        textStyle: TextStyle(
          fontFamily: Theme.of(context).textTheme.titleMedium?.fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: onPressed,
      child: busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: HxSpace.x2),
                ],
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    );
  }
}
