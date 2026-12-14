import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_mood_face.dart';

/// What was saved, next to what the watch measured when there is a night.
class SleepCheckInResult extends StatelessWidget {
  const SleepCheckInResult({super.key, required this.mood, this.score});

  final SleepMood mood;
  final SleepRecoveryScore? score;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final measured = score;

    return Column(
      children: [
        SleepMoodFace(mood: mood, size: 64),
        const SizedBox(height: HxSpace.x3),
        Text(
          measured == null
              ? 'You felt ${mood.label.toLowerCase()}.'
              : 'You felt ${mood.label.toLowerCase()} · '
                    'your watch: ${measured.title}',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        if (measured != null) ...[
          const SizedBox(height: HxSpace.x5),
          _Comparison(
            result: compareFeltToMeasured(mood, measured.category),
            alarm: hx.warning,
            calm: hx.success,
          ),
        ],
      ],
    );
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison({
    required this.result,
    required this.alarm,
    required this.calm,
  });

  final FeltVsMeasured result;
  final Color alarm;
  final Color calm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final (title, body, color) = switch (result) {
      FeltVsMeasured.worse => (
        'Felt worse than it measured',
        'Your watch saw a good night, but you woke up rough. Go by how you '
            'feel today, and tag what happened so the app can look for it.',
        alarm,
      ),
      FeltVsMeasured.better => (
        'Felt better than it measured',
        'Your watch scored the night low, but you woke up fine. Still give '
            'tonight a full night.',
        calm,
      ),
      FeltVsMeasured.agrees => (
        'Feeling and data agree',
        'How you felt is close to what your watch measured.',
        calm,
      ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(HxSpace.x4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: hx.surfaceVariant,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: HxSpace.x2),
          Text(body, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
