import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/day_exposure.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_chip.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// The tags whose evening the food and training logs can already show.
const _fromLog = {
  SleepTag.alcohol: DayExposure.alcohol,
  SleepTag.lateCaffeine: DayExposure.lateCaffeine,
  SleepTag.lateMeal: DayExposure.lateMeal,
  SleepTag.lateWorkout: DayExposure.lateSession,
};

/// What the user says about the evening before the night [nightIso]. A tag the
/// logs already show is outlined and marked "from your log" until the user
/// taps it; a tap saves or removes the tag for that night.
class SleepEveningTagsRow extends ConsumerWidget {
  const SleepEveningTagsRow({
    super.key,
    required this.nightIso,
    required this.dayBefore,
    required this.use24h,
  });

  final String nightIso;
  final Set<DayExposure> dayBefore;
  final bool use24h;

  Future<void> _toggle(WidgetRef ref, Set<SleepTag> current, SleepTag tag) {
    final next = {...current};
    if (!next.remove(tag)) next.add(tag);
    return ref.read(sleepTagsRepositoryProvider).setTags(nightIso, next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final tags =
        ref.watch(sleepTagsForNightProvider(nightIso)).valueOrNull ??
        const <SleepTag>{};

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('THE EVENING BEFORE'),
          const SizedBox(height: 4),
          Text(
            'Tell Herculex what the evening was like. It helps it find what '
            'goes with your better and worse nights.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: hx.onSurfaceVariant,
              fontSize: 11,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in SleepTag.values)
                SleepChip(
                  label: tag.labelFor(use24h: use24h),
                  selected: tags.contains(tag),
                  footnote:
                      !tags.contains(tag) && dayBefore.contains(_fromLog[tag])
                      ? 'from your log'
                      : null,
                  onTap: () => _toggle(ref, tags, tag),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
