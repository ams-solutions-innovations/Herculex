import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workouts/application/circuits_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/template_snapshot_repository.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/domain/calisthenics_set_plan.dart';
import 'package:herculex/features/workouts/domain/set_prescription_metadata.dart';
import 'package:herculex/features/workouts/domain/set_type.dart';
import 'package:herculex/features/workouts/domain/superset_units.dart';
import 'package:herculex/features/workouts/domain/template_superset.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/sheets/reorder_exercises_sheet.dart';
import 'package:herculex/features/workouts/presentation/sheets/smart_substitution_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';
import 'package:herculex/features/workouts/presentation/widgets/set_type_menu.dart';
import 'package:herculex/features/workouts/presentation/widgets/template_editor_bits.dart';
import 'package:herculex/features/workouts/presentation/widgets/template_exit_dialog.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';

class TemplateBuilderView extends ConsumerStatefulWidget {
  final WorkoutTemplateData? existing;
  final int? initialFolderId;

  /// When true the save button reads "Done" and the editor pops with the
  /// template, so a caller that opened the builder to fill a slot (a program
  /// day, say) gets the result back. Off by default: opened from the Templates
  /// tab there is nothing to hand the template to.
  final bool returnsSelection;

  /// [existing] was made a moment ago in the create form and is not kept until
  /// the user saves it.
  final bool isNew;

  const TemplateBuilderView({
    super.key,
    this.existing,
    this.initialFolderId,
    this.returnsSelection = false,
    this.isNew = false,
  });

  static Future<WorkoutTemplateData?> show(
    BuildContext context, {
    WorkoutTemplateData? existing,
    int? initialFolderId,
    bool returnsSelection = false,
    bool isNew = false,
  }) {
    return Navigator.push<WorkoutTemplateData>(
      context,
      MaterialPageRoute(
        builder: (_) => TemplateBuilderView(
          existing: existing,
          initialFolderId: initialFolderId,
          returnsSelection: returnsSelection,
          isNew: isNew,
        ),
      ),
    );
  }

  /// Copies [template] and opens the copy to change it. Leaving without
  /// saving throws the copy away.
  static Future<void> duplicate(
    BuildContext context,
    WidgetRef ref,
    WorkoutTemplateData template,
  ) async {
    final navigator = Navigator.of(context);
    final notices = AppNotice.of(context);
    try {
      final copy = await ref
          .read(templatesRepositoryProvider)
          .duplicateTemplate(template.id);
      if (!navigator.mounted) return;
      await show(navigator.context, existing: copy, isNew: true);
    } on Exception catch (e) {
      notices.show(
        'Could not copy the workout. ($e)',
        kind: AppNoticeKind.error,
      );
    }
  }

  @override
  ConsumerState<TemplateBuilderView> createState() =>
      _TemplateBuilderViewState();
}

class _TemplateBuilderViewState extends ConsumerState<TemplateBuilderView> {
  late final TextEditingController _name;
  late final TextEditingController _notes;
  late String _icon;
  bool _closing = false;

