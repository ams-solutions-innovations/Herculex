import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_sheet.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Explains what the overnight vitals add before the system asks for them. The
/// one button is "Continue"; closing the sheet any other way leaves everything
/// as it was and never blocks the page.
class SleepVitalsAccessSheet extends StatelessWidget {
  const SleepVitalsAccessSheet({super.key});

  /// True when the user chose to continue.
  static Future<bool> show(BuildContext context) async =>
      await HxSheet.show<bool>(
        context,
        builder: (_) => const SleepVitalsAccessSheet(),
      ) ??
      false;

  static const _vitals = [
    (Icons.monitor_heart_outlined, 'HRV'),
    (Icons.air_rounded, 'Breathing rate'),
    (Icons.bloodtype_outlined, 'Blood oxygen'),
    (Icons.thermostat_rounded, 'Wrist temperature'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return HxSheet(
      scrollable: false,
      title: 'See what your nights do to your body',
      subtitle:
          'Herculex reads these overnight numbers from your health app, '
          'compares them with your own usual, and keeps them on this phone.',
      pinnedBottom: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Continue'),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (icon, label) in _vitals)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: hx.domainRecovery),
                  const SizedBox(width: 12),
                  Text(label, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
