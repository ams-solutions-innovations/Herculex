import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/app_bottom_sheet.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/components/hx_content_width.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/periodization.dart';
import 'package:herculex/features/programs/domain/split_template.dart';
import 'package:herculex/features/programs/presentation/sheets/day_detail_sheet.dart';
import 'package:herculex/features/programs/presentation/views/block_builder_view.dart';
import 'package:herculex/features/programs/presentation/views/block_detail_view.dart';
import 'package:herculex/features/programs/presentation/views/program_marketplace_view.dart';
import 'package:herculex/features/programs/presentation/widgets/month_calendar.dart';
import 'package:herculex/features/programs/presentation/widgets/upcoming_workouts_panel.dart';
import 'package:herculex/features/programs/presentation/widgets/week_board.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_icon_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';
import 'package:intl/intl.dart';

class TrainingBlocksView extends ConsumerWidget {
  const TrainingBlocksView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final activeProgram = ref.watch(activeProgramProvider);
    final mode = ref.watch(blocksViewModeProvider);
    final selected = ref.watch(selectedBlockDateProvider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      // Edge to edge at the bottom; each list adds the home-indicator inset.
      body: SafeArea(
        bottom: false,
        child: activeProgram.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not load blocks.\n$e')),
          data: (program) {
            if (program == null) {
              return _NoBlockState(
                week: [
                  _ViewModeBar(mode: mode),
                  const SizedBox(height: 14),
                  _PeriodNavigator(program: null, mode: mode, date: selected),
                  const SizedBox(height: 14),
                  if (mode == BlocksViewMode.month)
                    MonthCalendar(
                      anchor: selected,
                      programId: null,
                      selected: selected,
                      onSelect: (date, {scheduleId}) {
                        ref.read(selectedBlockDateProvider.notifier).state =
                            date;
                        _openDay(
                          context,
                          ref,
                          date,
                          null,
                          initialScheduleId: scheduleId,
                        );
                      },
                    )
                  else
                    WeekBoard(
                      anchor: selected,
                      programId: null,
                      onOpenDay: (date) => _openDay(context, ref, date, null),
                      onOpenSession: (row) => _openDay(
                        context,
                        ref,
                        row.date,
                        null,
                        initialScheduleId: row.id,
                      ),
                    ),
                ],
              );
            }
            final planner = <Widget>[
              _BlockHeader(program: program),
              const SizedBox(height: 14),
              _ViewModeBar(mode: mode),
              const SizedBox(height: 14),
              _PeriodNavigator(program: program, mode: mode, date: selected),
              const SizedBox(height: 14),
              _ConflictBanner(program: program, mode: mode, date: selected),
              if (mode == BlocksViewMode.week)
                WeekBoard(
                  anchor: selected,
                  programId: program.id,
                  onOpenDay: (date) => _openDay(context, ref, date, program),
                  onOpenSession: (row) => _openDay(
                    context,
                    ref,
                    row.date,
                    program,
                    initialScheduleId: row.id,
                  ),
                )
              else
                MonthCalendar(
                  anchor: selected,
                  programId: program.id,
                  selected: selected,
                  onSelect: (date, {scheduleId}) {
                    ref.read(selectedBlockDateProvider.notifier).state = date;
                    _openDay(
                      context,
                      ref,
                      date,
                      program,
                      initialScheduleId: scheduleId,
                    );
                  },
                ),
            ];

            return LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < HxBreakpoints.splitView) {
                  return ListView(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      120 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: planner,
                  );
                }
                // Wide window: the planner on the left, and on the right the
                // answer to "when is my next workout?" without paging through
                // the calendar to find it.
                return Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.only(
                            bottom: 120 + MediaQuery.paddingOf(context).bottom,
                          ),
                          children: planner,
                        ),
                      ),
                      const SizedBox(width: 24),
                      SizedBox(
                        width: 360,
                        child: ListView(
                          primary: false,
                          padding: EdgeInsets.only(
                            bottom: 120 + MediaQuery.paddingOf(context).bottom,
                          ),
                          children: [
                            UpcomingWorkoutsPanel(
                              programId: program.id,
                              onOpenSession: (row) => _openDay(
                                context,
                                ref,
                                row.date,
                                program,
                                initialScheduleId: row.id,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  void _openDay(
    BuildContext context,
    WidgetRef ref,
    DateTime date,
    ProgramData? program, {
    int? initialScheduleId,
  }) {
    DayDetailSheet.show(
      context,
      date: date,
      programId: program?.id,
      initialScheduleId: initialScheduleId,
      isPlanning: true,
    );
  }
}

// ── Header: which block, and how to switch ───────────────────────────────────

class _BlockHeader extends ConsumerWidget {
  const _BlockHeader({required this.program});

  final ProgramData program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final weekOf = _currentWeek(ref);
    final split = SplitType.fromId(program.splitType);
    final mode = ScheduleMode.fromId(program.scheduleMode);
    final programIcon = WorkoutIconGenerator.resolveProgramIcon(
      storedIcon: program.icon,
      programName: program.name,
    );

    return Row(
      children: [
        WorkoutIconBadge(
          icon: programIcon,
          size: 42,
          fontSize: 21,
          tooltip: 'Change block icon',
          onTap: () async {
            final picked = await WorkoutIconPickerSheet.show(
              context,
              currentIcon: programIcon,
              title: 'Block Icon',
              subtitle: program.name,
            );
            if (picked != null) {
              await ref
                  .read(programsRepositoryProvider)
                  .updateProgramIcon(program.id, picked);
            }
          },
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _showSwitcher(context, ref),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Program names run long ("PPL Hypertrophy — 12 weeks");
                      // two lines at a slightly smaller size instead of a
                      // one-line ellipsis that hid most of the name.
                      Flexible(
                        child: Text(
                          program.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: program.name.length > 18 ? 20 : null,
                            height: 1.15,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.expand_more_rounded,
                        color: AppColors.secondary,
                      ),
                    ],
                  ),
                  Text(
                    [
                      if (split != SplitType.custom) split.label,
                      if (mode == ScheduleMode.cycle)
                        '${program.cycleLength ?? 7}-day cycle',
                      if (weekOf != null)
                        'Week $weekOf of ${program.weeks}'
                      else
                        '${program.weeks} weeks',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _BlockMenuButton(program: program),
      ],
    );
  }

  /// Which week of the block today falls in, or null if it is outside.
  int? _currentWeek(WidgetRef ref) {
    final startIso = program.startDateIso;
    if (startIso == null) return null;
    final start = DateTime.parse(startIso);
    final now = ref.read(clockProvider).now();
    final days = start.calendarDaysUntil(now);
    if (days < 0) return null;
    final week = (days ~/ 7) + 1;
    return week > program.weeks ? null : week;
  }

  void _showSwitcher(BuildContext context, WidgetRef ref) {
    Haptics.selection();
    AppBottomSheet.show(context, builder: (_) => const _BlockSwitcherSheet());
  }
}

enum _BlockMenuAction { calendar, edit, create }

/// One 3-dot button replacing the calendar, edit and add icons so the block
/// name keeps the whole header width.
class _BlockMenuButton extends ConsumerWidget {
  const _BlockMenuButton({required this.program});

  final ProgramData program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasCalendar = ref
        .watch(platformCapabilitiesProvider)
        .hasDeviceCalendar;
    final calendarOn = ref.watch(calendarSyncEnabledProvider);
    final syncing = ref.watch(calendarSyncControllerProvider).isSyncing;

    return PopupMenuButton<_BlockMenuAction>(
      tooltip: 'Block options',
      icon: syncing
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(Icons.more_vert, color: AppColors.onSurfaceVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      onSelected: (action) async {
        switch (action) {
          case _BlockMenuAction.calendar:
            // Not connected yet: Google Calendar is set up in Settings.
            if (!calendarOn) {
              context.push(AppRoutes.settingsCalendar);
              return;
            }
            final res = await ref
                .read(calendarSyncControllerProvider.notifier)
                .syncNow();
            if (context.mounted) {
              AppNotice.show(
                context,
                res.success
                    ? 'Calendar synced (${res.pushedCount} sent, ${res.pulledCount} updated here)'
                    : 'Sync failed: ${res.error}',
                kind: res.success ? AppNoticeKind.success : AppNoticeKind.error,
              );
            }
          case _BlockMenuAction.edit:
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlockDetailView(programId: program.id),
              ),
            );
          case _BlockMenuAction.create:
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockBuilderView()),
            );
        }
      },
      itemBuilder: (_) => [
        if (hasCalendar)
          PopupMenuItem(
            value: _BlockMenuAction.calendar,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                calendarOn ? Icons.event_repeat_rounded : Icons.event_rounded,
              ),
              title: Text(calendarOn ? 'Sync calendar' : 'Connect a calendar'),
            ),
          ),
        const PopupMenuItem(
          value: _BlockMenuAction.edit,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.tune_rounded),
            title: Text('Edit block'),
          ),
        ),
        const PopupMenuItem(
          value: _BlockMenuAction.create,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.add_circle_outline_rounded),
            title: Text('New block'),
          ),
        ),
      ],
    );
  }
}

