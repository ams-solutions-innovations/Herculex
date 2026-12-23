import 'package:flutter/material.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';

class GeminiErrorPanel extends StatelessWidget {
  const GeminiErrorPanel({super.key, required this.error});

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

class GeminiRatingPanel extends StatelessWidget {
  const GeminiRatingPanel({
    super.key,
    required this.result,
    required this.color,
  });

  final GeminiFoodAnalysisResult result;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.star,
                  size: 16,
                  color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
                ),
                const SizedBox(width: 4),
                Text(
                  'Food score: ${result.rating.toStringAsFixed(1)} / 10',
                  style: TextStyle(
                    color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            result.ratingReason,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(height: 1.3),
          ),
        ],
      ),
    );
  }
}

class GeminiNumberField extends StatelessWidget {
  const GeminiNumberField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix,
    this.decimal = false,
    this.onEdited,
  });

  final TextEditingController controller;
  final String label;
  final String? suffix;
  final bool decimal;

  /// Called when the user types in the field, never when the code sets it.
  final VoidCallback? onEdited;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onEdited == null ? null : (_) => onEdited!(),
      keyboardType: suffix == null
          ? TextInputType.text
          : TextInputType.numberWithOptions(decimal: decimal),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        filled: true,
        fillColor: AppColors.surfaceContainer,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
