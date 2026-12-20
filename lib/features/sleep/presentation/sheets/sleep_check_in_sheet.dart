import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/nutrition/application/alcohol_day_provider.dart';
import 'package:herculex/features/nutrition/domain/alcohol_day_summary.dart';
import 'package:herculex/features/nutrition/presentation/widgets/alcohol_coach_card.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/intelligence/iso_day.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';
import 'package:herculex/features/sleep/domain/sleep_score_engine.dart';
import 'package:herculex/features/sleep/domain/sleep_tag.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_check_in_result.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_chip.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_mood_face.dart';

/// Rates one night: a face, what happened and an optional note, then how that
/// compares with what the watch measured.
class SleepCheckInSheet extends ConsumerStatefulWidget {
  const SleepCheckInSheet({
    super.key,
    required this.night,
    this.editing = false,
  });

  /// The `dateIso` the night is filed under.
  final String night;
  final bool editing;

  static Future<void> show(
    BuildContext context, {
    required String night,
    bool editing = false,
  }) => HxSheet.show<void>(
    context,
    builder: (context) => Padding(
      // Keeps the note field above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SleepCheckInSheet(night: night, editing: editing),
    ),
  );

  @override
  ConsumerState<SleepCheckInSheet> createState() => _SleepCheckInSheetState();
}

class _SleepCheckInSheetState extends ConsumerState<SleepCheckInSheet> {
  final _note = TextEditingController();
  SleepMood? _mood;
  Set<MorningFeeling> _feelings = const {};
  Set<SleepTag> _tags = const {};
  bool _saved = false;

  /// The evening before the night: the day whose food log can hold a drink.
  late final DateTime _eveningDay = parseIsoDay(addIsoDays(widget.night, -1));

  /// True while the night has no answer of its own, so the log may fill it in.
  bool _mayPrefill = false;

  @override
  void initState() {
    super.initState();
    final checkIn = ref
        .read(sleepCheckInRepositoryProvider)
        .forDate(widget.night);
    _mood = checkIn?.mood;
    _feelings = checkIn?.feelings ?? const {};
    _note.text = checkIn?.note ?? '';
    // The evening tags already there, so saving does not drop them.
    _tags = ref.read(sleepTagsRepositoryProvider).tagsFor(widget.night);
    // Only a night nobody has answered yet: a saved answer, even an unticked
    // one, is the user's word and stays.
    _mayPrefill = checkIn == null && _tags.isEmpty;
    if (_mayPrefill) {
      _prefillFrom(ref.read(alcoholDayProvider(_eveningDay)).valueOrNull);
      ref.listenManual(alcoholDayProvider(_eveningDay), (_, next) {
        final summary = next.valueOrNull;
        if (!_mayPrefill || summary == null || !summary.hasAlcohol) return;
        setState(() => _prefillFrom(summary));
      });
    }
  }

