import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/motion/hx_grow_transition.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/home_today_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_scroll_depth.dart';

/// Four Today tiles in a 2x2 block. Two rows, not a grid, so it sizes to its
/// content and never scrolls inside the page.
class HomeTodayTiles extends StatelessWidget {
  const HomeTodayTiles({super.key, required this.tiles, required this.onTap});

  final List<HomeTile> tiles;
  final ValueChanged<HomeGreetingTarget> onTap;

  @override
  Widget build(BuildContext context) {
    Widget row(int i) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var j = i; j < i + 2 && j < tiles.length; j++) ...[
            if (j > i) const SizedBox(width: HxSpace.x3),
            Expanded(
              child: _Tile(tile: tiles[j], onTap: onTap),
            ),
          ],
        ],
      ),
    );

    return Column(
      children: [
        row(0),
        if (tiles.length > 2) ...[const SizedBox(height: HxSpace.x3), row(2)],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.tile, required this.onTap});

  final HomeTile tile;
  final ValueChanged<HomeGreetingTarget> onTap;

  HxBlock get _block => switch (tile.doodle) {
    HxDoodleId.sleep => HxBlock.sleep,
    HxDoodleId.squatDay => HxBlock.training,
    HxDoodleId.meals => HxBlock.food,
    HxDoodleId.steps => HxBlock.body,
    _ => HxBlock.sand,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return HxLift(
      child: HxGrowSource(
        builder: (context, origin) => KeyedSubtree(
          key: origin,
          child: HxCard(
            fill: context.hxBlock(_block),
            padding: const EdgeInsets.all(HxSpace.x3),
            onTap: () {
              // Only a tile that opens a page grows into it; the others
              // switch tabs.
              if (tile.target == HomeGreetingTarget.steps &&
                  context.hxLook.livingMotion) {
                HxGrowOrigin.set(origin);
              }
              onTap(tile.target);
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (context.hxLook.showsDoodles) ...[
                  HomeDepth(
                    builder: (context, depth, child) => Transform.translate(
                      offset: Offset(0, depth.tileDrawingDy),
                      child: child,
                    ),
                    child: HxDoodle(
                      tile.doodle,
                      key: const ValueKey('home-tile-drawing'),
                      size: 33,
                    ),
                  ),
                  const SizedBox(height: HxSpace.x1),
                ],
                Text(
                  tile.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hx.secondary,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: HxSpace.x1),
                Text(
                  tile.value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  tile.hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: hx.secondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
