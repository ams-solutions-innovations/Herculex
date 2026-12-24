import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_icon_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';
import 'package:intl/intl.dart';

/// A finished workout's name, or its date when it has none.
String sessionDisplayName(WorkoutSessionData session) {
  final name = session.name?.trim() ?? '';
  if (name.isNotEmpty) {
    return name;
  }
  return DateFormat('EEE, MMM d').format(session.startedAt);
}

/// One finished workout in History. In delete mode only the X deletes; a tap
/// on the row leaves the mode.
class SessionTile extends ConsumerWidget {
  final WorkoutSessionData session;
  final bool deleteMode;
  final VoidCallback onOpen;
  final VoidCallback onEnterDelete;
  final VoidCallback onExitDelete;
  final VoidCallback onDelete;
  final bool isGrid;

  const SessionTile({
    super.key,
    required this.session,
    required this.deleteMode,
    required this.onOpen,
    required this.onEnterDelete,
    required this.onExitDelete,
    required this.onDelete,
    this.isGrid = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final duration = session.endedAt?.difference(session.startedAt);
    final durationStr = duration == null
        ? ''
        : duration.inHours > 0
        ? '${duration.inHours}h ${duration.inMinutes.remainder(60)}m'
        : '${duration.inMinutes}m';

    final sessionExercisesAsync = ref.watch(
      sessionExercisesProvider(session.id),
    );
    final catalogAsync = ref.watch(
      exerciseCatalogProvider(const ExerciseCatalogFilter()),
    );

    final sessionCatalogs = <ExerciseCatalogData>[];
    if (sessionExercisesAsync.asData?.value != null &&
        catalogAsync.asData?.value != null) {
      final rows = sessionExercisesAsync.asData!.value;
      final catalog = catalogAsync.asData!.value;
      final catalogById = {for (final e in catalog) e.id: e};
      for (final r in rows) {
        final ex = catalogById[r.exerciseId];
        if (ex != null) {
          sessionCatalogs.add(ex);
        }
      }
    }

    final displayName = sessionDisplayName(session);
    final sessionIcon = WorkoutIconGenerator.resolveSessionIcon(
      storedIcon: session.icon,
      sessionName: displayName,
      exercises: sessionCatalogs,
    );

    final listTile = ListTile(
      contentPadding: EdgeInsets.fromLTRB(
        isGrid ? 12 : 16,
        isGrid ? 4 : 6,
        isGrid ? 14 : 14,
        isGrid ? 4 : 6,
      ),
      onTap: deleteMode ? onExitDelete : onOpen,
      onLongPress: onEnterDelete,
      leading: WorkoutIconBadge(
        icon: sessionIcon,
        size: isGrid ? 42 : 44,
        circular: true,
        tooltip: deleteMode ? null : 'Change icon',
        onTap: deleteMode
            ? null
            : () async {
                final picked = await WorkoutIconPickerSheet.show(
                  context,
                  currentIcon: sessionIcon,
                  title: 'Workout Icon',
                  subtitle: displayName,
                );
                if (picked != null) {
                  await ref
                      .read(workoutsRepositoryProvider)
                      .updateSessionIcon(session.id, picked);
                }
              },
      ),
      title: Text(
        displayName,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: hx.onSurface,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          DateFormat('EEE, MMM d').format(session.startedAt),
          formatClockTime(context, session.startedAt),
          if (durationStr.isNotEmpty) durationStr,
        ].join(' • '),
        style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: deleteMode
          ? IconButton(
              icon: Icon(
                Icons.close,
                color: context.hxSwap(Colors.redAccent, (hx) => hx.danger),
              ),
              tooltip: 'Delete workout',
              onPressed: onDelete,
            )
          : Icon(Icons.chevron_right_rounded, size: 20, color: hx.outline),
    );

    if (!isGrid) {
      return Material(
        color: deleteMode
            ? context
                  .hxSwap(Colors.redAccent, (hx) => hx.danger)
                  .withValues(alpha: 0.08)
            : Colors.transparent,
        child: listTile,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: hx.surfaceContainer.withValues(alpha: hx.isDark ? 0.55 : 0.7),
        borderRadius: HxRadius.mdAll,
        border: Border.all(
          color: deleteMode
              ? context
                    .hxSwap(Colors.redAccent, (hx) => hx.danger)
                    .withValues(alpha: 0.65)
              : hx.outlineVariant.withValues(alpha: hx.isDark ? 0.35 : 0.5),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: HxRadius.mdAll,
        clipBehavior: Clip.antiAlias,
        child: listTile,
      ),
    );
  }
}

/// Stays at the top of History while delete mode is on, so it can always be
/// left.
class HistoryDeleteHeading extends StatelessWidget {
  const HistoryDeleteHeading({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return PinnedHeaderSliver(
      child: ColoredBox(
        color: context.hx.background,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'History',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(onPressed: onDone, child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
  }
}
