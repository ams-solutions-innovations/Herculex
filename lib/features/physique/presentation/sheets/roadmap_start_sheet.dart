import 'package:flutter/material.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/components/app_bottom_sheet.dart';
import 'package:herculex/design_system/components/weight_entry_dialog.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:intl/intl.dart';

/// A weight to start a roadmap from and the day it was on the scale, null for
/// a typed one.
typedef RoadmapStart = ({double kg, DateTime? on});

/// Asks where a roadmap starts: at the first weigh-in, at the latest weight or
/// at one the member types. Returns null when it was closed without a choice.
class RoadmapStartSheet extends StatelessWidget {
  const RoadmapStartSheet({
    super.key,
    required this.format,
    required this.first,
    required this.now,
    required this.shownKg,
  });

  final WeightFormat format;

  /// Null when there is no weigh-in from an earlier day.
  final RoadmapStart? first;

  /// Null when the app has no weight yet.
  final RoadmapStart? now;

  /// The start the plan shows, to begin typing from.
  final double? shownKg;

  static Future<RoadmapStart?> show(
    BuildContext context, {
    required WeightFormat format,
    required RoadmapStart? first,
    required RoadmapStart? now,
    required double? shownKg,
  }) => AppBottomSheet.show<RoadmapStart>(
    context,
    builder: (_) => RoadmapStartSheet(
      format: format,
      first: first,
      now: now,
      shownKg: shownKg,
    ),
  );

  Future<void> _type(BuildContext context) async {
    final entry = await WeightEntryDialog.show(
      context,
      title: 'Start weight',
      message: 'Where your roadmap starts.',
      format: format,
      initialKg: shownKg,
    );
    final kg = entry?.kg;
    if (kg != null && context.mounted) {
      Navigator.of(context).pop((kg: kg, on: null));
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = this.first;
    final now = this.now;
    return AppBottomSheet(
      title: 'Where do you start?',
      subtitle: 'Pick a weight for your roadmap',
      scrollable: false,
      child: Column(
        children: [
          if (first != null)
            _Option(
              icon: Icons.flag_outlined,
              title: 'Day 1: ${format.format(first.kg)}',
              detail:
                  'Your first weigh-in, '
                  '${DateFormat('MMM d, y').format(first.on!)}. What changed '
                  'since then counts.',
              onTap: () => Navigator.of(context).pop(first),
            ),
          if (now != null)
            _Option(
              icon: Icons.today_outlined,
              title: 'Latest: ${format.format(now.kg)}',
              detail: 'Your weight now. The roadmap starts today.',
              onTap: () => Navigator.of(context).pop(now),
            ),
          _Option(
            icon: Icons.edit_outlined,
            title: 'Custom',
            detail: 'Type any weight.',
            onTap: () => _type(context),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: context.hx.primary),
      title: Text(title),
      subtitle: Text(detail),
      onTap: onTap,
    ),
  );
}
