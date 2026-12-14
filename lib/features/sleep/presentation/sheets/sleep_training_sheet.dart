import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/features/sleep/domain/sleep_weightlifting_impact.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_weightlifting_impact_card.dart';

/// The full lifting suggestion behind "Training details".
class SleepTrainingSheet extends StatelessWidget {
  const SleepTrainingSheet({super.key, required this.impact});

  final SleepWeightliftingImpact impact;

  static Future<void> show(
    BuildContext context,
    SleepWeightliftingImpact impact,
  ) => HxSheet.show<void>(
    context,
    builder: (_) => SleepTrainingSheet(impact: impact),
  );

  @override
  Widget build(BuildContext context) => HxSheet(
    title: "Today's training",
    initialSize: 0.75,
    child: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SleepWeightliftingImpactCard(impact: impact),
    ),
  );
}
