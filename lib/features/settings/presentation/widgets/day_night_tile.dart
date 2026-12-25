import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/settings/application/night_mode_providers.dart';
import 'package:herculex/features/settings/domain/night_window.dart';
import 'package:herculex/features/settings/presentation/widgets/appearance_toggles.dart';

/// What the Day & night row offers. [system] only shows for someone who has it
/// saved, so nobody's setting changes under them.
enum DayNight { light, dark, auto, system }

/// The light/dark row of Appearance: "Theme" in Standard, "Day & night" with
/// Auto in Sage.
class ThemeTile extends ConsumerWidget {
  const ThemeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(appDesignProvider) != HxDesign.sage) {
      return const HxSettingsTile(
        icon: Icons.dark_mode_rounded,
        label: 'Theme',
        trailing: ThemeModeToggle(),
      );
    }
    final mode = ref.watch(themeModeProvider);
    final auto = ref.watch(autoNightProvider);
    String? explanation;
    if (auto) {
      final sunset = sunsetOn(
        ref.watch(clockProvider).now(),
        ref.watch(nightZoneProvider),
      );
      explanation =
          'Night starts at sunset (${formatClockTime(context, sunset)} today) '
          'or when you start winding down, whichever comes first.';
    }
    return HxSettingsTile(
      icon: Icons.dark_mode_rounded,
      label: 'Day & night',
      subtitle: explanation,
      trailing: ModeDropdown<DayNight>(
        value: auto
            ? DayNight.auto
            : switch (mode) {
                ThemeMode.light => DayNight.light,
                ThemeMode.dark => DayNight.dark,
                ThemeMode.system => DayNight.system,
              },
        choices: [
          const (DayNight.light, Icons.light_mode_rounded, 'Light'),
          const (DayNight.dark, Icons.dark_mode_rounded, 'Dark'),
          const (DayNight.auto, Icons.wb_twilight_rounded, 'Auto'),
          if (mode == ThemeMode.system)
            const (DayNight.system, Icons.brightness_auto_rounded, 'System'),
        ],
        onChanged: (choice) => _apply(ref, choice),
      ),
    );
  }

  void _apply(WidgetRef ref, DayNight choice) {
    ref.read(autoNightProvider.notifier).set(choice == DayNight.auto);
    final mode = switch (choice) {
      DayNight.light => ThemeMode.light,
      DayNight.dark => ThemeMode.dark,
      DayNight.system => ThemeMode.system,
      DayNight.auto => null,
    };
    if (mode != null) ref.read(themeModeProvider.notifier).set(mode);
  }
}
