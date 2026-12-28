import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_top_tabs.dart';
import 'package:herculex/design_system/motion/hx_burst.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/programs/domain/session_completion.dart';
import 'package:herculex/features/programs/presentation/widgets/session_tile.dart';
import 'package:herculex/features/training_coaching/presentation/widgets/training_coaching_panel.dart';
import 'package:herculex/features/workout_report/application/workout_report_providers.dart';
import 'package:herculex/features/workout_report/presentation/workout_report_card.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/domain/circuit_stats.dart';
import 'package:herculex/features/workouts/domain/session_summary.dart';
import 'package:herculex/features/workouts/presentation/sheets/workout_icon_picker_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/fullscreen_workout_kit.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_heart_card.dart';
import 'package:herculex/features/workouts/presentation/widgets/workout_icon_badge.dart';
import 'package:herculex/services/ai/pending_ai_scan_service.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

part 'workout_finish_view/_cards.part.dart';
part 'workout_finish_view/_photo.part.dart';
part 'workout_finish_view/_share.part.dart';
part 'workout_finish_view/_summary.part.dart';

/// Background options for the shareable card (§2).
enum ShareCardBackground {
  dark('Dark'),
  light('Light'),
  transparent('Transparent');

  const ShareCardBackground(this.label);
  final String label;
}

/// Celebratory end-of-workout screen. Everything is centred on the vertical
/// axis; the stats stagger in behind a check-mark burst, and the card can be
/// exported as an image to share.
class WorkoutFinishView extends ConsumerStatefulWidget {
  final int sessionId;
  const WorkoutFinishView({super.key, required this.sessionId});

  /// Pushes the finish screen over the current route. Awaits so callers can
  /// pop back to the workouts landing afterwards.
  static Future<void> show(BuildContext context, int sessionId) {
    return Navigator.of(context).push<void>(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, _, _) => WorkoutFinishView(sessionId: sessionId),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.94, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  ConsumerState<WorkoutFinishView> createState() => _WorkoutFinishViewState();
}

class _WorkoutFinishViewState extends ConsumerState<WorkoutFinishView>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  bool _introStarted = false;
  Timer? _xpTimer;

  // A light card is the calm default and matches what is most useful in a
  // social share. The other treatments are offered in the share preview.
  ShareCardBackground _background = ShareCardBackground.light;
  bool _sharing = false;
  bool _syncingHealth = false;
  bool? _healthSyncSuccess;