class _BlockSwitcherSheet extends ConsumerWidget {
  const _BlockSwitcherSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final programs = ref.watch(programsListProvider);

    return AppBottomSheet(
      title: 'Your blocks',
      subtitle: 'Pick the block the tab follows',
      initialSize: 0.55,
      child: programs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            Text('Could not load blocks.', style: theme.textTheme.bodyMedium),
        data: (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final p in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    await ref
                        .read(programsRepositoryProvider)
                        .setActiveProgram(p.id);
                    navigator.pop();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: p.isActive
                            ? AppColors.primary
                            : AppColors.outlineVariant.withValues(alpha: 0.4),
                        width: p.isActive ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        WorkoutIconBadge(
                          icon: WorkoutIconGenerator.resolveProgramIcon(
                            storedIcon: p.icon,
                            programName: p.name,
                          ),
                          size: 36,
                          fontSize: 18,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${SplitType.fromId(p.splitType).label} · '
                                '${p.weeks} weeks',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (p.isActive)
                          Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.primary,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            PremiumButton(
              text: 'Build a new block',
              icon: Icons.add_rounded,
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BlockBuilderView()),
                );
              },
            ),
            const SizedBox(height: 8),
            PremiumButton(
              text: 'Browse programs',
              icon: Icons.search_rounded,
              isPrimary: false,
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ProgramMarketplaceView(),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ── Week | Month ─────────────────────────────────────────────────────────────

class _ViewModeBar extends ConsumerWidget {
  const _ViewModeBar({required this.mode});

  final BlocksViewMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GlassContainer(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final option in BlocksViewMode.values)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  Haptics.selection();
                  ref.read(blocksViewModeProvider.notifier).set(option);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: mode == option
                        ? Theme.of(context).colorScheme.primary
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Center(
                    child: Text(
                      option == BlocksViewMode.week ? 'Week' : 'Month',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: mode == option
                            ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
                            : AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Steps through weeks or months and shows the phase of the week in view.
class _PeriodNavigator extends ConsumerWidget {
  const _PeriodNavigator({
    required this.program,
    required this.mode,
    required this.date,
  });

  /// Null when the week shows only the member's own workouts.
  final ProgramData? program;
  final BlocksViewMode mode;
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final label = mode == BlocksViewMode.week
        ? _weekLabel()
        : DateFormat('MMMM yyyy').format(date);

    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: () => _step(ref, -1),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (program case final program? when mode == BlocksViewMode.week)
                _PhaseChip(program: program, date: date),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: () => _step(ref, 1),
        ),
      ],
    );
  }

  String _weekLabel() {
    final monday = WeekBoard.mondayOf(date);
    final sunday = monday.addDays(6);
    final sameMonth = monday.month == sunday.month;
    return sameMonth
        ? '${DateFormat('MMM d').format(monday)} – ${sunday.day}'
        : '${DateFormat('MMM d').format(monday)} – '
              '${DateFormat('MMM d').format(sunday)}';
  }

  void _step(WidgetRef ref, int direction) {
    Haptics.light();
    final notifier = ref.read(selectedBlockDateProvider.notifier);
    notifier.state = mode == BlocksViewMode.week
        ? DateTime(date.year, date.month, date.day + 7 * direction)
        : DateTime(date.year, date.month + direction, 1);
  }
}

/// The real periodization phase of the week in view, from `ProgramWeeks` —
/// replacing the label that used to be hardcoded to "week 4 = deload".
class _PhaseChip extends ConsumerWidget {
  const _PhaseChip({required this.program, required this.date});

