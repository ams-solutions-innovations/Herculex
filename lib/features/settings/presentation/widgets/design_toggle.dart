import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/settings/presentation/widgets/appearance_toggles.dart';

/// Standard (glass, nine colour themes) or a Simplified style.
class AppDesignToggle extends ConsumerWidget {
  const AppDesignToggle({super.key});

  static String noteFor(HxDesign design) => switch (design) {
    HxDesign.standard => 'Glass, nine colour themes',
    HxDesign.sage => 'Calm paper cards, drawings, day and night',
    HxDesign.ink => 'White paper, black ink, outlined cards',
    HxDesign.frost => 'Glass cards on a teal ground',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appDesignProvider);
    return TextButton(
      onPressed: () async {
        final picked = await showHxPicker<HxDesign>(
          context,
          title: 'Design',
          selected: current,
          options: [
            for (final d in HxDesign.values)
              HxPickerOption(value: d, label: d.label, description: noteFor(d)),
          ],
        );
        if (picked != null) ref.read(appDesignProvider.notifier).set(picked);
      },
      child: Text(current.label),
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

/// "App Colors" in Standard. A Simplified design has one style, so the row
/// becomes a read-only "Style"; the stored colour theme is left untouched and
/// comes back with Standard.
class AppColorsOrStyleTile extends ConsumerWidget {
  const AppColorsOrStyleTile({super.key});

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
      label: 'Style',
      trailing: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          switch (design) {
            HxDesign.sage => 'Sage',
            HxDesign.ink => 'Ink',
            HxDesign.frost => 'Frost',
            HxDesign.standard => '',
          },
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: context.hx.onSurfaceVariant),
        ),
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
