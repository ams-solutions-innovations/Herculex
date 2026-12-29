import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/presentation/widgets/history_colours.dart';

/// The workout's icon, full name and when it happened.
class HistoryHero extends StatelessWidget {
  const HistoryHero({
    super.key,
    required this.title,
    required this.when,
    this.icon,
    this.onPickIcon,
  });

  final String title;
  final String when;
  final String? icon;
  final VoidCallback? onPickIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return Row(
      children: [
        if (icon != null) ...[
          Tooltip(
            message: 'Change icon',
            child: InkWell(
              onTap: onPickIcon,
              borderRadius: HxRadius.lgAll,
              child: Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: historyColour(
                    context,
                    HxBlock.training,
                    hx.domainTraining,
                  ).fill,
                  borderRadius: HxRadius.lgAll,
                ),
                child: Text(icon!, style: const TextStyle(fontSize: 28)),
              ),
            ),
          ),
          const SizedBox(width: HxSpace.x4),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: HxSpace.x1),
              Text(
                when,
                style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Time, sets, volume and calories, two by two, each in its own colour.
class HistoryStatGrid extends StatelessWidget {
  const HistoryStatGrid({
    super.key,
    required this.duration,
    required this.setsDone,
    required this.setsPlanned,
    required this.volume,
    required this.calories,
    required this.onEditDuration,
  });

  /// Null while the workout has no end.
  final String? duration;
  final int setsDone;

  /// Zero when nothing was planned.
  final int setsPlanned;
  final String? volume;
  final int? calories;
  final VoidCallback onEditDuration;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final kcal = calories ?? 0;
    final planned = setsPlanned > setsDone ? setsPlanned : 0;
    Widget row(Widget a, Widget b) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: a),
          const SizedBox(width: HxSpace.x3),
          Expanded(child: b),
        ],
      ),
    );
    return Column(
      children: [
        row(
          _Tile(
            colour: historyColour(context, HxBlock.body, hx.domainFasting),
            icon: Icons.timer_outlined,
            label: 'Time',
            value: duration ?? 'Set',
            onTap: onEditDuration,
          ),
          _Tile(
            colour: historyColour(context, HxBlock.training, hx.domainTraining),
            icon: Icons.checklist_rounded,
            label: 'Sets',
            value: '$setsDone',
            unit: planned > 0 ? 'of $planned' : null,
            progress: planned > 0 ? setsDone / planned : null,
          ),
        ),
        const SizedBox(height: HxSpace.x3),
        row(
          _Tile(
            colour: historyColour(context, HxBlock.sleep, hx.domainRecovery),
            icon: Icons.fitness_center_rounded,
            label: 'Volume',
            value: volume ?? '–',
          ),
          _Tile(
            colour: historyColour(context, HxBlock.sand, hx.macroKcal),
            icon: Icons.local_fire_department_rounded,
            label: 'Burned',
            value: kcal > 0 ? '≈$kcal' : '–',
            unit: kcal > 0 ? 'kcal' : null,
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.colour,
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
    this.progress,
    this.onTap,
  });

  final HistoryColour colour;
  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final double? progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return Material(
      color: colour.fill,
      borderRadius: HxRadius.lgAll,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(HxSpace.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: hx.onSurface),
                  const SizedBox(width: HxSpace.x2),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: hx.onSurface,
                      ),
                    ),
                  ),
                  if (onTap != null)
                    Icon(Icons.edit_outlined, size: 14, color: hx.onSurface),
                ],
              ),
              const SizedBox(height: HxSpace.x2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    text: value,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: hx.onSurface,
                    ),
                    children: [
                      if (unit != null)
                        TextSpan(
                          text: ' $unit',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: hx.onSurface,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (progress case final progress?) ...[
                const SizedBox(height: HxSpace.x2),
                LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: colour.accent,
                  backgroundColor: hx.onSurface.withValues(alpha: 0.12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