  final ProgramData program;
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final startIso = program.startDateIso;
    if (startIso == null) return const SizedBox.shrink();
    final weeks = ref.watch(programWeeksProvider(program.id)).value;
    if (weeks == null || weeks.isEmpty) return const SizedBox.shrink();

    final start = DateTime.parse(startIso);
    final index =
        WeekBoard.mondayOf(start).calendarDaysUntil(WeekBoard.mondayOf(date)) ~/
        7;
    if (index < 0 || index >= weeks.length) return const SizedBox.shrink();
    final week = weeks[index];

    final isDeload = Periodization.isPlannedDeload(
      model: PeriodizationModel.fromId(program.periodizationModel),
      totalWeeks: program.weeks,
      weekIndex: week.weekIndex,
    );
    final label = isDeload
        ? 'Deload'
        : switch (week.blockPhase) {
            'accumulation' => 'Accumulation',
            'transmutation' => 'Transmutation',
            'realization' => 'Realization',
            _ => 'Week ${week.weekIndex + 1}',
          };
    final volume = (week.adjustmentFactor * 100).round();

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        '$label · $volume% volume',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: isDeload ? AppColors.tertiary : AppColors.secondary,
        ),
      ),
    );
  }
}

/// Fatigue conflicts in the window on screen. Unlike the old banner, the fix
/// button actually moves the offending session.
class _ConflictBanner extends ConsumerWidget {
  const _ConflictBanner({
    required this.program,
    required this.mode,
    required this.date,
  });