  /// The template as it was when the editor opened, and as it is now. The
  /// editor writes every change at once, so leaving without saving has to put
  /// the first one back.
  TemplateSnapshot? _opened;
  TemplateSnapshot? _now;
  StreamSubscription<TemplateSnapshot>? _changes;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.existing?.name ?? '');
    _notes = TextEditingController(text: widget.existing?.notes ?? '');
    if (widget.existing case final existing?) {
      _name.addListener(_onTyped);
      _notes.addListener(_onTyped);
      unawaited(_followChanges(existing.id));
    }
    _icon = WorkoutIconGenerator.resolveTemplateIcon(
      storedIcon: widget.existing?.icon,
      templateName: widget.existing?.name,
    );
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _followChanges(int templateId) async {
    final snapshots = ref.read(templateSnapshotRepositoryProvider);
    _changes = snapshots
        .changes(templateId)
        .listen((snapshot) => setState(() => _now = snapshot));
    final opened = await snapshots.take(templateId);
    if (!mounted) return;
    setState(() {
      _opened = opened;
      _now ??= opened;
    });
  }

  void _onTyped() => setState(() {});

  bool get _hasChanges {
    final opened = _opened;
    final now = _now;
    if (opened == null || now == null) return false;
    final name = _name.text.trim();
    return widget.isNew ||
        !now.hasSameContentAs(opened) ||
        (name.isNotEmpty && name != opened.template.name.trim()) ||
        _notes.text.trim() != (opened.template.notes ?? '').trim();
  }

  /// Exercises, sets and the icon are already written; the name and the notes
  /// are not. An empty name keeps the old one.
  Future<void> _saveAndClose() => _close(() async {
    final name = _name.text.trim();
    final notes = _notes.text.trim();
    await ref
        .read(templatesRepositoryProvider)
        .updateTemplate(
          widget.existing!.id,
          name: name.isEmpty ? null : name,
          notes: notes,
          clearNotes: notes.isEmpty,
        );
    return widget.existing;
  });

  Future<void> _discardAndClose() => _close(() async {
    if (widget.isNew) {
      await ref
          .read(templatesRepositoryProvider)
          .deleteTemplate(widget.existing!.id);
    } else {
      await ref.read(templateSnapshotRepositoryProvider).restore(_opened!);
    }
    return null;
  });

  /// Runs [finish] once and closes the editor with its result.
  Future<void> _close(Future<WorkoutTemplateData?> Function() finish) async {
    if (_closing) return;
    final navigator = Navigator.of(context);
    final notices = AppNotice.of(context);
    setState(() => _closing = true);
    try {
      final result = await finish();
      if (mounted) navigator.pop(result);
    } on Exception catch (e) {
      notices.show(
        'Could not save the template. ($e)',
        kind: AppNoticeKind.error,
      );
      if (mounted) setState(() => _closing = false);
    }
  }

  Future<void> _askBeforeLeaving() async {
    if (_closing) return;
    final exit = await askTemplateExit(context, isNew: widget.isNew);
    if (!mounted) return;
    switch (exit) {
      case TemplateExit.save:
        await _saveAndClose();
      case TemplateExit.discard:
        await _discardAndClose();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final templateId = widget.existing?.id;

    final screen = HxScreenShell(
      title: templateId == null ? 'New Template' : 'Edit Template',
      // Always in reach: the header's own actions leave as soon as the page
      // scrolls, and a workout with a few exercises is always scrolled.
      dockedBottom: templateId == null
          ? null
          : _SaveBar(
              label: widget.returnsSelection ? 'Done' : 'Save template',
              onSave: _saveAndClose,
            ),
      children: [
        templateId == null
            ? _CreateForm(
                nameCtrl: _name,
                notesCtrl: _notes,
                initialFolderId: widget.initialFolderId,
                returnsSelection: widget.returnsSelection,
              )
            : _EditBody(
                template: widget.existing!,
                nameCtrl: _name,
                notesCtrl: _notes,
                selectedIcon: _icon,
                onIconChanged: (icon) => setState(() => _icon = icon),
              ),
      ],
    );
    if (templateId == null) return screen;
    return PopScope<WorkoutTemplateData>(
      // Stays true while nothing changed, so the back swipe keeps working.
      canPop: !_hasChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_askBeforeLeaving());
      },
      child: screen,
    );
  }
}

/// The save button, kept above the keyboard while a number is being typed.
class _SaveBar extends StatelessWidget {
  final String label;
  final VoidCallback onSave;
  const _SaveBar({required this.label, required this.onSave});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: PremiumButton(
      expand: true,
      text: label,
      icon: Icons.check,
      onTap: onSave,
    ),
  );
}

// ── Create form (no templateId yet — create then navigate to edit) ──────────

class _CreateForm extends ConsumerStatefulWidget {
  final TextEditingController nameCtrl;
  final TextEditingController notesCtrl;
  final int? initialFolderId;
  final bool returnsSelection;
  const _CreateForm({
    required this.nameCtrl,
    required this.notesCtrl,
    this.initialFolderId,
    this.returnsSelection = false,
  });

  @override
  ConsumerState<_CreateForm> createState() => _CreateFormState();
}

