import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:herculex/design_system/tokens/tokens.dart';

/// What a screen or card shows when its data failed to load.
///
/// A calm line instead of the raw exception: in a release build the
/// exception text is noise at best ("Bad state: …") and leaks ids and file
/// paths at worst. Debug builds still show it underneath, for development.
class HxLoadError extends StatelessWidget {
  const HxLoadError(
    this.error, {
    super.key,
    this.message = "Couldn't load this right now.",
  });

  final Object? error;
  final String message;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final detail = kReleaseMode || error == null ? null : '$error';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: HxSpace.x3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 18, color: hx.secondary),
              const SizedBox(width: HxSpace.x2),
              Flexible(
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: hx.secondary,
                  ),
                ),
              ),
            ],
          ),
          if (detail != null) ...[
            const SizedBox(height: HxSpace.x1),
            Text(
              detail,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: hx.secondary.withValues(alpha: 0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
