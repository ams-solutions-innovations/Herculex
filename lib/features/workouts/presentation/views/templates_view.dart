import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/workout_scan/presentation/workout_scan_view.dart';
import 'package:herculex/features/workouts/application/circuits_providers.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/templates_repository.dart';
import 'package:herculex/features/workouts/domain/workout_icon_generator.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_icon_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/views/circuit_builder_view.dart';
import 'package:herculex/features/workouts/presentation/views/template_builder_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';

final _folderColorsProvider =
    NotifierProvider<_FolderColorsNotifier, Map<int, int>>(
      _FolderColorsNotifier.new,
    );

class _FolderColorsNotifier extends Notifier<Map<int, int>> {
  static const _prefsKey = 'herculex.workouts.folder_colors_v1';

  @override
  Map<int, int> build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(_prefsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in decoded.entries)
          if (int.tryParse(entry.key) case final id?)
            if (entry.value is int) id: entry.value as int,
      };
    } catch (_) {
      return const {};
    }
  }

  void setColor(int folderId, int? argb) {
    final next = Map<int, int>.from(state);
    if (argb == null) {
      next.remove(folderId);
    } else {
      next[folderId] = argb;
    }
    state = next;
    final encoded = jsonEncode({
      for (final entry in next.entries) entry.key.toString(): entry.value,
    });
    ref.read(sharedPreferencesProvider).setString(_prefsKey, encoded);
  }
}

final _templateOrderProvider =
    NotifierProvider<_TemplateOrderNotifier, Map<String, List<int>>>(
      _TemplateOrderNotifier.new,
    );

class _TemplateOrderNotifier extends Notifier<Map<String, List<int>>> {
  static const _prefsKey = 'herculex.workouts.template_order_v1';

  @override
  Map<String, List<int>> build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(_prefsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in decoded.entries)
          if (entry.value is List)
            entry.key: [
              for (final item in entry.value as List)
                if (item is int) item,
            ],
      };
    } catch (_) {
      return const {};
    }
  }

  void setOrder(String scopeKey, List<int> ids) {
    final next = Map<String, List<int>>.from(state)..[scopeKey] = ids;
    state = next;
    ref.read(sharedPreferencesProvider).setString(_prefsKey, jsonEncode(next));
  }
}

List<WorkoutTemplateData> _applyTemplateOrder(
  List<WorkoutTemplateData> templates,
  List<int>? order,
) {
  if (order == null || order.isEmpty) return templates;
  final indexById = {for (var i = 0; i < order.length; i++) order[i]: i};
  final sorted = List<WorkoutTemplateData>.from(templates);
  sorted.sort((a, b) {
    final ia = indexById[a.id];
    final ib = indexById[b.id];
    if (ia != null && ib != null) return ia.compareTo(ib);
    if (ia != null) return -1;
    if (ib != null) return 1;
    return a.name.compareTo(b.name);
  });
  return sorted;
}