class _CreateFormState extends ConsumerState<_CreateForm> {
  int? _selectedFolder;
  String? _selectedIcon;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedFolder = widget.initialFolderId;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foldersAsync = ref.watch(workoutFoldersProvider);
    final resolvedIcon =
        _selectedIcon ?? WorkoutIconGenerator.fromName(widget.nameCtrl.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WorkoutIconQuickStrip(
          selectedIcon: resolvedIcon,
          pickerTitle: 'Template Icon',
          onSelected: (icon) => setState(() => _selectedIcon = icon),
        ),
        const SizedBox(height: 14),
        _PillField(
          label: 'Name *',
          controller: widget.nameCtrl,
          hint: 'e.g. Push Day A',
        ),
        const SizedBox(height: 14),
        _PillField(
          label: 'Notes',
          controller: widget.notesCtrl,
          hint: 'Optional description',
          maxLines: 3,
        ),
        const SizedBox(height: 24),
        Center(
          child: Text(
            'FOLDER',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.secondary,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 10),
        foldersAsync.when(
          data: (folders) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FolderChip(
                label: 'No folder',
                emoji: '—',
                selected: _selectedFolder == null,
                onTap: () => setState(() => _selectedFolder = null),
              ),
              for (final f in folders)
                _FolderChip(
                  label: f.name,
                  emoji: f.emoji,
                  selected: _selectedFolder == f.id,
                  onTap: () => setState(() => _selectedFolder = f.id),
                ),
            ],
          ),
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => const SizedBox.shrink(),
        ),
        const SizedBox(height: 32),
        PremiumButton(
          expand: true,
          text: _saving ? 'Creating…' : 'Create & Add Exercises',
          icon: Icons.add,
          onTap: _saving
              ? () {}
              : () async {
                  final name = widget.nameCtrl.text.trim();
                  if (name.isEmpty) return;
                  setState(() => _saving = true);
                  final repo = ref.read(templatesRepositoryProvider);
                  final navigator = Navigator.of(context);
                  final template = await repo.createTemplate(
                    name: name,
                    notes: widget.notesCtrl.text.trim().isEmpty
                        ? null
                        : widget.notesCtrl.text.trim(),
                    icon: _selectedIcon,
                    folderId: _selectedFolder,
                  );
                  if (!mounted) return;
                  navigator.pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => TemplateBuilderView(
                        existing: template,
                        returnsSelection: widget.returnsSelection,
                        isNew: true,
                      ),
                    ),
                  );
                },
        ),
      ],
    );
  }
}

// ── Edit body (template exists — add/reorder exercises) ─────────────────────

// ── Edit body (template exists — add/reorder exercises) ─────────────────────

class _EditBody extends ConsumerStatefulWidget {
  final WorkoutTemplateData template;
  final TextEditingController nameCtrl;
  final TextEditingController notesCtrl;
  final String selectedIcon;
  final ValueChanged<String> onIconChanged;

  const _EditBody({
    required this.template,
    required this.nameCtrl,
    required this.notesCtrl,
    required this.selectedIcon,
    required this.onIconChanged,
  });

  @override
  ConsumerState<_EditBody> createState() => _EditBodyState();
}

class _EditBodyState extends ConsumerState<_EditBody> {
  // Sticky "sets" count applied to exercises added via "Add Exercise" (item
  // 6): lets the user type e.g. 20 once instead of tapping "Add Set" 20x.
  int _defaultTargetSets = 3;

