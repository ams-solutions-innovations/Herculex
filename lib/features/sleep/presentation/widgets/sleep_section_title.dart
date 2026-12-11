import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// The small caps heading every card on the sleep page starts with.
class SleepSectionTitle extends StatelessWidget {
  const SleepSectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.hx.secondary,
              letterSpacing: 1.2,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}