class TemplatesView extends ConsumerWidget {
  const TemplatesView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final foldersAsync = ref.watch(workoutFoldersProvider);
    final unfiledAsync = ref.watch(workoutTemplatesProvider(null));
    final circuitsAsync = ref.watch(workoutCircuitsProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            _IconPill(
              icon: Icons.create_new_folder_outlined,
              label: 'Folder',
              onTap: () => _createFolder(context, ref),
            ),
            _IconPill(
              icon: Icons.add,
              label: 'Template',
              onTap: () => TemplateBuilderView.show(context),
            ),
            _IconPill(
              icon: Icons.repeat_rounded,
              label: 'Circuit',
              onTap: () => CircuitBuilderView.show(context),
            ),
            _IconPill(
              icon: Icons.photo_library_outlined,
              label: 'Photos',
              onTap: () => context.push(AppRoutes.workoutScan),
            ),
            _IconPill(
              icon: Icons.content_paste,
              label: 'Paste',
              onTap: () => context.push(
                AppRoutes.workoutScan,
                extra: const WorkoutScanArgs(startWithText: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Circuits
        circuitsAsync.when(
          data: (circuits) {
            if (circuits.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CIRCUITS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.secondary,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                HxMasonry(
                  minColumnWidth: 420,
                  maxColumns: 2,
                  gap: 16,
                  children: [
                    for (final c in circuits) _CircuitTile(circuit: c),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            );
          },
          loading: () => const SizedBox.shrink(),
          error: (e, _) => const SizedBox.shrink(),
        ),

        // Folders
        foldersAsync.when(
          data: (folders) {
            if (folders.isEmpty) return const SizedBox.shrink();
            final sortedFolders = [
              ...folders.where((f) => !TemplatesRepository.isArchiveFolder(f)),
              ...folders.where(TemplatesRepository.isArchiveFolder),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FOLDERS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.secondary,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                HxMasonry(
                  minColumnWidth: 150,
                  maxColumns: 4,
                  gap: 12,
                  children: [
                    for (final f in sortedFolders) _FolderTile(folder: f),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            );
          },
          loading: () => const SizedBox.shrink(),
          error: (e, _) => const SizedBox.shrink(),
        ),

        // Unfiled templates
        unfiledAsync.when(
          data: (templates) {
            if (templates.isEmpty) return const SizedBox.shrink();
            final order = ref.watch(
              _templateOrderProvider.select((m) => m['unfiled']),
            );
            final ordered = _applyTemplateOrder(templates, order);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NO FOLDER',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.secondary,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                _AnimatedTemplateList(templates: ordered, scopeKey: 'unfiled'),
              ],
            );
          },
          loading: () => const SizedBox.shrink(),
          error: (e, _) => const SizedBox.shrink(),
        ),

        // Empty state
        if (foldersAsync.asData?.value.isEmpty == true &&
            unfiledAsync.asData?.value.isEmpty == true &&
            circuitsAsync.asData?.value.isEmpty == true)
          _EmptyState(
            onCreateTemplate: () => TemplateBuilderView.show(context),
          ),
      ],
    );
  }

  void _createFolder(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateFolderSheet(ref: ref),
    );
  }
}

/// Text on a folder. One with no colour of its own is painted in the theme's
/// primary, where Sage needs onPrimary.
@visibleForTesting
Color folderArtInk(BuildContext context, {required bool custom}) => custom
    // fixed-colour: art on the user's folder colour
    ? Colors.white
    : context.hxSwap(Colors.white, (hx) => hx.onPrimary);

// ── Folder tile ──────────────────────────────────────────────────────────────

class _FolderTile extends ConsumerWidget {
  final WorkoutFolderData folder;
  const _FolderTile({required this.folder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final templatesAsync = ref.watch(workoutTemplatesProvider(folder.id));
    final count = templatesAsync.asData?.value.length ?? 0;
    final customColor = ref.watch(
      _folderColorsProvider.select((m) => m[folder.id]),
    );
    final accent = customColor != null ? Color(customColor) : hx.primary;
    final folderInk = folderArtInk(context, custom: customColor != null);

    return DragTarget<WorkoutTemplateData>(
      onWillAcceptWithDetails: (details) => details.data.folderId != folder.id,
      onAcceptWithDetails: (details) async {
        Haptics.selection();
        await ref
            .read(templatesRepositoryProvider)
            .updateTemplate(details.data.id, folderId: folder.id);
        if (context.mounted) {
          AppNotice.show(
            context,
            'Moved "${details.data.name}" to ${folder.name}',
            kind: AppNoticeKind.info,
          );
        }
      },
      builder: (context, candidateData, _) {
        final isDropTarget = candidateData.isNotEmpty;
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: AnimatedScale(
            scale: isDropTarget ? 1.03 : 1.0,
            duration: const Duration(milliseconds: 140),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _FolderDetailView(folder: folder),
                  ),
                ),
                onLongPress: () => _showFolderMenu(context, ref),
                child: CustomPaint(
                  painter: _MacOsFolderPainter.solid(
                    accent,
                    highlighted: isDropTarget,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 20, 12, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            // fixed-colour: art on the user's folder colour
                            color: Colors.white.withValues(alpha: 0.24),
                            shape: BoxShape.circle,
                            border: Border.all(
                              // fixed-colour: art on the user's folder colour
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              folder.emoji,
                              style: const TextStyle(fontSize: 17),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                folder.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: folderInk,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                count == 1 ? '1 template' : '$count templates',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: folderInk.withValues(alpha: 0.82),
                                  fontSize: 11.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
          ),
        );
      },
    );
  }

  void _showFolderMenu(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _FolderMenuSheet(folder: folder, ref: ref),
    );
  }
}

class _MacOsFolderPainter extends CustomPainter {
  final Color tabColor;
  final Color sheetColor;
  final Color bodyTopColor;
  final Color bodyBottomColor;
  final Color borderColor;
  final Color highlightColor;
  final Color shadowColor;

  /// Fully colored folder in the given [accent], like a macOS folder icon:
  /// darker back panel and tab, lighter front flap.
  factory _MacOsFolderPainter.solid(Color accent, {bool highlighted = false}) {
    final hsl = HSLColor.fromColor(accent);
    Color shade(double dl) =>
        hsl.withLightness((hsl.lightness + dl).clamp(0.0, 1.0)).toColor();
    return _MacOsFolderPainter(
      tabColor: shade(highlighted ? -0.04 : -0.10),
      // fixed-colour: art on the user's folder colour
      sheetColor: Colors.white.withValues(alpha: 0.88),
      bodyTopColor: shade(highlighted ? 0.14 : 0.09),
      bodyBottomColor: shade(highlighted ? 0.04 : 0.0),
      borderColor: highlighted
          // fixed-colour: art on the user's folder colour
          ? Colors.white.withValues(alpha: 0.9)
          : shade(-0.16).withValues(alpha: 0.7),
      // fixed-colour: art on the user's folder colour
      highlightColor: Colors.white.withValues(alpha: 0.38),
      shadowColor: accent.withValues(alpha: 0.30),
    );
  }

  const _MacOsFolderPainter({
    required this.tabColor,
    required this.sheetColor,
    required this.bodyTopColor,
    required this.bodyBottomColor,
    required this.borderColor,
    required this.highlightColor,
    required this.shadowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const tabHeight = 10.0;
    const radius = 14.0;
    final w = size.width;
    final h = size.height;
    final tabWidth = (w * 0.42).clamp(56.0, 96.0);

    final backPath = Path()
      ..moveTo(0, radius)
      ..arcToPoint(
        const Offset(radius, 0),
        radius: const Radius.circular(radius),
      )
      ..lineTo(tabWidth - 14, 0)
      ..cubicTo(
        tabWidth - 3,
        0,
        tabWidth - 1,
        tabHeight,
        tabWidth + 8,
        tabHeight,
      )
      ..lineTo(w - radius, tabHeight)
      ..arcToPoint(
        Offset(w, tabHeight + radius),
        radius: const Radius.circular(radius),
      )
      ..lineTo(w, h - radius)
      ..arcToPoint(Offset(w - radius, h), radius: const Radius.circular(radius))
      ..lineTo(radius, h)
      ..arcToPoint(Offset(0, h - radius), radius: const Radius.circular(radius))
      ..close();

    // Soft ambient shadow behind the folder silhouette.
    final shadowPaint = Paint()
      ..color = shadowColor
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.save();
    canvas.translate(0, 3);
    canvas.drawPath(backPath, shadowPaint);
    canvas.restore();

    // Back folder flap + tab.
    canvas.drawPath(backPath, Paint()..color = tabColor);

    // Subtle document sheet peeking out below the tab.
    final sheetRect = RRect.fromLTRBR(
      10,
      tabHeight + 2,
      w - 10,
      tabHeight + 10,
      const Radius.circular(5),
    );
    canvas.drawRRect(sheetRect, Paint()..color = sheetColor);

    // Front folder body with subtle vertical gradient.
    final frontTop = tabHeight + 5;
    final frontRect = RRect.fromLTRBR(
      0,
      frontTop,
      w,
      h,
      const Radius.circular(radius),
    );
    final frontPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [bodyTopColor, bodyBottomColor],
      ).createShader(Rect.fromLTRB(0, frontTop, w, h));
    canvas.drawRRect(frontRect, frontPaint);

    // Top inner sheen on the front flap.
    canvas.drawLine(
      Offset(radius, frontTop + 0.75),
      Offset(w - radius, frontTop + 0.75),
      Paint()
        ..color = highlightColor
        ..strokeWidth = 1.0,
    );

    // Crisp outer border around the folder silhouette.
    canvas.drawPath(
      backPath,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );
  }

  @override
  bool shouldRepaint(covariant _MacOsFolderPainter oldDelegate) {
    return oldDelegate.tabColor != tabColor ||
        oldDelegate.sheetColor != sheetColor ||
        oldDelegate.bodyTopColor != bodyTopColor ||
        oldDelegate.bodyBottomColor != bodyBottomColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.highlightColor != highlightColor ||
        oldDelegate.shadowColor != shadowColor;
  }
}

// ── Template tile ────────────────────────────────────────────────────────────

/// Single- or two-column list of template pills on fixed-height rows. While one
/// pill is dragged over another, the others glide into their new slots.
class _AnimatedTemplateList extends ConsumerStatefulWidget {
  final List<WorkoutTemplateData> templates;
  final String scopeKey;
  const _AnimatedTemplateList({
    required this.templates,
    required this.scopeKey,
  });

  @override
  ConsumerState<_AnimatedTemplateList> createState() =>
      _AnimatedTemplateListState();
}

class _AnimatedTemplateListState extends ConsumerState<_AnimatedTemplateList> {
  static const _rowExtent = 76.0;
  static const _columnGap = 16.0;

  /// Order while a drag is in progress; null otherwise.
  List<int>? _live;

  void _hover(WorkoutTemplateData dragged, WorkoutTemplateData target) {
    final live = _live;
    if (live == null) return;
    final from = live.indexOf(dragged.id);
    final to = live.indexOf(target.id);
    if (from == -1 || to == -1 || from == to) return;
    Haptics.selection();
    setState(() {
      final next = List<int>.of(live)
        ..removeAt(from)
        ..insert(to, dragged.id);
      _live = next;
    });
  }

  void _finishDrag() {
    final live = _live;
    if (live == null) return;
    ref.read(_templateOrderProvider.notifier).setOrder(widget.scopeKey, live);
    setState(() => _live = null);
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final t in widget.templates) t.id: t};
    final ids = _live != null
        ? [
            for (final id in _live!)
              if (byId.containsKey(id)) id,
          ]
        : [for (final t in widget.templates) t.id];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 860 ? 2 : 1;
        final itemWidth =
            (constraints.maxWidth - (cols - 1) * _columnGap) / cols;
        final rows = (ids.length + cols - 1) ~/ cols;
        return SizedBox(
          height: rows * _rowExtent,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < ids.length; i++)
                AnimatedPositioned(
                  key: ValueKey(ids[i]),
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: (i % cols) * (itemWidth + _columnGap),
                  top: (i ~/ cols) * _rowExtent,
                  width: itemWidth,
                  height: _rowExtent,
                  child: _TemplateTile(
                    template: byId[ids[i]]!,
                    onDragStarted: () =>
                        setState(() => _live = List<int>.of(ids)),
                    onDragEnded: _finishDrag,
                    onHoverOver: _hover,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TemplateTile extends ConsumerWidget {
  final WorkoutTemplateData template;
  final VoidCallback? onDragStarted;
  final VoidCallback? onDragEnded;
  final void Function(WorkoutTemplateData dragged, WorkoutTemplateData target)?
  onHoverOver;
  const _TemplateTile({
    required this.template,
    this.onDragStarted,
    this.onDragEnded,
    this.onHoverOver,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final exercisesAsync = ref.watch(templateExercisesProvider(template.id));
    final count = exercisesAsync.asData?.value.length ?? 0;
    final templateIcon = WorkoutIconGenerator.resolveTemplateIcon(
      storedIcon: template.icon,
      templateName: template.name,
    );

    Widget buildPill({bool highlighted = false, bool isDragging = false}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: HxRadius.pillAll,
          onTap: isDragging ? null : () => _startOrEdit(context, ref),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: hx.surfaceContainerLowest,
              borderRadius: HxRadius.pillAll,
              border: Border.all(
                width: highlighted ? 2 : 1.25,
                color: highlighted
                    ? hx.primary
                    : hx.primary.withValues(alpha: hx.isDark ? 0.28 : 0.18),
              ),
              boxShadow: [
                BoxShadow(
                  color: theme.colorScheme.shadow.withValues(
                    alpha: isDragging ? 0.18 : (hx.isDark ? 0.22 : 0.06),
                  ),
                  blurRadius: isDragging ? 20 : 14,
                  offset: Offset(0, isDragging ? 8 : 4),
                ),
              ],
            ),
            child: Row(
              children: [
                WorkoutIconBadge(
                  icon: templateIcon,
                  size: 44,
                  fontSize: 22,
                  circular: true,
                  tooltip: 'Change template icon',
                  onTap: isDragging
                      ? null
                      : () async {
                          final picked = await WorkoutIconPickerSheet.show(
                            context,
                            currentIcon: templateIcon,
                            title: 'Template Icon',
                            subtitle: template.name,
                          );
                          if (picked != null) {
                            await ref
                                .read(templatesRepositoryProvider)
                                .updateTemplate(template.id, icon: picked);
                          }
                        },
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        template.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        count == 1 ? '1 exercise' : '$count exercises',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Start',
                    style: TextStyle(
                      color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  icon: Icon(Icons.more_vert, size: 20, color: hx.secondary),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Template options',
                  onPressed: isDragging ? null : () => _showMenu(context, ref),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final draggable = LongPressDraggable<WorkoutTemplateData>(
          data: template,
          hapticFeedbackOnStart: true,
          onDragStarted: onDragStarted,
          onDragEnd: (_) => onDragEnded?.call(),
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: constraints.maxWidth,
              child: Opacity(opacity: 0.94, child: buildPill(isDragging: true)),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: buildPill()),
          child: buildPill(),
        );

        if (onHoverOver == null) return draggable;

        return DragTarget<WorkoutTemplateData>(
          onWillAcceptWithDetails: (details) {
            if (details.data.id == template.id) return false;
            onHoverOver!(details.data, template);
            return true;
          },
          onMove: (details) => onHoverOver!(details.data, template),
          builder: (context, candidateData, _) => draggable,
        );
      },
    );
  }

  void _startOrEdit(BuildContext context, WidgetRef ref) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _TemplateDetailView(template: template),
      ),
    );
  }

  void _showMenu(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _TemplateMenuSheet(template: template, ref: ref),
    );
  }
}

// ── Circuit tile ────────────────────────────────────────────────────────────

class _CircuitTile extends ConsumerWidget {
  final WorkoutCircuitData circuit;
  const _CircuitTile({required this.circuit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final exercisesAsync = ref.watch(circuitExercisesProvider(circuit.id));
    final count = exercisesAsync.asData?.value.length ?? 0;

    final restFormatted = circuit.restSeconds >= 60
        ? '${circuit.restSeconds ~/ 60}m${circuit.restSeconds % 60 > 0 ? ' ${circuit.restSeconds % 60}s' : ''}'
        : '${circuit.restSeconds}s';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: HxRadius.pillAll,
        onTap: () => _startOrEdit(context, ref),
        onLongPress: () => _showMenu(context, ref),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
          decoration: BoxDecoration(
            color: hx.surfaceContainerLowest,
            borderRadius: HxRadius.pillAll,
            border: Border.all(
              width: 1.25,
              color: hx.primary.withValues(alpha: hx.isDark ? 0.30 : 0.22),
            ),
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.shadow.withValues(
                  alpha: hx.isDark ? 0.22 : 0.06,
                ),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: hx.primaryContainer.withValues(alpha: 0.4),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.repeat_rounded, size: 22, color: hx.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            circuit.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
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
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'CIRCUIT',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$count ${count == 1 ? 'exercise' : 'exercises'} • ${circuit.rounds} rounds • $restFormatted pause',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Start',
                  style: TextStyle(
                    color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _startOrEdit(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _CircuitActionSheet(circuit: circuit, ref: ref),
    );
  }

  void _showMenu(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _CircuitMenuSheet(circuit: circuit, ref: ref),
    );
  }
}

class _CircuitActionSheet extends StatelessWidget {
  final WorkoutCircuitData circuit;
  final WidgetRef ref;
  const _CircuitActionSheet({required this.circuit, required this.ref});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.bottomSheetTheme.backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.outlineVariant.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            circuit.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${circuit.rounds} rounds • ${circuit.restSeconds}s rest between rounds',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.secondary,
            ),
          ),
          const SizedBox(height: 20),
          if (ref.read(platformCapabilitiesProvider).hasLiveWorkout) ...[
            _SheetAction(
              icon: Icons.play_arrow_rounded,
              label: 'Start Circuit Workout',
              color: AppColors.primary,
              onTap: () async {
                Navigator.pop(context);
                final repo = ref.read(circuitsRepositoryProvider);
                await repo.startSessionFromCircuit(circuit.id);
              },
            ),
            const SizedBox(height: 8),
          ],
          _SheetAction(
            icon: Icons.edit_outlined,
            label: 'Edit Circuit',
            onTap: () {
              Navigator.pop(context);
              CircuitBuilderView.show(context, existing: circuit);
            },
          ),
        ],
      ),
    );
  }
}