  Future<void> _addExercises() async {
    final template = widget.template;
    final repo = ref.read(templatesRepositoryProvider);
    final results = await ExercisePickerSheet.show(context);
    if (results == null || results.isEmpty || !mounted) return;
    final circuitIds = <int>{};
    for (final picked in results) {
      if (picked.circuitId != null) {
        if (!circuitIds.contains(picked.circuitId!)) {
          circuitIds.add(picked.circuitId!);
          await ref
              .read(circuitsRepositoryProvider)
              .addCircuitToTemplate(
                templateId: template.id,
                circuitId: picked.circuitId!,
              );
        }
        continue;
      }
      await repo.addExerciseToTemplate(
        templateId: template.id,
        exerciseId: picked.exercise.id,
        targetSets: picked.targetSets ?? _defaultTargetSets,
        targetRepsMin: picked.targetReps,
        targetRepsMax: picked.targetRepsMax ?? picked.targetReps,
        equipmentVariant: picked.equipmentVariant,
        targetWeightKg: picked.targetWeightKg,
        targetDurationSeconds: picked.targetDurationSeconds,
        plannedIntent: picked.plannedIntent,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final template = widget.template;
    final nameCtrl = widget.nameCtrl;
    final notesCtrl = widget.notesCtrl;
    final theme = Theme.of(context);
    final exercisesAsync = ref.watch(templateExercisesProvider(template.id));
    final catalogAsync = ref.watch(
      exerciseCatalogProvider(const ExerciseCatalogFilter()),
    );
    final repo = ref.read(templatesRepositoryProvider);
    final catalog = catalogAsync.asData?.value ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WorkoutIconQuickStrip(
          selectedIcon: widget.selectedIcon,
          pickerTitle: 'Template Icon',
          onSelected: (icon) {
            widget.onIconChanged(icon);
            repo.updateTemplate(template.id, icon: icon);
          },
        ),
        const SizedBox(height: 14),
        _PillField(label: 'Name', controller: nameCtrl, hint: 'Template name'),
        const SizedBox(height: 14),
        _PillField(
          label: 'Notes',
          controller: notesCtrl,
          hint: 'Optional description',
          maxLines: 2,
        ),
        const SizedBox(height: 20),

        // Muscle Group Volume Breakdown Header Card
        exercisesAsync.maybeWhen(
          data: (rows) =>
              _MuscleGroupHeaderCard(exercises: rows, catalog: catalog),
          orElse: () => const SizedBox.shrink(),
        ),

        // The label used to be centred in a Stack under the controls, so the
        // two collided on narrow screens. A Row gives each its own space.
        Row(
          children: [
            Expanded(
              child: Text(
                'EXERCISES',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.secondary,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            if ((exercisesAsync.asData?.value.length ?? 0) > 1) ...[
              TemplateReorderPill(onTap: () => _reorder(catalog)),
              const SizedBox(width: 8),
            ],
            _SetsCountChip(
              label: 'Sets',
              count: _defaultTargetSets,
              onTap: () async {
                final chosen = await _pickSetCount(
                  context,
                  current: _defaultTargetSets,
                  title: 'Default Sets For New Exercises',
                );
                if (chosen != null && chosen > 0) {
                  setState(() => _defaultTargetSets = chosen.clamp(1, 50));
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        TemplateAddExerciseButton(onTap: _addExercises),
        const SizedBox(height: 12),
        exercisesAsync.when(
          data: (rows) {
            if (rows.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.fitness_center_outlined,
                      size: 40,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No exercises yet',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap Add Exercise to build your template',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              );
            }
            final supersets = ref.read(templateSupersetsRepositoryProvider);
            return Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  _card(rows[i], catalog, repo),
                  if (i + 1 < rows.length)
                    TemplateSupersetLink(
                      linked: _isLinked(rows[i], rows[i + 1]),
                      onTap: () => _isLinked(rows[i], rows[i + 1])
                          ? supersets.unlinkFromNextExercise(
                              template.id,
                              rows[i].id,
                            )
                          : _linkWithNext(rows[i].id),
                    ),
                ],
                TemplateAddExerciseButton(onTap: _addExercises),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => HxLoadError(e),
        ),
      ],
    );
  }

  Future<void> _linkWithNext(int templateExerciseId) async {
    final notices = AppNotice.of(context);
    final linked = await ref
        .read(templateSupersetsRepositoryProvider)
        .linkWithNextExercise(widget.template.id, templateExerciseId);
    if (!linked) {
      notices.show('A superset holds up to $maxSupersetMembers exercises.');
    }
  }

  /// Linked exercises move together, as in a running workout.
  Future<void> _reorder(List<ExerciseCatalogData> catalog) async {
    FocusScope.of(context).unfocus();
    final repo = ref.read(templatesRepositoryProvider);
    final rows =
        ref.read(templateExercisesProvider(widget.template.id)).valueOrNull ??
        const <TemplateExerciseData>[];
    final order = await ReorderExercisesSheet.show(
      context,
      groups: [
        for (final group in supersetUnits(rows, (te) => te.supersetGroup))
          [
            for (final te in group)
              (
                id: te.id,
                exercise: _exerciseFor(te, catalog),
                equipmentVariant: null,
                workingSets: templateExerciseSetsProvider(te.id).select(
                  (sets) =>
                      sets.valueOrNull?.where((s) => !s.isWarmup).length ?? 0,
                ),
              ),
          ],
      ],
    );
    if (order == null) return;
    await repo.reorderTemplateExercises(widget.template.id, order);
  }

  ExerciseCatalogData _exerciseFor(
    TemplateExerciseData te,
    List<ExerciseCatalogData> catalog,
  ) => catalog.firstWhere(
    (e) => e.id == te.exerciseId,
    orElse: () => _placeholder(te.exerciseId),
  );

  static bool _isLinked(TemplateExerciseData a, TemplateExerciseData b) =>
      a.supersetGroup != null && a.supersetGroup == b.supersetGroup;

  Widget _card(
    TemplateExerciseData te,
    List<ExerciseCatalogData> catalog,
    TemplatesRepository repo,
  ) {
    final currentExercise = _exerciseFor(te, catalog);
    return _TemplateExerciseCard(
      key: ValueKey(te.id),
      te: te,
      exercise: currentExercise,
      onReorder: () => _reorder(catalog),
      onReplace: () async {
        final replacement = await SmartSubstitutionSheet.pickSubstitute(
          context,
          originalExercise: currentExercise,
        );
        if (replacement != null) {
          await repo.replaceTemplateExercise(te.id, replacement.id);
        }
      },
      onRemove: () => repo.removeExerciseFromTemplate(te.id),
    );
  }

  ExerciseCatalogData _placeholder(int id) => ExerciseCatalogData(
    id: id,
    name: '…',
    primaryMuscle: '',
    equipment: '',
    mechanics: '',
    force: '',
    plane: '',
    defaultRestSeconds: 120,
    maxEffortEligibility: 'unsuitable',
    isCustom: false,
    category: 'strength',
    modality: 'barbell',
    cnsScore: 3,
    recoveryImpact: 3,
    loggingMetric: 'weight_reps',
    supportsWeightedBodyweight: false,
    isReviewed: false,
  );
}

// ── Muscle Group Breakdown Header ──────────────────────────────────────────

class _MuscleGroupHeaderCard extends ConsumerWidget {
  final List<TemplateExerciseData> exercises;
  final List<ExerciseCatalogData> catalog;

  const _MuscleGroupHeaderCard({
    required this.exercises,
    required this.catalog,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    // Collect muscle set counts
    final Map<String, int> muscleSetCounts = {};
    int totalWorkingSets = 0;
    int totalWarmupSets = 0;

    for (final te in exercises) {
      final ex = catalog.firstWhere(
        (c) => c.id == te.exerciseId,
        orElse: () => _placeholder(te.exerciseId),
      );
      final muscle = ex.primaryMuscle.trim().isNotEmpty
          ? _normalizeMuscle(ex.primaryMuscle)
          : 'Other';

      final setsAsync = ref.watch(templateExerciseSetsProvider(te.id));
      final sets = setsAsync.asData?.value ?? [];

      if (sets.isNotEmpty) {
        for (final s in sets) {
          if (s.isWarmup) {
            totalWarmupSets++;
          } else {
            totalWorkingSets++;
            muscleSetCounts[muscle] = (muscleSetCounts[muscle] ?? 0) + 1;
          }
        }
      } else {
        final count = te.targetSets > 0 ? te.targetSets : 3;
        totalWorkingSets += count;
        muscleSetCounts[muscle] = (muscleSetCounts[muscle] ?? 0) + count;
      }
    }

    if (exercises.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryContainer.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.fitness_center_outlined,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              // Title and total share the header, so the total sits under
              // the title instead of beside it — side by side they overflowed
              // the card on phone widths.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Muscle Groups / Volume',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    Text(
                      '$totalWorkingSets ${totalWorkingSets == 1 ? 'set' : 'sets'}${totalWarmupSets > 0 ? ' (+$totalWarmupSets warmup)' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in muscleSetCounts.entries)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _muscleEmoji(entry.key),
                        style: const TextStyle(fontSize: 13),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        entry.key,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${entry.value} ${entry.value == 1 ? 'set' : 'sets'}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _normalizeMuscle(String raw) {
    final lower = raw.trim();
    if (lower.isEmpty) return 'Other';
    return lower
        .split(' ')
        .map(
          (w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '',
        )
        .join(' ');
  }

  String _muscleEmoji(String muscle) {
    final m = muscle.toLowerCase();
    if (m.contains('chest')) return '🏋️';
    if (m.contains('back') || m.contains('lat')) return '🪵';
    if (m.contains('shoulder') || m.contains('delt')) return '🛡️';
    if (m.contains('bicep')) return '💪';
    if (m.contains('tricep')) return '⚡';
    if (m.contains('quad') || m.contains('leg') || m.contains('thigh'))
      return '🦵';
    if (m.contains('glute')) return '🍑';
    if (m.contains('hamstring') || m.contains('calf') || m.contains('calves'))
      return '🦵';
    if (m.contains('ab') || m.contains('core')) return '🔥';
    return '🎯';
  }

  ExerciseCatalogData _placeholder(int id) => ExerciseCatalogData(
    id: id,
    name: '…',
    primaryMuscle: '',
    equipment: '',
    mechanics: '',
    force: '',
    plane: '',
    defaultRestSeconds: 120,
    maxEffortEligibility: 'unsuitable',
    isCustom: false,
    category: 'strength',
    modality: 'barbell',
    cnsScore: 3,
    recoveryImpact: 3,
    loggingMetric: 'weight_reps',
    supportsWeightedBodyweight: false,
    isReviewed: false,
  );
}

// ── Interactive Exercise Card with Empty Workout Set Table ─────────────────

class _TemplateExerciseCard extends ConsumerWidget {
  final TemplateExerciseData te;
  final ExerciseCatalogData exercise;
  final VoidCallback onRemove;
  final VoidCallback onReplace;
  final VoidCallback onReorder;

  const _TemplateExerciseCard({
    super.key,
    required this.te,
    required this.exercise,
    required this.onRemove,
    required this.onReplace,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final repo = ref.read(templatesRepositoryProvider);
    final setsAsync = ref.watch(templateExerciseSetsProvider(te.id));

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExerciseArtwork(exercise: exercise, size: 48, radius: 12),
              const SizedBox(width: 12),
              // The name owns the full row: the controls live below it, so a
              // long name wraps instead of being squeezed by icon buttons.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exercise.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${exercise.primaryMuscle}${exercise.equipment.isNotEmpty ? ' • ${exercise.equipment}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _SetsCountChip(
                label: 'Sets',
                count: te.targetSets > 0 ? te.targetSets : 3,
                onTap: () async {
                  final chosen = await _pickSetCount(
                    context,
                    current: te.targetSets > 0 ? te.targetSets : 3,
                    title: 'Number of Sets',
                  );
                  if (chosen != null && chosen > 0) {
                    await repo.updateTemplateExercise(
                      te.id,
                      targetSets: chosen.clamp(1, 50),
                    );
                  }
                },
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Reorder exercises',
                icon: const Icon(Icons.drag_indicator, size: 18),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                visualDensity: VisualDensity.compact,
                onPressed: onReorder,
              ),
              IconButton(
                tooltip: 'Substitute exercise',
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                visualDensity: VisualDensity.compact,
                onPressed: onReplace,
              ),
              IconButton(
                tooltip: 'Remove exercise',
                icon: Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: AppColors.secondary,
                ),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Table header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    'SET',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: _typeColumnWidth,
                  child: Text(
                    'TYPE',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'TARGET KG',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'TARGET REPS',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ),
                const SizedBox(width: 32), // space for delete button
              ],
            ),
          ),
          const Divider(height: 10),
          setsAsync.when(
            data: (sets) {
              if (sets.isEmpty) {
                Future.microtask(() => repo.getTemplateSets(te.id));
                return const SizedBox(
                  height: 32,
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < sets.length; i++)
                    _TemplateSetRow(
                      key: ValueKey(sets[i].id),
                      index: i + 1,
                      set: sets[i],
                      onUpdateSetType: (selection) {
                        if (selection.delete) {
                          repo.deleteTemplateSet(sets[i].id);
                        } else if (selection.isWarmup == true) {
                          repo.updateTemplateSet(
                            sets[i].id,
                            isWarmup: true,
                            setType: SetType.standard.id,
                            clearMetaJson: true,
                          );
                        } else {
                          repo.updateTemplateSet(
                            sets[i].id,
                            isWarmup: false,
                            setType: selection.type.id,
                            setTypeMetaJson: selection.metaJson,
                            clearMetaJson: selection.metaJson == null,
                          );
                        }
                      },
                      onUpdateWeight: (kg) => repo.updateTemplateSet(
                        sets[i].id,
                        targetWeightKg: kg,
                        clearWeight: kg == null,
                      ),
                      onUpdateReps: (reps) => repo.updateTemplateSet(
                        sets[i].id,
                        targetReps: reps,
                        clearReps: reps == null,
                      ),
                      onDelete: () => repo.deleteTemplateSet(sets[i].id),
                    ),
                ],
              );
            },
            loading: () => const SizedBox(
              height: 32,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (e, _) => Text('Error loading sets: $e'),
          ),
          const SizedBox(height: 6),
          Center(
            child: TextButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Set'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => repo.addTemplateSet(templateExerciseId: te.id),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Interactive Set Row (Empty Workout style) ───────────────────────────────

class _TemplateSetRow extends StatefulWidget {
  final int index;
  final TemplateSetData set;
  final Function(SetTypeSelection) onUpdateSetType;
  final Function(double?) onUpdateWeight;
  final Function(int?) onUpdateReps;
  final VoidCallback onDelete;

  const _TemplateSetRow({
    super.key,
    required this.index,
    required this.set,
    required this.onUpdateSetType,
    required this.onUpdateWeight,
    required this.onUpdateReps,
    required this.onDelete,
  });

  @override
  State<_TemplateSetRow> createState() => _TemplateSetRowState();
}

/// Wide enough for a readable name ("Normal", "Warm-up", "Drop") plus arrow.
const double _typeColumnWidth = 76;

/// What the type cell says. Plain words, not the one-letter badge.
String _typeLabel(SetType type, bool isWarmup) {
  if (isWarmup) return 'Warm-up';
  if (type == SetType.standard) return 'Normal';
  return type.label.replaceAll(RegExp(r' Set$'), '');
}

class _TemplateSetRowState extends State<_TemplateSetRow> {
  late final TextEditingController _weightCtrl;
  late final TextEditingController _repsCtrl;
  final _weightFocus = FocusNode();
  final _repsFocus = FocusNode();

  static String _weightText(double? kg) => kg == null || kg <= 0
      ? ''
      : kg.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  static double? _parseWeight(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  @override
  void initState() {
    super.initState();
    _weightCtrl = TextEditingController(
      text: _weightText(widget.set.targetWeightKg),
    );
    _repsCtrl = TextEditingController(
      text: widget.set.targetReps?.toString() ?? '',
    );
  }

  /// A change made elsewhere shows up; one typed here is already on screen.
  /// Writing it back would drop digits typed since, or turn "12,5" around.
  @override
  void didUpdateWidget(covariant _TemplateSetRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final kg = widget.set.targetWeightKg;
    if (oldWidget.set.targetWeightKg != kg &&
        !_weightFocus.hasFocus &&
        _parseWeight(_weightCtrl.text) != kg) {
      _weightCtrl.text = _weightText(kg);
    }
    final reps = widget.set.targetReps;
    if (oldWidget.set.targetReps != reps &&
        !_repsFocus.hasFocus &&
        int.tryParse(_repsCtrl.text.trim()) != reps) {
      _repsCtrl.text = reps?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _repsCtrl.dispose();
    _weightFocus.dispose();
    _repsFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final setType = SetType.fromId(widget.set.setType);
    final isWarmup = widget.set.isWarmup;
    final calPlan = CalisthenicsSetPlan.decode(widget.set.setTypeMetaJson);
    final prescribed = SetPrescriptionMetadata.decode(
      widget.set.setTypeMetaJson,
    );
    final variant =
        calPlan?.variant ?? prescribed['equipmentVariant'] as String?;
    final isAmrap = !isWarmup && prescribed['intent'] == 'amrap';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          // Set index badge
          SizedBox(
            width: 32,
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isWarmup
                      ? context
                            .hxSwap(Colors.orange, (hx) => hx.warning)
                            .withValues(alpha: 0.2)
                      : AppColors.surfaceVariant,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${widget.index}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isWarmup
                        ? context.hxSwap(Colors.orange, hxWarningInk)
                        : AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Set type selector button
          SizedBox(
            width: _typeColumnWidth,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () async {
                final selection = await SetTypeMenu.show(
                  context,
                  current: setType,
                  isWarmup: isWarmup,
                  // Manual workout templates have no SlotRole/program opt-in
                  // context (they're user-authored, not generator slots) —
                  // preserve pre-existing unrestricted behavior here. The
                  // D-11/D-12 gate applies only to generator-materialized
                  // workout exercises (see active_exercise_card.dart).
                  allowAdvancedTechniques: true,
                );
                if (selection != null) {
                  widget.onUpdateSetType(selection);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: isWarmup
                      ? context
                            .hxSwap(Colors.orange, (hx) => hx.warning)
                            .withValues(alpha: 0.15)
                      : (setType != SetType.standard
                            ? AppColors.primary.withValues(alpha: 0.15)
                            : AppColors.surfaceContainer),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isWarmup
                        ? context
                              .hxSwap(Colors.orange, (hx) => hx.warning)
                              .withValues(alpha: 0.4)
                        : (setType != SetType.standard
                              ? AppColors.primary.withValues(alpha: 0.4)
                              : AppColors.outlineVariant.withValues(
                                  alpha: 0.4,
                                )),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        _typeLabel(setType, isWarmup),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isWarmup
                              ? context.hxSwap(Colors.orange, hxWarningInk)
                              : (setType != SetType.standard
                                    ? AppColors.primary
                                    : AppColors.secondary),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 16,
                      color: AppColors.secondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Target Weight input
          Expanded(
            child: TextField(
              controller: _weightCtrl,
              focusNode: _weightFocus,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              decoration: InputDecoration(
                hintText: variant == 'bodyweight' ? 'BW' : 'kg',
                filled: true,
                fillColor: AppColors.surfaceContainer,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 6,
                ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (val) => widget.onUpdateWeight(_parseWeight(val)),
            ),
          ),
          const SizedBox(width: 8),
          // Target Reps input
          Expanded(
            child: TextField(
              controller: _repsCtrl,
              focusNode: _repsFocus,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              decoration: InputDecoration(
                hintText: isAmrap ? 'AMRAP' : 'reps',
                filled: true,
                fillColor: AppColors.surfaceContainer,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 6,
                ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (val) {
                final parsed = int.tryParse(val.trim());
                widget.onUpdateReps(parsed);
              },
            ),
          ),
          const SizedBox(width: 4),
          // Delete set button
          IconButton(
            icon: Icon(Icons.close, size: 16, color: AppColors.secondary),
            onPressed: widget.onDelete,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

// ── Set count picker (item 6) ───────────────────────────────────────────────

/// Small tappable "Sets: N" chip that opens [_pickSetCount].
class _SetsCountChip extends StatelessWidget {
  final String label;
  final int count;
  final VoidCallback onTap;
  const _SetsCountChip({
    required this.label,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Material(
        color: AppColors.primaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text(
              '$label: $count',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dialog for typing an exact set count (e.g. "20" instead of tapping
/// "Add Set" twenty times) — feeds [TemplatesRepository.updateTemplateExercise]
/// or the add-time default.
Future<int?> _pickSetCount(
  BuildContext context, {
  required int current,
  String title = 'Number of Sets',
}) {
  final ctrl = TextEditingController(text: current.toString());
  return showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'e.g. 20'),
        onSubmitted: (v) => Navigator.of(ctx).pop(int.tryParse(v)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(int.tryParse(ctrl.text)),
          child: const Text('Set'),
        ),
      ],
    ),
  );
}

// ── Shared widgets ───────────────────────────────────────────────────────────

class _PillField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  const _PillField({
    required this.label,
    required this.controller,
    required this.hint,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.secondary,
            letterSpacing: 0.8,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: maxLines,
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: AppColors.surfaceContainer,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: AppColors.primary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _FolderChip extends StatelessWidget {
  final String label;
  final String emoji;
  final bool selected;
  final VoidCallback onTap;
  const _FolderChip({
    required this.label,
    required this.emoji,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : AppColors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          '$emoji $label',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected
                ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
                : AppColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