  @override
  void initState() {
    super.initState();
    Haptics.success();
    // Defer XP write until after the entrance animation settles so SQLite /
    // Riverpod invalidations do not contend with the opening transition.
    _xpTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) _awardWorkoutXp();
    });
  }

  Future<void> _awardWorkoutXp() async {
    try {
      final session = await ref.read(
        workoutSessionProvider(widget.sessionId).future,
      );
      if (!mounted) return;
      final db = ref.read(appDatabaseProvider);
      final countRow = await db
          .customSelect(
            'SELECT COUNT(*) AS c FROM workout_sessions '
            'WHERE ended_at IS NOT NULL AND deleted_at IS NULL',
          )
          .getSingle();
      final totalCompleted = countRow.read<int>('c');
      if (!mounted) return;
      await ref
          .read(gamificationServiceProvider)
          .onWorkoutFinished(
            sessionId: session.id,
            workoutName: session.name ?? 'Workout',
            startedAt: session.startedAt,
            endedAt: session.endedAt ?? session.startedAt,
            totalCompletedWorkouts: totalCompleted,
          );
    } catch (_) {
      // XP is a non-critical local enhancement; the finish screen remains
      // usable if a database or preference read cannot complete.
    }
  }

  @override
  void dispose() {
    _xpTimer?.cancel();
    _intro.dispose();
    super.dispose();
  }

  /// Fades and slides one block in, [order] steps after the burst.
  Widget _staggered(int order, Widget child) {
    final start = (0.25 + order * 0.11).clamp(0.0, 0.9);
    final anim = CurvedAnimation(
      parent: _intro,
      curve: Interval(
        start,
        (start + 0.35).clamp(0.0, 1.0),
        curve: Curves.easeOutCubic,
      ),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (_, c) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - anim.value)),
          child: c,
        ),
      ),
      child: child,
    );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final notices = AppNotice.of(context);
    try {
      await ref
          .read(pendingAiScanServiceProvider)
          .setPendingContext(
            PendingAiScanContext(
              type: AiScanContextType.workoutPhoto,
              extra: {'sessionId': widget.sessionId},
            ),
          );
      final picker = ImagePicker();
      final image = await pickOrExplain(
        notices,
        () => picker.pickImage(
          source: source,
          maxWidth: 1200,
          maxHeight: 1200,
          imageQuality: 85,
        ),
      );
      await ref.read(pendingAiScanServiceProvider).clearPendingContext();
      if (image == null) return;
      Haptics.selection();
      final relativePath = await LocalPhotoStore.savePickedPhoto(
        File(image.path),
        folder: LocalPhotoStore.workoutPhotosFolder,
      );
      await ref
          .read(workoutsRepositoryProvider)
          .updateSessionPhoto(widget.sessionId, relativePath);
      ref.invalidate(sessionSummaryProvider(widget.sessionId));
      ref.invalidate(workoutSessionProvider(widget.sessionId));
    } catch (_) {
      if (mounted) {
        AppNotice.show(
          context,
          'Could not save workout photo. Please try another image.',
          kind: AppNoticeKind.error,
        );
      }
    }
  }

  Future<void> _openSharePreview(SessionSummary s) async {
    final picked = await showModalBottomSheet<ShareCardBackground>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SharePreviewSheet(
        summary: s,
        initial: _background,
        weightFormat: ref.read(weightFormatProvider),
        onShare: (key) => _share(s, key),
      ),
    );
    if (picked != null && mounted) setState(() => _background = picked);
  }

  Future<void> _removePhoto() async {
    Haptics.selection();
    await ref
        .read(workoutsRepositoryProvider)
        .updateSessionPhoto(widget.sessionId, null);
    ref.invalidate(sessionSummaryProvider(widget.sessionId));
    ref.invalidate(workoutSessionProvider(widget.sessionId));
  }

  Future<void> _syncToHealth(SessionSummary s) async {
    setState(() => _syncingHealth = true);
    Haptics.selection();
    try {
      final success = await ref
          .read(healthServiceProvider)
          .writeWorkoutToHealth(
            workoutSessionId: s.sessionId,
            activityName: s.name,
            startTime: s.startedAt,
            endTime: s.startedAt.add(s.duration),
            totalCaloriesBurned: s.caloriesBurned,
          );
      if (mounted) {
        setState(() {
          _syncingHealth = false;
          _healthSyncSuccess = success;
        });
        AppNotice.showWith(
          ref,
          success ? 'Synced to Health Connect' : 'Sync failed',
          title: success
              ? 'Workout saved'
              : 'Check Health Connect permissions in settings',
          kind: success ? AppNoticeKind.success : AppNoticeKind.error,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _syncingHealth = false;
          _healthSyncSuccess = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final summaryAsync = ref.watch(sessionSummaryProvider(widget.sessionId));

    return Scaffold(
      backgroundColor: hx.background,
      body: summaryAsync.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: HxLoadError(e)),
        data: (s) {
          if (!_introStarted) {
            _introStarted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _intro.forward();
            });
          }
          return Stack(
            children: [
              Positioned(
                left: -60,
                right: -60,
                top: 0,
                height: 420,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.4),
                        colors: [
                          hx.primary.withValues(alpha: 0.22),
                          hx.primary.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _staggered(
                                  0,
                                  _FinishHeader(
                                    summary: s,
                                    intro: _intro,
                                    onPickIcon: () => _pickSessionIcon(s),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                _staggered(
                                  1,
                                  _VolumeCard(
                                    summary: s,
                                    sessionId: widget.sessionId,
                                    weightFormat: ref.watch(
                                      weightFormatProvider,
                                    ),
                                  ),
                                ),
                                WorkoutHeartCard(
                                  sessionId: widget.sessionId,
                                  padding: const EdgeInsets.only(top: 16),
                                ),
                                if (s.achievements.isNotEmpty) ...[
                                  const SizedBox(height: 26),
                                  _staggered(
                                    2,
                                    _RecordsSection(
                                      achievements: s.achievements,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                _staggered(
                                  3,
                                  WorkoutReportCard(
                                    sessionId: widget.sessionId,
                                  ),
                                ),
                                TrainingCoachingPanel(
                                  sessionId: widget.sessionId,
                                ),
                                const SizedBox(height: 16),
                                _staggered(4, _detailsSection(s, theme)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    _staggered(5, _bottomBar(s)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Share and Done, over a fade so the scrolling content slides under.
  Widget _bottomBar(SessionSummary s) {
    final hx = context.hx;
    final shape = RoundedRectangleBorder(borderRadius: HxRadius.lgAll);
    const label = TextStyle(fontSize: 16, fontWeight: FontWeight.w800);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.3],
          colors: [hx.background.withValues(alpha: 0), hx.background],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  foregroundColor: hx.onSurface,
                  side: BorderSide(color: hx.outline),
                  shape: shape,
                  textStyle: label,
                ),
                onPressed: _sharing ? null : () => _openSharePreview(s),
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: const Text(
                  'Share',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  backgroundColor: hx.primary,
                  foregroundColor: hx.onPrimary,
                  shape: shape,
                  textStyle: label,
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done', maxLines: 1, softWrap: false),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickSessionIcon(SessionSummary summary) async {
    final picked = await WorkoutIconPickerSheet.show(
      context,
      currentIcon: summary.icon,
      title: 'Workout Icon',
      subtitle: summary.name,
    );
    if (picked != null) {
      await ref
          .read(workoutsRepositoryProvider)
          .updateSessionIcon(summary.sessionId, picked);
    }
  }

  Widget _detailsSection(SessionSummary summary, ThemeData theme) => Container(
    decoration: BoxDecoration(
      borderRadius: HxRadius.lgAll,
      border: Border.all(
        color: context.hx.outlineVariant.withValues(alpha: 0.6),
      ),
    ),
    child: ExpansionTile(
      key: const PageStorageKey('workout-finish-more-details'),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      shape: const RoundedRectangleBorder(),
      collapsedShape: const RoundedRectangleBorder(),
      leading: Icon(
        Icons.tune_rounded,
        color: context.hx.primaryText,
        size: 20,
      ),
      title: Text(
        'More details',
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
      subtitle: Text(
        'Photo, health sync, ≈${summary.caloriesBurned} kcal',
        style: theme.textTheme.bodySmall?.copyWith(
          color: context.hx.secondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      children: [
        ListTile(
          leading: Icon(
            Icons.local_fire_department_outlined,
            color: context.hx.primaryText,
          ),
          title: Text('≈${summary.caloriesBurned} kcal'),
          subtitle: const Text(
            'Active energy estimate. Work and brief recovery count separately; '
            'resting calories are excluded. Estimates are rounded down.',
          ),
        ),
        _PhotoSection(
          summary: summary,
          onPick: _pickPhoto,
          onRemove: _removePhoto,
        ),
        const SizedBox(height: 12),
        _HealthSyncCard(
          summary: summary,
          syncing: _syncingHealth,
          synced: _healthSyncSuccess == true,
          onSync: () => _syncToHealth(summary),
        ),
        _circuitsSummarySection(widget.sessionId, theme),
      ],
    ),
  );

  Widget _circuitsSummarySection(int sessionId, ThemeData theme) {
    final exercisesAsync = ref.watch(sessionExercisesProvider(sessionId));
    return exercisesAsync.when(
      data: (exercises) {
        final groups = <int, List<WorkoutExerciseData>>{};
        for (final ex in exercises) {
          if (ex.supersetGroup != null) {
            groups.putIfAbsent(ex.supersetGroup!, () => []).add(ex);
          }
        }
        final circuitGroups = groups.values
            .where((g) => g.length >= 2)
            .toList();
        if (circuitGroups.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _CircuitsSummaryCard(
            sessionId: sessionId,
            circuitGroups: circuitGroups,
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, st) => const SizedBox.shrink(),
    );
  }

  /// Rasterises the card and hands it to the OS share sheet. Transparent
  /// backgrounds stay transparent because PNG carries the alpha channel.
  Future<void> _share(SessionSummary s, GlobalKey cardKey) async {
    setState(() => _sharing = true);
    try {
      final boundary =
          cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();

      final dir = await getTemporaryDirectory();
      final file = await File(
        '${dir.path}/herculex_workout_${s.sessionId}.png',
      ).writeAsBytes(bytes);

      final files = [XFile(file.path, mimeType: 'image/png')];
      if (s.photoPath != null) {
        final photoFile = LocalPhotoStore.resolveSync(s.photoPath!);
        if (photoFile.existsSync()) {
          files.add(XFile(photoFile.path));
        }
      }

      await Share.shareXFiles(
        files,
        text:
            '${s.name} — ${s.totalSets} sets, '
            '${ref.read(weightFormatProvider).formatTonnage(s.tonnageKg)} moved, '
            '${s.caloriesBurned} kcal in ${s.durationLabel}. #Herculex',
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}