class _CircuitMenuSheet extends StatelessWidget {
  final WorkoutCircuitData circuit;
  final WidgetRef ref;
  const _CircuitMenuSheet({required this.circuit, required this.ref});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.bottomSheetTheme.backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.outlineVariant.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          _SheetAction(
            icon: Icons.edit_outlined,
            label: 'Edit Circuit',
            onTap: () {
              Navigator.pop(context);
              CircuitBuilderView.show(context, existing: circuit);
            },
          ),
          const SizedBox(height: 8),
          _SheetAction(
            icon: Icons.delete_outline,
            label: 'Delete Circuit',
            color: context.hxSwap(Colors.redAccent, (hx) => hx.danger),
            onTap: () async {
              Navigator.pop(context);
              await ref
                  .read(circuitsRepositoryProvider)
                  .deleteCircuit(circuit.id);
            },
          ),
        ],
      ),
    );
  }
}

// ── Folder detail view ───────────────────────────────────────────────────────

class _FolderDetailView extends ConsumerWidget {
  final WorkoutFolderData folder;
  const _FolderDetailView({required this.folder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final templatesAsync = ref.watch(workoutTemplatesProvider(folder.id));

    return HxScreenShell(
      title: '${folder.emoji} ${folder.name}',
      actions: [
        IconButton(
          icon: Icon(Icons.add_circle, color: AppColors.primary),
          onPressed: () =>
              TemplateBuilderView.show(context, initialFolderId: folder.id),
        ),
      ],
      children: [
        templatesAsync.when(
          data: (templates) => templates.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.folder_open,
                        size: 48,
                        color: AppColors.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No templates yet',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tap + to add a template to this folder',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                )
              : Builder(
                  builder: (context) {
                    final scopeKey = 'folder_${folder.id}';
                    final order = ref.watch(
                      _templateOrderProvider.select((m) => m[scopeKey]),
                    );
                    final ordered = _applyTemplateOrder(templates, order);
                    return _AnimatedTemplateList(
                      templates: ordered,
                      scopeKey: scopeKey,
                    );
                  },
                ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: HxLoadError(e)),
        ),
      ],
    );
  }
}

