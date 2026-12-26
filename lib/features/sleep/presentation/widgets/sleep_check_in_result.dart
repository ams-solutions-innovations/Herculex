import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_reveal.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_mood_face.dart';

/// Keeps the answer visible without pushing the night's ring off screen.
class SleepCheckInSummary extends StatelessWidget {
  const SleepCheckInSummary({
    super.key,
    required this.answer,
    required this.score,
    required this.onEdit,
  });

  final SleepCheckIn answer;
  final SleepRecoveryScore? score;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        SleepMoodFace(mood: answer.mood),
        const SizedBox(width: HxSpace.x3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your answer',
                style: text.labelMedium?.copyWith(
                  color: context.hx.onSurfaceVariant,
                ),
              ),
              Text(_rating(answer.mood, score), style: text.titleSmall),
              if (answer.feelings.isNotEmpty)
                Text(
                  answer.feelings.map((f) => f.label).join(' · '),
                  style: text.bodySmall,
                ),
              if (answer.note case final note?)
                Text(
                  note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall,
                ),
            ],
          ),
        ),
        TextButton(onPressed: onEdit, child: const Text('Edit')),
      ],
    );
  }
}

String _rating(SleepMood mood, SleepRecoveryScore? measured) => measured == null
    ? 'You felt ${mood.label.toLowerCase()}.'
    : 'You felt ${mood.label.toLowerCase()} · your watch: ${measured.title}';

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
          _rating(mood, measured),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        if (measured != null) ...[
          const SizedBox(height: HxSpace.x4),
          _FeltAndMeasured(mood: mood, score: measured.score),
          const SizedBox(height: HxSpace.x5),
          _Comparison(
            result: compareFeltToMeasured(mood, measured.score),
            alarm: hx.warning,
            calm: hx.success,
          ),
        ],
      ],
    );
  }
}

/// How the night felt and how the watch scored it, as two bars that grow
/// together so the gap between them is seen.
class _FeltAndMeasured extends StatelessWidget {
  const _FeltAndMeasured({required this.mood, required this.score});

  final SleepMood mood;
  final int score;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final label = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: hx.onSurfaceVariant);

    Widget bar(String name, double share, Color color) => Row(
      children: [
        SizedBox(width: 78, child: Text(name, style: label)),
        Expanded(
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 8,
                decoration: BoxDecoration(
                  color:
                      context.hxTrack ??
                      hx.outlineVariant.withValues(alpha: 0.35),
                  borderRadius: HxRadius.pillAll,
                ),
              ),
              HxGrow(
                child: FractionallySizedBox(
                  widthFactor: share.clamp(0.02, 1.0),
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: HxRadius.pillAll,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Column(
      children: [
        bar(
          'You felt',
          mood.feltScore / 100,
          SleepMoodFace.colorFor(context, mood),
        ),
        const SizedBox(height: HxSpace.x2),
        bar('Your watch', score / 100, hx.domainRecovery),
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
        'Your watch scored the night higher than it felt. Go by how you feel '
            'today, and tag what happened so the app can look for it.',
        alarm,
      ),
      FeltVsMeasured.better => (
        'Felt better than it measured',
        'Your watch scored the night lower than it felt. Still give tonight '
            'a full night.',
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
