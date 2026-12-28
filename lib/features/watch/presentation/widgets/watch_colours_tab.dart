import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/watch/application/watch_layout_provider.dart';
import 'package:herculex/features/watch/application/watch_palettes.dart';
import 'package:herculex/features/watch/domain/watch_layout.dart';
import 'package:herculex/features/watch/presentation/widgets/watch_tile_look.dart';

/// The watch's colours: the phone's, or one of its own.
class WatchColoursTab extends ConsumerWidget {
  const WatchColoursTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(watchLayoutProvider).colours;
    final notifier = ref.read(watchLayoutProvider.notifier);
    final palettes = watchPalettes();

    return HxSettingsCard(
      children: [
        for (final (index, choice) in watchColourChoices.indexed) ...[
          if (index > 0) const HxSettingsDivider(),
          HxSettingsTile(
            icon: choice.id == WatchLayout.phoneColours
                ? Icons.smartphone_rounded
                : Icons.circle,
            iconColor: choice.id == WatchLayout.phoneColours
                ? null
                : watchColour(palettes[choice.id]!, 'hero'),
            label: choice.name,
            trailing: choice.id == chosen
                ? Icon(
                    Icons.check_rounded,
                    color: context.hx.primary,
                    semanticLabel: 'Selected',
                  )
                : null,
            onTap: () => notifier.edit((l) => l.copyWith(colours: choice.id)),
          ),
        ],
      ],
    );
  }
}
