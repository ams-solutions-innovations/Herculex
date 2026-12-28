import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/watch/application/watch_layout_provider.dart';
import 'package:herculex/features/watch/presentation/widgets/watch_tile_look.dart';

/// Home's tiles: drag to order them, switch to show or hide.
class WatchHomeTab extends ConsumerWidget {
  const WatchHomeTab({super.key, required this.palette});

  final Map<String, int> palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(watchLayoutProvider);
    final notifier = ref.read(watchLayoutProvider.notifier);
    final tiles = layout.knownTiles;
    final onHome = layout.smallShown;
    final theme = Theme.of(context);

    return Column(
      children: [
        HxSettingsCard(
          children: [
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: tiles.length,
              onReorderItem: (oldIndex, newIndex) => notifier.edit(
                (l) => l.withTileAt(tiles[oldIndex].id, newIndex),
              ),
              itemBuilder: (context, index) {
                final tile = tiles[index];
                final look = watchTileLook(tile.id);
                final workout = tile.id == 'workout';
                final noRoom =
                    tile.shown && !workout && !onHome.contains(tile.id);
                return Material(
                  key: ValueKey('row-${tile.id}'),
                  type: MaterialType.transparency,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            key: ValueKey('grip-${tile.id}'),
                            padding: const EdgeInsets.all(10),
                            child: Icon(
                              Icons.drag_handle_rounded,
                              color: context.hx.onSurfaceVariant,
                              semanticLabel: 'Move ${look.name}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          look.icon,
                          size: 20,
                          color: watchColour(palette, look.tint),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(look.name, style: theme.textTheme.bodyLarge),
                              if (noRoom)
                                Text(
                                  'No room on Home',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: context.hx.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Switch(
                          value: tile.shown,
                          onChanged: workout
                              ? null
                              : (shown) => notifier.edit(
                                  (l) => l.withTileShown(tile.id, shown: shown),
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Drag to arrange. Three tiles fit on Home.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.hx.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
