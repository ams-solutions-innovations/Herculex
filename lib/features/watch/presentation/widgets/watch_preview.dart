import 'package:flutter/material.dart';
import 'package:herculex/features/watch/domain/watch_layout.dart';
import 'package:herculex/features/watch/presentation/widgets/watch_tile_look.dart';

/// The watch's Home as it will look, in the watch's own colours. It draws the
/// arrangement, not today's numbers.
class WatchPreview extends StatelessWidget {
  const WatchPreview({super.key, required this.layout, required this.palette});

  final WatchLayout layout;
  final Map<String, int> palette;

  @override
  Widget build(BuildContext context) {
    final leads = layout.workoutLeads;
    // A picture of the watch: the phone's text size does not apply to it.
    return MediaQuery.withNoTextScaling(
      child: ExcludeSemantics(
        child: Container(
          width: 214,
          height: 254,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: const Color(0xFF3A475E), // fixed-colour: the watch case
            borderRadius: BorderRadius.circular(62),
          ),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black, // fixed-colour: the watch screen
              borderRadius: BorderRadius.circular(57),
            ),
            // The 44 mm screen, laid out where the watch puts things.
            child: ClipRRect(
              borderRadius: BorderRadius.circular(38),
              child: Stack(
                children: [
                  const Positioned(
                    left: 16,
                    top: 11,
                    child: Text(
                      'Today',
                      style: TextStyle(
                        color: Colors.white, // fixed-colour: as on the watch
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 7,
                    top: leads ? 43 : 127,
                    width: 170,
                    height: 86,
                    child: _WorkoutCard(palette: palette),
                  ),
                  Positioned(
                    left: 7,
                    top: leads ? 134 : 43,
                    width: 170,
                    height: 80,
                    child: Row(
                      spacing: 4.5,
                      children: [
                        for (final id in layout.smallShown)
                          Expanded(
                            child: _SmallTile(id: id, palette: palette),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkoutCard extends StatelessWidget {
  const _WorkoutCard({required this.palette});

  final Map<String, int> palette;

  @override
  Widget build(BuildContext context) {
    final ink = watchColour(palette, 'ink');
    return Container(
      key: const ValueKey('preview-workout'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: watchColour(palette, 'hero'),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Today’s workout',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          Icon(Icons.play_circle_fill_rounded, color: ink, size: 28),
        ],
      ),
    );
  }
}

class _SmallTile extends StatelessWidget {
  const _SmallTile({required this.id, required this.palette});

  final String id;
  final Map<String, int> palette;

  @override
  Widget build(BuildContext context) {
    final look = watchTileLook(id);
    return Container(
      key: ValueKey('preview-$id'),
      decoration: BoxDecoration(
        color: watchColour(palette, 'card'),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 6,
        children: [
          Icon(look.icon, color: watchColour(palette, look.tint), size: 24),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              look.name,
              style: TextStyle(
                color: watchColour(palette, 'sub'),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
