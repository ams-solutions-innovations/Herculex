import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Why the reviewed product could not be saved.
class BarcodeReviewError extends StatelessWidget {
  const BarcodeReviewError({super.key, required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.hxSwap(
          Colors.red.shade900.withValues(alpha: 0.2),
          (hx) => hx.danger.withValues(alpha: 0.10),
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.hxSwap(Colors.red.shade300, (hx) => hx.danger),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            color: context.hxSwap(Colors.red.shade300, (hx) => hx.danger),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              error,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.hxSwap(Colors.red.shade300, (hx) => hx.danger),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
