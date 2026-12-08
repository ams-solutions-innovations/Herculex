import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/domain/sleep_duration_format.dart';

/// Sets the nightly sleep goal. Nothing is written until Save, so closing the
/// sheet leaves the goal as it was.
class SleepGoalSheet extends ConsumerStatefulWidget {
  const SleepGoalSheet({super.key, this.freeDayAverageHours});

  /// Average sleep on Saturday and Sunday, shown as a hint; hidden when null.
  final double? freeDayAverageHours;

  static Future<void> show(
    BuildContext context, {
    double? freeDayAverageHours,
  }) => HxSheet.show<void>(
    context,
    builder: (_) => SleepGoalSheet(freeDayAverageHours: freeDayAverageHours),
  );

  @override
  ConsumerState<SleepGoalSheet> createState() => _SleepGoalSheetState();
}

class _SleepGoalSheetState extends ConsumerState<SleepGoalSheet> {
  /// Null until the slider moves, so a goal that syncs in meanwhile still
  /// shows and an untouched Save cannot overwrite it.
  double? _picked;

  void _save() {
    final picked = _picked;
    if (picked != null) {
      unawaited(ref.read(sleepTargetHoursProvider.notifier).set(picked));
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final saved = ref.watch(sleepTargetHoursProvider);
    final hours = _picked ?? saved;
    final freeDays = widget.freeDayAverageHours;

    return HxSheet(
      scrollable: false,
      title: 'Sleep goal',
      subtitle: 'How long you want to sleep each night.',
      pinnedBottom: SizedBox(
        width: double.infinity,
        child: FilledButton(onPressed: _save, child: const Text('Save')),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatSleepDuration(hours),
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Slider(
            value: hours,
            min: SleepGoalController.minHours,
            max: SleepGoalController.maxHours,
            divisions:
                ((SleepGoalController.maxHours - SleepGoalController.minHours) /
                        SleepGoalController.stepHours)
                    .round(),
            activeColor: hx.domainRecovery,
            semanticFormatterCallback: formatSleepDuration,
            onChanged: (value) => setState(() => _picked = value),
          ),
          if (freeDays != null)
            Text(
              'On free days (Saturday and Sunday) you average '
              '${formatSleepDuration(freeDays)}.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
        ],
      ),
    );
  }
}
