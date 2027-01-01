import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_why_button.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_verdict.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// What last night means for today and what to do tonight, with one button for
/// the reasons and one for the training details.
class SleepTodayCard extends StatelessWidget {
  const SleepTodayCard({
    super.key,
    required this.verdict,
    required this.onWhy,
    this.onTraining,
  });

  final SleepVerdict verdict;
  final VoidCallback onWhy;

  /// Set when the verdict has a training action.
  final VoidCallback? onTraining;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final (icon, color) = switch (verdict.tone) {
      SleepVerdictTone.good => (Icons.check_circle_rounded, hx.success),
      SleepVerdictTone.ok => (Icons.info_rounded, hx.warning),
      SleepVerdictTone.low => (Icons.warning_amber_rounded, hx.warning),
    };

    Widget line(IconData icon, Color color, String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
          ),
        ),
      ],
    );

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('WHAT IT MEANS TODAY'),
          const SizedBox(height: 12),
          line(icon, color, verdict.whyItMatters),
          const SizedBox(height: 10),
          line(Icons.schedule_rounded, hx.domainRecovery, verdict.whatToDo),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            children: [
              HxWhyButton(onPressed: onWhy, label: 'Why? See what we saw'),
              if (onTraining != null)
                TextButton(
                  onPressed: onTraining,
                  child: const Text('Training details'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
