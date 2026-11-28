import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/in_app_notification_style.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/services/platform/widget_appearance.dart';

/// Light / System / Dark dropdown, shared by the app theme and the widget theme.
class ThemeModeDropdown extends StatelessWidget {
  const ThemeModeDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: context.hx.surfaceVariant,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.hx.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ThemeMode>(
          value: value,
          isDense: true,
          icon: Icon(
            Icons.arrow_drop_down_rounded,
            color: context.hx.onSurfaceVariant,
            size: 20,
          ),
          dropdownColor: context.hx.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: context.hx.onSurface,
          ),
          items: [
            DropdownMenuItem(
              value: ThemeMode.light,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.light_mode_rounded,
                    size: 14,
                    color: context.hx.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  const Text('Light'),
                ],
              ),
            ),
            DropdownMenuItem(
              value: ThemeMode.system,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.brightness_auto_rounded,
                    size: 14,
                    color: context.hx.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  const Text('System'),
                ],
              ),
            ),
            DropdownMenuItem(
              value: ThemeMode.dark,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.dark_mode_rounded,
                    size: 14,
                    color: context.hx.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  const Text('Dark'),
                ],
              ),
            ),
          ],
          onChanged: (newMode) {
            if (newMode != null) {
              onChanged(newMode);
            }
          },
        ),
      ),
    );
  }
}

/// Light / System / Dark dropdown for the app theme.
class ThemeModeToggle extends ConsumerWidget {
  const ThemeModeToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ThemeModeDropdown(
      value: ref.watch(themeModeProvider),
      onChanged: ref.read(themeModeProvider.notifier).set,
    );
  }
}

/// The colour a palette is recognised by: its primary in the current
/// brightness, so the dot matches what the app will actually look like.
Color paletteSwatch(BuildContext context, AppColorTheme theme) =>
    HxColors.of(Theme.of(context).brightness, theme).primary;

/// A palette choice as the settings row shows it: the palette's colour dot
/// followed by its name.
class _PaletteValue extends StatelessWidget {
  const _PaletteValue({required this.theme});

  final AppColorTheme theme;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: paletteSwatch(context, theme),
            shape: BoxShape.circle,
            border: Border.all(
              color: context.hx.onSurface.withValues(alpha: 0.25),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(theme.label),
      ],
    );
  }
}

/// Accent colour picker; every option leads with a dot in its own colour.
class AppColorThemeToggle extends ConsumerWidget {
  const AppColorThemeToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appColorThemeProvider);
    return TextButton(
      onPressed: () async {
        final picked = await showHxPicker<AppColorTheme>(
          context,
          title: 'App Colors',
          selected: current,
          options: [
            for (final theme in AppColorTheme.values)
              HxPickerOption(
                value: theme,
                label: theme.label,
                swatch: paletteSwatch(context, theme),
              ),
          ],
        );
        if (picked != null) {
          ref.read(appColorThemeProvider.notifier).set(picked);
        }
      },
      child: _PaletteValue(theme: current),
    );
  }
}

/// Dark / Light / App theme picker for the top-dropping notification pill.
/// Each option is shown as the colour the pill will take.
class NotificationStyleToggle extends ConsumerWidget {
  const NotificationStyleToggle({super.key});

  static Color _swatch(BuildContext context, NotificationStyle s) =>
      switch (s) {
        NotificationStyle.dark => const Color(0xFF1C1C1E),
        NotificationStyle.light => Colors.white,
        NotificationStyle.app => context.hx.primary,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(notificationStyleProvider);
    return TextButton(
      onPressed: () async {
        final picked = await showHxPicker<NotificationStyle>(
          context,
          title: 'Notification Theme',
          selected: current,
          options: [
            for (final style in NotificationStyle.values)
              HxPickerOption(
                value: style,
                label: style.label,
                swatch: _swatch(context, style),
              ),
          ],
        );
        if (picked != null) {
          ref.read(notificationStyleProvider.notifier).set(picked);
        }
      },
      child: Text(current.label),
    );
  }
}

class WidgetColorThemeToggle extends ConsumerWidget {
  const WidgetColorThemeToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appTheme = ref.watch(appColorThemeProvider);
    final AppColorTheme current =
        ref.watch(widgetAppearanceProvider).colorTheme ?? appTheme;
    return TextButton(
      onPressed: () async {
        final picked = await showHxPicker<AppColorTheme>(
          context,
          title: 'Widget Colors',
          selected: current,
          options: [
            for (final theme in AppColorTheme.values)
              HxPickerOption(
                value: theme,
                label: theme.label,
                swatch: paletteSwatch(context, theme),
              ),
          ],
        );
        if (picked != null) {
          await ref
              .read(widgetAppearanceProvider.notifier)
              .setColorTheme(picked);
        }
      },
      child: _PaletteValue(theme: current),
    );
  }
}

/// Light / System / Dark dropdown for the Android home-screen widgets.
class WidgetThemeModeToggle extends ConsumerWidget {
  const WidgetThemeModeToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(widgetAppearanceProvider);
    final appMode = ref.watch(themeModeProvider);
    return ThemeModeDropdown(
      value: appearance.resolvedMode(appMode),
      onChanged: ref.read(widgetAppearanceProvider.notifier).setThemeMode,
    );
  }
}

