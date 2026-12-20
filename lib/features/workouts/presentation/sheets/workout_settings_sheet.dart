import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/buddy/presentation/buddy_share_sheet.dart';
import 'package:herculex/features/workouts/presentation/sheets/plate_calculator_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_option_sections.dart';

// These providers used to live here. They moved to the application layer so
// Settings → Workouts can use them too; the exports keep old imports valid.
export 'package:herculex/features/workouts/application/performance_hint_mode_provider.dart';
export 'package:herculex/features/workouts/application/workout_options_providers.dart'
    show
        DefaultRestTimerNotifier,
        KeepAwakeNotifier,
        defaultRestTimerProvider,
        keepAwakeProvider;

/// Bottom sheet shown when the user taps the ⚙ icon during a workout.
///
/// The options are the same ones as in Settings → Workouts
/// ([WorkoutOptionSections]); only the two in-workout tools are its own.
class WorkoutSettingsSheet extends ConsumerWidget {
  const WorkoutSettingsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const WorkoutSettingsSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hx = context.hx;
    final theme = Theme.of(context);
    final bottomPad = MediaQuery.of(context).padding.bottom + 12;
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: hx.surfaceContainer,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: hx.outlineVariant)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: hx.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, color: hx.primary, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Workout Settings',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const HxSectionHeader('Tools'),
                    const SizedBox(height: 10),
                    HxSettingsCard(
                      children: [
                        HxSettingsTile(
                          icon: Icons.group_rounded,
                          label: 'Live workout sharing',
                          subtitle:
                              'Share a QR code with your gym buddy to train '
                              'together',
                          chevron: true,
                          onTap: () {
                            Navigator.of(context).pop();
                            BuddyShareSheet.show(context);
                          },
                        ),
                        const HxSettingsDivider(),
                        HxSettingsTile(
                          icon: Icons.fitness_center_outlined,
                          label: 'Plate calculator',
                          subtitle: 'See which plates to load on each side',
                          chevron: true,
                          onTap: () {
                            Navigator.of(context).pop();
                            PlateCalculatorSheet.show(context);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const WorkoutOptionSections(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