// ── Action / menu sheets ─────────────────────────────────────────────────────

class _TemplateMenuSheet extends StatelessWidget {
  final WorkoutTemplateData template;
  final WidgetRef ref;
  const _TemplateMenuSheet({required this.template, required this.ref});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.bottomSheetTheme.backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.outlineVariant.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          _SheetAction(
            icon: Icons.edit_outlined,
            label: 'Edit',
            onTap: () {
              Navigator.pop(context);
              TemplateBuilderView.show(context, existing: template);
            },
          ),
          const SizedBox(height: 8),
          _SheetAction(
            icon: Icons.copy_rounded,
            label: 'Duplicate and edit',
            onTap: () {
              final nav = Navigator.of(context);
              nav.pop();
              unawaited(
                TemplateBuilderView.duplicate(nav.context, ref, template),
              );
            },
          ),
          const SizedBox(height: 8),
          _SheetAction(
            icon: Icons.drive_file_move_outline,
            label: 'Move',
            onTap: () {
              final nav = Navigator.of(context);
              nav.pop();
              showModalBottomSheet(
                context: nav.context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) =>
                    _MoveTemplateSheet(template: template, ref: ref),
              );
            },
          ),
          const SizedBox(height: 8),
          _SheetAction(
            icon: Icons.delete_outline,
            label: 'Delete',
            color: context.hxSwap(Colors.redAccent, (hx) => hx.danger),
            onTap: () async {
              Navigator.pop(context);
              await ref
                  .read(templatesRepositoryProvider)
                  .deleteTemplate(template.id);
            },
          ),
        ],
      ),
    );
  }
}

