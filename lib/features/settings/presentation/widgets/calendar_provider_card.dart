import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// One calendar the schedule can sync with — Google Calendar or the phone's
/// own — with its state, details and actions.
class CalendarProviderCard extends StatelessWidget {
  const CalendarProviderCard({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    required this.connected,
    required this.actions,
    this.description,
    this.details = const [],
    this.warning,
  });

  final IconData icon;
  final String title;

  /// One line under the title: the account, "Not connected", …
  final String status;
  final bool connected;
  final String? description;

  /// Label → value rows shown while connected.
  final List<(String, String)> details;

  /// Something the user has to act on, shown above the actions.
  final String? warning;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final tint = connected ? hx.primary : hx.secondary;

    return HxCard(
      accent: connected ? hx.primary : null,
      padding: const EdgeInsets.all(HxSpace.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: tint, size: 22),
              ),
              const SizedBox(width: HxSpace.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: connected ? hx.success : hx.secondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: hx.secondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (description != null) ...[
            const SizedBox(height: HxSpace.x3),
            Text(
              description!,
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
          ],
          if (details.isNotEmpty) ...[
            const SizedBox(height: HxSpace.x3),
            for (final (label, value) in details)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hx.secondary,
                      ),
                    ),
                    const SizedBox(width: HxSpace.x3),
                    Expanded(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (warning != null) ...[
            const SizedBox(height: HxSpace.x3),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: hx.warning),
                const SizedBox(width: HxSpace.x2),
                Expanded(
                  child: Text(
                    warning!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.hxWarningText,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: HxSpace.x4),
          Wrap(
            spacing: HxSpace.x2,
            runSpacing: HxSpace.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: actions,
          ),
        ],
      ),
    );
  }
}
