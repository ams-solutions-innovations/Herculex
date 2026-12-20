import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A profile section whose heading toggles its content.
///
/// Stateless on purpose: the caller owns [open] (and persists it), so the
/// state survives the screen being rebuilt or left. The content is dropped
/// from the tree while closed, which keeps closed fields out of the focus
/// order and the semantics tree.
class CollapsibleSection extends StatelessWidget {
  final String title;
  final bool open;
  final ValueChanged<bool> onChanged;
  final Widget child;

  const CollapsibleSection({
    super.key,
    required this.title,
    required this.open,
    required this.onChanged,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final duration = HxMotion.scaled(context, HxMotion.slow);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          label: title,
          child: InkWell(
            borderRadius: HxRadius.mdAll,
            onTap: () => onChanged(!open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: hx.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: duration,
                    curve: HxMotion.emphasized,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: hx.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _body(context, duration),
      ],
    );
  }

  Widget _body(BuildContext context, Duration duration) {
    final content = open
        ? Padding(padding: const EdgeInsets.only(top: 8), child: child)
        : const SizedBox(width: double.infinity);
    // A zero-length AnimatedSize finishes inside its own layout pass and
    // trips an assertion, so Reduce Motion skips it rather than shortening it.
    if (HxMotion.isReduced(context)) return content;
    return AnimatedSize(
      duration: duration,
      curve: HxMotion.emphasized,
      alignment: Alignment.topCenter,
      child: content,
    );
  }
}