  /// Ticks Alcohol and starts the note from the log, once. The user can
  /// untick the tag and rewrite the note.
  void _prefillFrom(AlcoholDaySummary? summary) {
    if (summary == null || !summary.hasAlcohol || !_mayPrefill) return;
    _mayPrefill = false;
    _tags = {..._tags, SleepTag.alcohol};
    if (_note.text.trim().isEmpty) _note.text = summary.noteText;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  static Set<T> _toggled<T>(Set<T> set, T value) => set.contains(value)
      ? {
          for (final v in set)
            if (v != value) v,
        }
      : {...set, value};

  Future<void> _save() async {
    final mood = _mood;
    if (mood == null) return;
    final checkIns = ref.read(sleepCheckInRepositoryProvider);
    final tags = ref.read(sleepTagsRepositoryProvider);
    final note = _note.text.trim();
    final checkIn = SleepCheckIn(
      dateIso: widget.night,
      mood: mood,
      feelings: _feelings,
      note: note.isEmpty ? null : note,
      savedAt: ref.read(clockProvider).now(),
    );
    await tags.setTags(widget.night, _tags);
    await checkIns.save(checkIn);
    Haptics.medium();
    if (mounted) setState(() => _saved = true);
  }

  void _skip() {
    unawaited(ref.read(sleepCheckInRepositoryProvider).skip(widget.night));
    Navigator.of(context).pop();
  }

  void _seeNight() {
    ref.read(selectedSleepDateProvider.notifier).state = parseIsoDay(
      widget.night,
    );
    ref.read(mainTabIndexProvider.notifier).state = MainTab.sleep.index;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final record = ref
        .watch(sleepRecordForNightProvider(widget.night))
        .valueOrNull;
    // A night typed in by hand is not something the watch measured.
    final measured = record == null || record.isManual ? null : record;
    final SleepRecoveryScore? score = measured == null
        ? null
        : ref.watch(sleepScoreProvider(measured));

    return HxSheet(
      initialSize: 0.9,
      title: _saved ? 'Saved' : 'How did you sleep?',
      subtitle: _saved
          ? null
          : measured == null
          ? 'Tell us how it felt.'
          : 'Your watch: ${formatSleepDuration(measured.totalHours)}'
                '${score == null ? '' : ' · ${score.title}'}. '
                'Now tell us how it felt.',
      pinnedBottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: _saved
                ? FilledButton(
                    onPressed: widget.editing
                        ? () => Navigator.pop(context)
                        : _seeNight,
                    child: Text(widget.editing ? 'Done' : 'See last night'),
                  )
                : FilledButton(
                    onPressed: _mood == null ? null : _save,
                    child: Text(_mood == null ? 'Pick a face to save' : 'Save'),
                  ),
          ),
          _saved
              ? TextButton(
                  onPressed: () => setState(() => _saved = false),
                  child: const Text('Change my answer'),
                )
              : TextButton(
                  onPressed: widget.editing
                      ? () => Navigator.pop(context)
                      : _skip,
                  child: Text(widget.editing ? 'Cancel' : 'Skip for today'),
                ),
        ],
      ),
      child: _saved && _mood != null
          ? SleepCheckInResult(mood: _mood!, score: score)
          : _form(context),
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final use24h = ref.watch(use24HourClockProvider);
    final heading = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // One face that bends into whichever rating is picked.
        Center(
          child: AnimatedOpacity(
            opacity: _mood == null ? 0.35 : 1,
            duration: HxMotion.scaled(context, HxMotion.base),
            child: SleepMoodFace(mood: _mood ?? SleepMood.okay, size: 72),
          ),
        ),
        const SizedBox(height: HxSpace.x4),
        Row(
          children: [
            for (final mood in SleepMood.values)
              Expanded(
                child: _FaceButton(
                  mood: mood,
                  selected: _mood == mood,
                  onTap: () {
                    // Each face is a stop on the scale.
                    if (_mood != mood) Haptics.selection();
                    setState(() => _mood = mood);
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: HxSpace.x5),
        Text(
          widget.editing
              ? 'Anything about that night?'
              : 'Anything about last night?',
          style: heading,
        ),
        Text(
          'Tap all that fit. These power your patterns.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: hx.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: HxSpace.x3),
        AlcoholCoachCard(date: _eveningDay, compact: true),
        if (ref
                .watch(alcoholDayProvider(_eveningDay))
                .valueOrNull
                ?.hasAlcohol ??
            false)
          const SizedBox(height: HxSpace.x3),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final feeling in MorningFeeling.values)
              SleepChip(
                label: feeling.label,
                selected: _feelings.contains(feeling),
                onTap: () =>
                    setState(() => _feelings = _toggled(_feelings, feeling)),
              ),
            for (final tag in SleepTag.values)
              SleepChip(
                label: tag.labelFor(use24h: use24h),
                selected: _tags.contains(tag),
                onTap: () => setState(() => _tags = _toggled(_tags, tag)),
              ),
          ],
        ),
        const SizedBox(height: HxSpace.x5),
        Text('Note (optional)', style: heading),
        const SizedBox(height: HxSpace.x2),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 3,
          maxLength: 280,
          decoration: const InputDecoration(
            hintText: 'e.g. neighbours were loud, dreamt a lot',
            counterText: '',
          ),
        ),
      ],
    );
  }
}

class _FaceButton extends StatelessWidget {
  const _FaceButton({
    required this.mood,
    required this.selected,
    required this.onTap,
  });

  final SleepMood mood;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected ? hx.surfaceVariant : null,
            border: Border.all(
              width: 2,
              color: selected
                  ? SleepMoodFace.colorFor(context, mood)
                  : Colors.transparent,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SleepMoodFace(mood: mood),
              const SizedBox(height: 6),
              Text(mood.label, style: theme.textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}
