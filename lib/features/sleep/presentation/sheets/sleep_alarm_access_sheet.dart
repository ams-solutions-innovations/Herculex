import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/services/platform/alarm_service.dart';

/// The screen in front of the system prompt for the wake-up alarm. One button,
/// "Continue", which always opens the prompt; there is no other way out
/// offered here, and a refusal never blocks the page.
class SleepAlarmAccessSheet extends ConsumerStatefulWidget {
  const SleepAlarmAccessSheet({super.key, required this.kind});

  final AlarmKind kind;

  /// What the phone answered, or null when the sheet was swiped away.
  static Future<AlarmAccess?> show(
    BuildContext context, {
    required AlarmKind kind,
  }) => HxSheet.show<AlarmAccess>(
    context,
    builder: (_) => SleepAlarmAccessSheet(kind: kind),
  );

  @override
  ConsumerState<SleepAlarmAccessSheet> createState() =>
      _SleepAlarmAccessSheetState();
}

class _SleepAlarmAccessSheetState extends ConsumerState<SleepAlarmAccessSheet> {
  bool _asking = false;

  Future<void> _continue() async {
    if (_asking) return;
    setState(() => _asking = true);
    final access = await ref.read(alarmServiceProvider).requestAccess();
    if (mounted) Navigator.of(context).pop(access);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isReminder = widget.kind == AlarmKind.reminder;

    return HxSheet(
      scrollable: false,
      title: isReminder ? 'Wake-up reminder' : 'Wake-up alarm',
      subtitle: isReminder
          ? 'Herculex sends a notification at the time you set. Your phone '
                'asks once so it can. It will not ring if your phone is on '
                'silent.'
          : 'Herculex rings at the time you set, even with your phone on '
                'silent. Your phone asks once so it can.',
      pinnedBottom: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _asking ? null : _continue,
          child: const Text('Continue'),
        ),
      ),
      child: Text(
        'If your phone says no, nothing is set and nothing else changes.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: context.hx.onSurfaceVariant,
        ),
      ),
    );
  }
}