  final ProgramData program;
  final BlocksViewMode mode;
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = mode == BlocksViewMode.week
        ? ScheduleRange.week(date, programId: program.id)
        : ScheduleRange.monthGrid(date, programId: program.id);
    final conflicts = ref.watch(recoveryConflictsProvider(range)).value;
    if (conflicts == null || conflicts.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final first = conflicts.first;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassContainer(
        color: AppColors.tertiary.withValues(alpha: 0.12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, size: 18, color: AppColors.tertiary),
                const SizedBox(width: 8),
                Text(
                  conflicts.length == 1
                      ? 'Recovery conflict'
                      : '${conflicts.length} recovery conflicts',
                  style: theme.textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(first['message'] as String, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            PremiumButton(
              expand: true,
              text: 'Push the second session out a day',
              isPrimary: false,
              onTap: () async {
                final repo = ref.read(programsRepositoryProvider);
                final id = first['scheduledWorkoutId2'] as int;
                final current = DateTime.parse(first['dateIso'] as String);
                await repo.moveScheduledWorkout(
                  scheduleId: id,
                  newDate: current.addDays(1),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ── No active block ──────────────────────────────────────────────────────────

class _NoBlockState extends ConsumerWidget {
  const _NoBlockState({required this.week});

  /// The week of the member's own workouts, which need no block.
  final List<Widget> week;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final all = ref.watch(programsListProvider).value ?? const <ProgramData>[];

    final content = ListView(
      padding: EdgeInsets.fromLTRB(
        24,
        32,
        24,
        120 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Text(
          'Training Blocks',
          textAlign: TextAlign.center,
          style: theme.textTheme.displaySmall,
        ),
        const SizedBox(height: 32),
        GlassContainer(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              Icon(
                Icons.calendar_month_rounded,
                size: 44,
                color: AppColors.primary,
              ),
              const SizedBox(height: 14),
              Text(
                all.isEmpty ? 'No training block yet' : 'No active block',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                all.isEmpty
                    ? 'Pick a split — upper/lower, push-pull-legs, full body, '
                          'A/B, a bro split or your own — and attach your '
                          'templates to each day.'
                    : 'Choose which of your blocks the tab should follow.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(height: 22),
              if (all.isEmpty)
                PremiumButton(
                  expand: true,
                  text: 'Build a block',
                  icon: Icons.add_rounded,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const BlockBuilderView()),
                  ),
                )
              else
                for (final p in all)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: PremiumButton(
                      expand: true,
                      text: p.name,
                      isPrimary: false,
                      onTap: () => ref
                          .read(programsRepositoryProvider)
                          .setActiveProgram(p.id),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PremiumButton(
          text: 'Browse programs',
          icon: Icons.search_rounded,
          isPrimary: false,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProgramMarketplaceView()),
          ),
        ),
        const SizedBox(height: 32),
        Text('Or plan your own week', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Tap a date to schedule a template and choose when it repeats.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(height: 12),
        ...week,
      ],
    );
    // Centred and capped: on a wide window this card would otherwise be a
    // 1,100 px slab with one button in it.
    return HxContentWidth(maxWidth: HxBreakpoints.readingMax, child: content);
  }
}
