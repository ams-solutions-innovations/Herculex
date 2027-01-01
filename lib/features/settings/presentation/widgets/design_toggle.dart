import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/settings/presentation/widgets/appearance_toggles.dart';

/// Selects the app layout independently of its theme.
class AppDesignToggle extends ConsumerWidget {
  const AppDesignToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final simplified = ref.watch(appDesignProvider).isSimplified;
    return TextButton(
      onPressed: () async {
        final picked = await showHxPicker<bool>(
          context,
          title: 'Design',
          selected: simplified,
          options: const [
            HxPickerOption(value: false, label: 'Standard'),
            HxPickerOption(value: true, label: 'Simplified'),
          ],
        );
        if (picked != null && context.mounted) {
          ref.read(appDesignProvider.notifier).setSimplified(picked);
        }
      },
      child: Text(simplified ? 'Simplified' : 'Standard'),
    );
  }
}

/// The "Design" row, first in the Look card.
class AppDesignTile extends StatelessWidget {
  const AppDesignTile({super.key});

  @override
  Widget build(BuildContext context) => const HxSettingsTile(
    icon: Icons.style_outlined,
    label: 'Design',
    trailing: AppDesignToggle(),
  );
}

/// Selects a theme for the current design.
class AppThemeTile extends ConsumerWidget {
  const AppThemeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final design = ref.watch(appDesignProvider);
    if (!design.isSimplified) {
      return const HxSettingsTile(
        icon: Icons.palette_outlined,
        label: 'App Colors',
        trailing: AppColorThemeToggle(),
      );
    }
    return HxSettingsTile(
      icon: Icons.palette_outlined,
      label: 'Theme',
      trailing: TextButton(
        onPressed: () async {
          final picked = await showHxPicker<HxDesign>(
            context,
            title: 'Theme',
            selected: design,
            options: [
              for (final theme in HxDesign.values.where((d) => d.isSimplified))
                HxPickerOption(value: theme, label: theme.label),
            ],
          );
          if (picked != null && context.mounted) {
            ref.read(appDesignProvider.notifier).set(picked);
          }
        },
        child: Text(design.label),
      ),
    );
  }
}

/// "Calm motion", for the designs that move.
class CalmMotionTile extends ConsumerWidget {
  const CalmMotionTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => HxSettingsTile(
    icon: Icons.self_improvement_rounded,
    label: 'Calm motion',
    subtitle: 'Fades only, no growing cards',
    trailing: Switch(
      value: ref.watch(calmMotionProvider),
      onChanged: ref.read(calmMotionProvider.notifier).set,
    ),
  );
}

/// "Drawings", for the designs that have figures.
class DrawingsTile extends ConsumerWidget {
  const DrawingsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => HxSettingsTile(
    icon: Icons.draw_outlined,
    label: 'Drawings',
    subtitle: 'Figures on cards and answers',
    trailing: Switch(
      value: ref.watch(showDrawingsProvider),
      onChanged: ref.read(showDrawingsProvider.notifier).set,
    ),
  );
}
