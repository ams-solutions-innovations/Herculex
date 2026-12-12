import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/features/sleep/domain/intelligence/intelligence_params.dart';
import 'package:herculex/features/sleep/domain/intelligence/personal_patterns.dart';

/// Asks before a "try it for 10 nights" trial starts: what the user would
/// skip, what Herculex would compare, and that ten nights only show a
/// difference between nights.
class SleepTrialSheet extends StatelessWidget {
  const SleepTrialSheet({super.key, required this.pattern});

  final PersonalPattern pattern;

  /// True when the user chose to start.
  static Future<bool> show(
    BuildContext context,
    PersonalPattern pattern,
  ) async =>
      await HxSheet.show<bool>(
        context,
        builder: (_) => SleepTrialSheet(pattern: pattern),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const nights = SleepIntelligenceParams.trialNights;
    return HxSheet(
      scrollable: false,
      title: 'Try it for $nights nights',
      subtitle:
          'Skip ${pattern.exposure.phrase} for $nights nights. Herculex '
          'compares your ${pattern.outcome.label} on those nights with the 4 '
          'weeks before.',
      pinnedBottom: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Not now'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Start trial'),
            ),
          ),
        ],
      ),
      child: Text(
        'It starts with the next night you can. A nights-long trial shows a '
        'difference between your nights, not why it happened.',
        style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
      ),
    );
  }
}