/// Lets a template be moved into any folder, or back out to "No folder".
class _MoveTemplateSheet extends StatelessWidget {
  final WorkoutTemplateData template;
  final WidgetRef ref;
  const _MoveTemplateSheet({required this.template, required this.ref});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final folders = ref.read(workoutFoldersProvider).valueOrNull ?? const [];
    final targets = <({int? id, String emoji, String name})>[
      if (template.folderId != null) (id: null, emoji: '📂', name: 'No folder'),
      for (final f in folders)
        if (f.id != template.folderId) (id: f.id, emoji: f.emoji, name: f.name),
    ];

    return Container(
      decoration: BoxDecoration(
        color: theme.bottomSheetTheme.backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.outlineVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Move "${template.name}" to',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            if (targets.isEmpty)
              Text(
                'No other folders yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.secondary,
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final t in targets) ...[
                      _SheetAction(
                        icon: t.id == null
                            ? Icons.folder_off_outlined
                            : Icons.folder_outlined,
                        label: t.id == null ? t.name : '${t.emoji}  ${t.name}',
                        onTap: () async {
                          Navigator.pop(context);
                          final repo = ref.read(templatesRepositoryProvider);
                          if (t.id == null) {
                            await repo.updateTemplate(
                              template.id,
                              clearFolder: true,
                            );
                          } else {
                            await repo.updateTemplate(
                              template.id,
                              folderId: t.id,
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FolderMenuSheet extends StatelessWidget {
  final WorkoutFolderData folder;
  final WidgetRef ref;
  const _FolderMenuSheet({required this.folder, required this.ref});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.bottomSheetTheme.backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.outlineVariant.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '${folder.emoji} ${folder.name}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),
          _SheetAction(
            icon: Icons.palette_outlined,
            label: 'Customize icon & color',
            onTap: () {
              final nav = Navigator.of(context);
              nav.pop();
              showModalBottomSheet(
                context: nav.context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => _CustomizeFolderSheet(folder: folder, ref: ref),
              );
            },
          ),
          if (!TemplatesRepository.isArchiveFolder(folder)) ...[
            const SizedBox(height: 8),
            _SheetAction(
              icon: Icons.delete_outline,
              label: 'Delete folder',
              color: context.hxSwap(Colors.redAccent, (hx) => hx.danger),
              onTap: () async {
                Navigator.pop(context);
                await ref
                    .read(templatesRepositoryProvider)
                    .deleteFolder(folder.id);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _CustomizeFolderSheet extends StatefulWidget {
  final WorkoutFolderData folder;
  final WidgetRef ref;
  const _CustomizeFolderSheet({required this.folder, required this.ref});

  @override
  State<_CustomizeFolderSheet> createState() => _CustomizeFolderSheetState();
}

class _CustomizeFolderSheetState extends State<_CustomizeFolderSheet> {
  late String _emoji = widget.folder.emoji;
  late int? _colorValue = widget.ref.read(
    _folderColorsProvider,
  )[widget.folder.id];

  static const _emojis = [
    '📦',
    '🗄️',
    '📁',
    '💪',
    '🏋️',
    '🔥',
    '⚡',
    '🦵',
    '🏃',
    '🧘',
    '🎯',
    '🥇',
    '📋',
  ];

  static const _palette = <int?>[
    null, // Default theme color
    0xFF3E9CFA, // macOS Blue
    0xFF5E5CE6, // Indigo
    0xFFAF52DE, // Purple
    0xFFFF2D55, // Pink
    0xFFFF453A, // Red
    0xFFFF9F0A, // Orange
    0xFF30D158, // Emerald
    0xFF40CBE0, // Teal
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final accent = _colorValue != null ? Color(_colorValue!) : hx.primary;
    final folderInk = folderArtInk(context, custom: _colorValue != null);

    return Container(
      decoration: BoxDecoration(
        color: theme.bottomSheetTheme.backgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.outlineVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Customize Folder',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          // Live macOS folder preview
          Center(
            child: SizedBox(
              width: 190,
              child: CustomPaint(
                painter: _MacOsFolderPainter.solid(accent),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 20, 12, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          // fixed-colour: art on the user's folder colour
                          color: Colors.white.withValues(alpha: 0.24),
                          shape: BoxShape.circle,
                          border: Border.all(
                            // fixed-colour: art on the user's folder colour
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Center(
                          child: Text(
                            _emoji,
                            style: const TextStyle(fontSize: 17),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.folder.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: folderInk,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'ICON',
            style: theme.textTheme.labelSmall?.copyWith(
              color: hx.secondary,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _emojis)
                GestureDetector(
                  onTap: () => setState(() => _emoji = e),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _emoji == e
                          ? accent.withValues(alpha: 0.2)
                          : hx.surfaceContainer,
                      shape: BoxShape.circle,
                      border: _emoji == e
                          ? Border.all(color: accent, width: 2)
                          : null,
                    ),
                    child: Center(
                      child: Text(e, style: const TextStyle(fontSize: 19)),
                    ),
                  ),
                ),
              GestureDetector(
                onTap: () async {
                  final picked = await WorkoutIconPickerSheet.show(
                    context,
                    currentIcon: _emoji,
                    title: 'Folder Icon',
                    subtitle: widget.folder.name,
                  );
                  if (picked != null && mounted) {
                    setState(() => _emoji = picked);
                  }
                },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: hx.surfaceContainer,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: hx.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Icon(Icons.add, size: 18, color: hx.secondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'COLOR',
            style: theme.textTheme.labelSmall?.copyWith(
              color: hx.secondary,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final argb in _palette)
                GestureDetector(
                  onTap: () => setState(() => _colorValue = argb),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: argb != null ? Color(argb) : hx.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _colorValue == argb
                            ? hx.onSurface
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: _colorValue == argb
                        // fixed-colour: tick on the swatch the user picked
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () async {
                Navigator.pop(context);
                await widget.ref
                    .read(templatesRepositoryProvider)
                    .renameFolder(
                      widget.folder.id,
                      name: widget.folder.name,
                      emoji: _emoji,
                    );
                widget.ref
                    .read(_folderColorsProvider.notifier)
                    .setColor(widget.folder.id, _colorValue);
              },
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
              child: const Text(
                'Save',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateFolderSheet extends StatefulWidget {
  final WidgetRef ref;
  const _CreateFolderSheet({required this.ref});

  @override
  State<_CreateFolderSheet> createState() => _CreateFolderSheetState();
}

class _CreateFolderSheetState extends State<_CreateFolderSheet> {
  final _name = TextEditingController();
  String _emoji = '💪';
  static const _emojis = [
    '💪',
    '🏋️',
    '🔥',
    '⚡',
    '🦵',
    '🏃',
    '🧘',
    '🎯',
    '🥇',
    '📋',
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: theme.bottomSheetTheme.backgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.outlineVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'New Folder',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: _emojis
                  .map(
                    (e) => GestureDetector(
                      onTap: () => setState(() => _emoji = e),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _emoji == e
                              ? AppColors.primary.withValues(alpha: 0.15)
                              : AppColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _emoji == e
                                ? AppColors.primary
                                : Colors.transparent,
                          ),
                        ),
                        child: Center(
                          child: Text(e, style: const TextStyle(fontSize: 20)),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Folder name',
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
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: AppColors.primary, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: context.hxSwap(
                    Colors.white,
                    (hx) => hx.onPrimary,
                  ),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () async {
                  final name = _name.text.trim();
                  if (name.isEmpty) return;
                  await widget.ref
                      .read(templatesRepositoryProvider)
                      .createFolder(name: name, emoji: _emoji);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text(
                  'Create Folder',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Empty state ──────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final VoidCallback onCreateTemplate;
  const _EmptyState({required this.onCreateTemplate});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: AppColors.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Column(
          children: [
            HxEmptyFigure(
              doodle: HxDoodleId.squatDay,
              icon: Icons.folder_copy_outlined,
              iconSize: 48,
              iconColor: AppColors.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'No templates yet',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Save your go-to workouts as templates and organise them into folders.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Create first template'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: context.hxSwap(
                  Colors.white,
                  (hx) => hx.onPrimary,
                ),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              onPressed: onCreateTemplate,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shared widgets ───────────────────────────────────────────────────────────

class _IconPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _IconPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: AppColors.primary),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 14),
            Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Template detail ──────────────────────────────────────────────────────────

/// Read-only overview of a template with an edit button and a start button.
class _TemplateDetailView extends ConsumerWidget {
  final WorkoutTemplateData template;
  const _TemplateDetailView({required this.template});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // Keep the header fresh after the user edits the template.
    final current = ref
        .watch(templatesRepositoryProvider)
        .watchTemplates(folderId: -1);
    return StreamBuilder<List<WorkoutTemplateData>>(
      stream: current,
      builder: (context, snap) {
        final t =
            snap.data?.where((e) => e.id == template.id).firstOrNull ??
            template;
        final exercises =
            ref.watch(templateExercisesProvider(t.id)).asData?.value ?? [];
        final catalog =
            ref
                .watch(exerciseCatalogProvider(const ExerciseCatalogFilter()))
                .asData
                ?.value ??
            [];
        final icon = WorkoutIconGenerator.resolveTemplateIcon(
          storedIcon: t.icon,
          templateName: t.name,
        );
        return Scaffold(
          appBar: AppBar(
            title: Text('$icon  ${t.name}'),
            actions: [
              IconButton(
                icon: const Icon(Icons.copy_rounded),
                tooltip: 'Duplicate and edit',
                onPressed: () => TemplateBuilderView.duplicate(context, ref, t),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edit template',
                onPressed: () => TemplateBuilderView.show(context, existing: t),
              ),
            ],
          ),
          body: exercises.isEmpty
              ? Center(
                  child: Text(
                    'No exercises yet',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  children: [
                    if ((t.notes ?? '').trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          t.notes!,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    for (final te in exercises)
                      _TemplateDetailExercise(
                        te: te,
                        name:
                            catalog
                                .where((c) => c.id == te.exerciseId)
                                .firstOrNull
                                ?.name ??
                            '…',
                        muscle:
                            catalog
                                .where((c) => c.id == te.exerciseId)
                                .firstOrNull
                                ?.primaryMuscle ??
                            '',
                      ),
                  ],
                ),
          floatingActionButton:
              ref.read(platformCapabilitiesProvider).hasLiveWorkout
              ? FloatingActionButton.extended(
                  onPressed: () async {
                    Navigator.pop(context);
                    await ref
                        .read(templatesRepositoryProvider)
                        .startSessionFromTemplate(t.id);
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start Workout'),
                )
              : null,
        );
      },
    );
  }
}

class _TemplateDetailExercise extends ConsumerWidget {
  final TemplateExerciseData te;
  final String name;
  final String muscle;
  const _TemplateDetailExercise({
    required this.te,
    required this.name,
    required this.muscle,
  });

  String _setLine(TemplateSetData s, int i) {
    final reps = s.targetReps != null
        ? '${s.targetReps}'
        : (s.targetRepsMin != null && s.targetRepsMax != null)
        ? '${s.targetRepsMin}-${s.targetRepsMax}'
        : '–';
    final w = s.targetWeightKg;
    final weight = w == null
        ? ''
        : ' × ${w == w.roundToDouble() ? w.toInt() : w} kg';
    final tag = s.isWarmup ? ' (warm-up)' : '';
    return '${i + 1}.  $reps reps$weight$tag';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sets = ref.watch(templateExerciseSetsProvider(te.id)).asData?.value;
    final lines = (sets != null && sets.isNotEmpty)
        ? [for (var i = 0; i < sets.length; i++) _setLine(sets[i], i)]
        : [
            '${te.targetSets} sets'
                '${te.targetRepsMin != null ? ' × ${te.targetRepsMin}${te.targetRepsMax != null && te.targetRepsMax != te.targetRepsMin ? '-${te.targetRepsMax}' : ''} reps' : ''}',
          ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.hx.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: context.hx.primary.withValues(alpha: 0.18),
          width: 1.25,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (muscle.isNotEmpty)
            Text(
              muscle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondary,
              ),
            ),
          const SizedBox(height: 8),
          for (final l in lines) Text(l, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
