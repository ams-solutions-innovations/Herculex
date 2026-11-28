import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/features/workouts/domain/calendar_backend.dart';

/// Picks which calendar on the phone holds Herculex workouts.
Future<void> showDeviceCalendarPickerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _DeviceCalendarPicker(),
  );
}

class _DeviceCalendarPicker extends ConsumerWidget {
  const _DeviceCalendarPicker();

  Future<void> _choose(BuildContext context, WidgetRef ref, String? id) async {
    await ref.read(calendarConnectionProvider.notifier).setDeviceCalendarId(id);
    // Read before the sheet closes: its ref dies with it.
    final sync = ref.read(calendarSyncControllerProvider.notifier);
    if (context.mounted) Navigator.pop(context);
    await sync.syncNow();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final calendars = ref.watch(availableCalendarsProvider);
    final current = ref.watch(calendarConnectionProvider).deviceCalendarId;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          HxSpace.x5,
          0,
          HxSpace.x5,
          HxSpace.x5,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Calendar for workouts',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  tooltip: 'Refresh calendars',
                  onPressed: () => ref.invalidate(availableCalendarsProvider),
                ),
              ],
            ),
            Text(
              'Which calendar on this phone should hold Herculex workouts.',
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
            const SizedBox(height: HxSpace.x3),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  _CalendarTile(
                    icon: Icons.auto_awesome_rounded,
                    title: herculexCalendarName,
                    subtitle: 'A calendar of its own, created when needed',
                    selected: current == null,
                    onTap: () => _choose(context, ref, null),
                  ),
                  ...calendars.when(
                    data: (list) => [
                      for (final cal in list)
                        if (cal.name != herculexCalendarName)
                          _CalendarTile(
                            icon: Icons.calendar_today_rounded,
                            iconColor: cal.colorArgb == null
                                ? null
                                : Color(cal.colorArgb!),
                            title: cal.name,
                            subtitle: cal.accountName ?? 'On this phone',
                            selected: current == cal.id,
                            onTap: () => _choose(context, ref, cal.id),
                          ),
                    ],
                    loading: () => const [
                      Padding(
                        padding: EdgeInsets.all(HxSpace.x4),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ],
                    error: (_, _) => [
                      Padding(
                        padding: const EdgeInsets.all(HxSpace.x4),
                        child: Text(
                          'Could not read the calendars on this phone.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: hx.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarTile extends StatelessWidget {
  const _CalendarTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HxRadius.sm),
      ),
      tileColor: selected ? hx.primary.withValues(alpha: 0.12) : null,
      leading: Icon(icon, color: iconColor ?? hx.secondary),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: selected
          ? Icon(Icons.check_circle_rounded, color: hx.primary)
          : null,
      onTap: onTap,
    );
  }
}
