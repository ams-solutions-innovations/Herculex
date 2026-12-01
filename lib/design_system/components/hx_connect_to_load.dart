import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// What a screen or card shows when it needs the account's data and the phone
/// has not been able to fetch it yet: calm and friendly, like a browser's
/// offline page. Not an error: nothing went wrong that the person did.
class HxConnectToLoad extends StatelessWidget {
  const HxConnectToLoad({
    super.key,
    this.title = 'Connect to load your account',
    this.message =
        'Your profile and targets come from your account. They will appear '
        'here as soon as this phone is connected.',
    this.onRetry,
    this.compact = false,
  });

  final String title;
  final String message;

  /// Shows a "Try again" button when set.
  final VoidCallback? onRetry;

  /// A card-sized version: icon and title on one line, no message.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final icon = Icon(Icons.cloud_off_rounded, size: compact ? 22 : 40);

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: HxSpace.x2),
        child: Row(
          children: [
            IconTheme(
              data: IconThemeData(color: hx.secondary),
              child: icon,
            ),
            const SizedBox(width: HxSpace.x3),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: hx.secondary,
                ),
              ),
            ),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(HxSpace.x6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconTheme(
                data: IconThemeData(color: hx.secondary),
                child: icon,
              ),
              const SizedBox(height: HxSpace.x4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: HxSpace.x2),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: hx.secondary,
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: HxSpace.x5),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Try again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