/// A settings row with its control on a second line, for controls too wide to
/// sit beside the label.
class _StackedSettingsTile extends StatelessWidget {
  const _StackedSettingsTile({
    required this.icon,
    required this.label,
    required this.child,
    this.value,
    this.caption,
  });

  final IconData icon;
  final String label;
  final String? value;
  final String? caption;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 22, color: context.hx.onSurfaceVariant),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  label,
                  style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
              if (value != null)
                Text(
                  value!,
                  style: text.bodyMedium?.copyWith(
                    color: context.hx.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(left: 38, top: 2),
              child: Text(
                caption!,
                style: text.bodySmall?.copyWith(
                  color: context.hx.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

/// 1 (light glass) to 3 (most transparent) slider for home-screen widgets.
class WidgetTransparencyTile extends ConsumerWidget {
  const WidgetTransparencyTile({super.key, this.level, this.onChanged});

  final int? level;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final effectiveLevel =
        level ?? ref.watch(widgetAppearanceProvider).transparency;
    final handleChanged =
        onChanged ??
        ref.read(widgetAppearanceProvider.notifier).setTransparency;

    return _StackedSettingsTile(
      icon: Icons.blur_on_rounded,
      label: 'Transparency',
      value: effectiveLevel == 1 ? 'Solid' : '$effectiveLevel',
      child: Slider(
        value: effectiveLevel.toDouble(),
        min: WidgetAppearance.minTransparency.toDouble(),
        max: WidgetAppearance.maxTransparency.toDouble(),
        divisions:
            WidgetAppearance.maxTransparency - WidgetAppearance.minTransparency,
        label: effectiveLevel == 1 ? 'Solid' : '$effectiveLevel',
        onChanged: (v) {
          final next = v.round();
          if (next == effectiveLevel) return;
          Haptics.selection();
          handleChanged(next);
        },
      ),
    );
  }
}

/// Corner shape of the small (2x1) home-screen widgets.
class WidgetShapeTile extends ConsumerWidget {
  const WidgetShapeTile({super.key, this.shape, this.onChanged});

  final WidgetCornerShape? shape;
  final ValueChanged<WidgetCornerShape>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final effectiveShape = shape ?? ref.watch(widgetAppearanceProvider).shape;
    final handleChanged =
        onChanged ?? ref.read(widgetAppearanceProvider.notifier).setShape;
    final shapeLabel = effectiveShape.label;

    return _StackedSettingsTile(
      icon: Icons.rounded_corner_rounded,
      label: 'Widget shape',
      value: shapeLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Slider(
            value: effectiveShape.index.toDouble(),
            min: 0,
            max: 2,
            divisions: 2,
            label: shapeLabel,
            onChanged: (v) {
              final next = WidgetCornerShape.values[v.round()];
              if (next == effectiveShape) return;
              Haptics.selection();
              handleChanged(next);
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Squircle',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: effectiveShape == WidgetCornerShape.squircle
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outline,
                    fontWeight: effectiveShape == WidgetCornerShape.squircle
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
                Text(
                  'Rounded',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: effectiveShape == WidgetCornerShape.rounded
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outline,
                    fontWeight: effectiveShape == WidgetCornerShape.rounded
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
                Text(
                  'Pill',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: effectiveShape == WidgetCornerShape.pill
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outline,
                    fontWeight: effectiveShape == WidgetCornerShape.pill
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Complete appearance settings card containing Theme, App Colors,
/// Notification Theme, Units, Widget Theme, Widget Transparency, and Widget Shape.
class AppAppearanceCard extends ConsumerWidget {
  const AppAppearanceCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMetric = ref.watch(unitsProvider) == MeasurementUnit.metric;
    final theme = Theme.of(context);

    return HxSettingsCard(
      children: [
        const HxSettingsTile(
          icon: Icons.dark_mode_rounded,
          label: 'Theme',
          trailing: ThemeModeToggle(),
        ),
        const HxSettingsDivider(),
        const HxSettingsTile(
          icon: Icons.palette_outlined,
          label: 'App Colors',
          trailing: AppColorThemeToggle(),
        ),
        const HxSettingsDivider(),
        const HxSettingsTile(
          icon: Icons.notifications_active_outlined,
          label: 'Notification Theme',
          trailing: NotificationStyleToggle(),
        ),
        const HxSettingsDivider(),
        HxSettingsTile(
          icon: Icons.straighten_rounded,
          label: 'Units',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isMetric ? 'Metric' : 'Freedom',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.hx.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: isMetric,
                onChanged: (_) => ref.read(unitsProvider.notifier).toggle(),
              ),
            ],
          ),
        ),
        const HxSettingsDivider(),
        const HxSettingsTile(
          icon: Icons.widgets_outlined,
          label: 'Widget Theme',
          trailing: WidgetThemeModeToggle(),
        ),
        const HxSettingsDivider(),
        const HxSettingsTile(
          icon: Icons.palette_outlined,
          label: 'Widget Colors',
          trailing: WidgetColorThemeToggle(),
        ),
        const HxSettingsDivider(),
        const WidgetTransparencyTile(),
        const HxSettingsDivider(),
        const WidgetShapeTile(),
      ],
    );
  }
}
