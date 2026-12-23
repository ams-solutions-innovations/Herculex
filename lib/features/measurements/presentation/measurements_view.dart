import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/measurements/data/measurements_repository.dart';
import 'package:herculex/features/measurements/presentation/body_fat_ai_dialog.dart';
import 'package:herculex/services/ai/pending_ai_scan_service.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

final _allMeasurementsProvider = StreamProvider<List<BodyMeasurementData>>((
  ref,
) {
  return ref.watch(measurementsRepositoryProvider).watchAll();
});

final _photosProvider = StreamProvider.family<List<ProgressPhotoData>, String>((
  ref,
  pose,
) {
  return ref.watch(measurementsRepositoryProvider).watchPhotos(pose: pose);
});

/// Body measurements overview (§17): Stacked list of measurement metrics
/// navigating to dedicated detail pages, plus progress photos tab.
class MeasurementsView extends ConsumerStatefulWidget {
  const MeasurementsView({super.key});

  @override
  ConsumerState<MeasurementsView> createState() => _MeasurementsViewState();
}

class _MeasurementsViewState extends ConsumerState<MeasurementsView> {
  static const _labels = <String, String>{
    'bodyweight': 'Bodyweight',
    'body_fat': 'Body Fat',
    'neck': 'Neck',
    'chest': 'Chest',
    'arms_l': 'Arm (L)',
    'arms_r': 'Arm (R)',
    'waist': 'Waist',
    'hips': 'Hips',
    'thigh_l': 'Thigh (L)',
    'thigh_r': 'Thigh (R)',
    'calf_l': 'Calf (L)',
    'calf_r': 'Calf (R)',
    'back': 'Back',
  };

  static IconData _getMetricIcon(String metric) {
    switch (metric) {
      case 'bodyweight':
        return Icons.monitor_weight_outlined;
      case 'body_fat':
        return Icons.pie_chart_outline_rounded;
      case 'chest':
        return Icons.fitness_center_outlined;
      case 'waist':
      case 'hips':
        return Icons.accessibility_new_outlined;
      case 'arms_l':
      case 'arms_r':
        return Icons.sports_gymnastics;
      case 'thigh_l':
      case 'thigh_r':
      case 'calf_l':
      case 'calf_r':
        return Icons.directions_walk_outlined;
      default:
        return Icons.straighten;
    }
  }

  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final allMeasurementsAsync = ref.watch(_allMeasurementsProvider);

    return HxScreenShell(
      title: 'Measurements',
      showBack: ModalRoute.of(context)?.canPop ?? false,
      actions: [
        IconButton(
          icon: Icon(Icons.auto_awesome, color: AppColors.primary),
          tooltip: 'Herculex AI Body Fat Estimate',
          onPressed: () {
            Haptics.selection();
            BodyFatAiDialog.show(context);
          },
        ),
      ],
      children: [
        HxTopTabs(
          labels: const ['Metrics', 'Photos'],
          index: _tabIndex,
          onChanged: (i) => setState(() => _tabIndex = i),
        ),
        const SizedBox(height: 16),
        if (_tabIndex == 0)
          allMeasurementsAsync.when(
            data: (allRows) {
              // Group measurements by metric key
              final Map<String, List<BodyMeasurementData>> grouped = {};
              for (final row in allRows) {
                grouped.putIfAbsent(row.metric, () => []).add(row);
              }

              return Column(
                children: [
                  for (final metricKey
                      in MeasurementsRepository.builtInMetrics) ...[
                    Builder(
                      builder: (context) {
                        final label = _labels[metricKey] ?? metricKey;
                        final unit = metricKey == 'bodyweight'
                            ? 'kg'
                            : (metricKey == 'body_fat' ? '%' : 'cm');
                        final rows = grouped[metricKey] ?? [];

                        final latest = rows.isNotEmpty ? rows.last : null;
                        final previous = rows.length >= 2
                            ? rows[rows.length - 2]
                            : null;

                        double? diff;
                        if (latest != null && previous != null) {
                          diff = latest.value - previous.value;
                        }

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _MetricStackedCard(
                            metricKey: metricKey,
                            label: label,
                            unit: unit,
                            icon: _getMetricIcon(metricKey),
                            latest: latest,
                            diff: diff,
                            onTap: () {
                              Haptics.selection();
                              context.push(
                                AppPaths.measurementDetail(metricKey),
                              );
                            },
                            onAiTap: metricKey == 'body_fat'
                                ? () {
                                    Haptics.selection();
                                    BodyFatAiDialog.show(context);
                                  }
                                : null,
                          ),
                        );
                      },
                    ),
                  ],
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error loading metrics: $e')),
          )
        else
          _PhotosTab(onAddPhoto: _capturePhoto),
      ],
    );
  }

  Future<void> _capturePhoto() async {
    Haptics.light();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    final pose = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final p in ['front', 'side', 'back'])
              ListTile(
                title: Text(p[0].toUpperCase() + p.substring(1)),
                onTap: () => Navigator.pop(context, p),
              ),
          ],
        ),
      ),
    );
    if (pose == null || !mounted) return;

    final notices = AppNotice.of(context);
    await ref
        .read(pendingAiScanServiceProvider)
        .setPendingContext(
          PendingAiScanContext(
            type: AiScanContextType.bodyFat,
            metricKey: pose,
          ),
        );
    final file = await pickOrExplain(
      notices,
      () => ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      ),
    );
    await ref.read(pendingAiScanServiceProvider).clearPendingContext();
    if (file == null || !mounted) return;

    try {
      final relativePath = await LocalPhotoStore.savePickedPhoto(
        File(file.path),
        folder: LocalPhotoStore.progressPhotosFolder,
      );
      if (!mounted) return;
      await ref
          .read(measurementsRepositoryProvider)
          .addPhoto(
            dateIso: DateFormat('yyyy-MM-dd').format(DateTime.now()),
            pose: pose,
            filePath: relativePath,
          );
    } catch (_) {
      if (!mounted) return;
      AppNotice.show(
        context,
        'Could not save photo. Please choose another image.',
        kind: AppNoticeKind.error,
      );
    }
  }
}

class _MetricStackedCard extends StatelessWidget {
  final String metricKey;
  final String label;
  final String unit;
  final IconData icon;
  final BodyMeasurementData? latest;
  final double? diff;
  final VoidCallback onTap;
  final VoidCallback? onAiTap;

  const _MetricStackedCard({
    required this.metricKey,
    required this.label,
    required this.unit,
    required this.icon,
    required this.latest,
    required this.diff,
    required this.onTap,
    this.onAiTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    String valueSubtitle = 'No entries yet';
    if (latest != null) {
      final date = DateTime.tryParse(latest!.dateIso);
      final formattedDate = date != null
          ? DateFormat('d MMM').format(date)
          : latest!.dateIso;
      valueSubtitle =
          '${latest!.value.toStringAsFixed(1)} $unit • $formattedDate';
    }

    final isFatOrWeight = metricKey == 'bodyweight' || metricKey == 'body_fat';
    final diffColor = isFatOrWeight
        ? (diff != null && diff! <= 0
              ? context.hxSwap(Colors.green, (hx) => hx.success)
              : context.hxSwap(Colors.orange, (hx) => hx.warning))
        : (diff != null && diff! >= 0
              ? context.hxSwap(Colors.green, (hx) => hx.success)
              : context.hxSwap(Colors.blue, (hx) => hx.domainRecovery));

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                // Icon Avatar
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 22, color: AppColors.primary),
                ),
                const SizedBox(width: 14),

                // Label and Subtitle
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            label,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.onSurface,
                            ),
                          ),
                          if (metricKey == 'body_fat') ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.auto_awesome,
                                    size: 10,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    'AI',
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        valueSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: latest != null
                              ? AppColors.secondary
                              : AppColors.secondary.withValues(alpha: 0.6),
                          fontWeight: latest != null
                              ? FontWeight.w500
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),

                // AI button if body_fat
                if (onAiTap != null) ...[
                  IconButton(
                    icon: const Icon(Icons.auto_awesome, size: 20),
                    color: AppColors.primary,
                    tooltip: 'AI Estimate',
                    onPressed: onAiTap,
                  ),
                ],

                // Trend badge if change exists
                if (diff != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: diffColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${diff! >= 0 ? '+' : ''}${diff!.toStringAsFixed(1)} $unit',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: diffColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],

                Icon(
                  Icons.chevron_right,
                  color: AppColors.secondary.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotosTab extends ConsumerStatefulWidget {
  final VoidCallback onAddPhoto;
  const _PhotosTab({required this.onAddPhoto});

  @override
  ConsumerState<_PhotosTab> createState() => _PhotosTabState();
}

class _PhotosTabState extends ConsumerState<_PhotosTab> {
  String _pose = 'front';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photosAsync = ref.watch(_photosProvider(_pose));

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'front', label: Text('Front')),
                ButtonSegment(value: 'side', label: Text('Side')),
                ButtonSegment(value: 'back', label: Text('Back')),
              ],
              selected: {_pose},
              onSelectionChanged: (s) {
                Haptics.selection();
                setState(() => _pose = s.first);
              },
            ),
          ),
          Expanded(
            child: photosAsync.when(
              data: (photos) => photos.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.photo_camera_outlined,
                            size: 48,
                            color: AppColors.secondary.withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No $_pose photos yet',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemCount: photos.length,
                      itemBuilder: (context, i) {
                        final photo = photos[i];
                        return _PhotoCard(
                          photo: photo,
                          onDelete: () => ref
                              .read(measurementsRepositoryProvider)
                              .deletePhoto(photo.id),
                        );
                      },
                    ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: HxLoadError(e)),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: widget.onAddPhoto,
                  icon: const Icon(Icons.add_a_photo),
                  label: const Text('Add Photo'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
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

class _PhotoCard extends StatelessWidget {
  final ProgressPhotoData photo;
  final VoidCallback onDelete;
  const _PhotoCard({required this.photo, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final file = LocalPhotoStore.resolveSync(photo.filePath);
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: file.existsSync()
              ? Image.file(file, fit: BoxFit.cover)
              : Container(
                  color: AppColors.surfaceContainer,
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: AppColors.secondary,
                  ),
                ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: const BoxDecoration(
              // fixed-colour: badge on a photo
              color: Colors.black54,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
            ),
            child: Text(
              photo.dateIso,
              style: theme.textTheme.labelSmall?.copyWith(
                // fixed-colour: badge on a photo
                color: Colors.white,
              ),
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: () {
              Haptics.medium();
              onDelete();
            },
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                // fixed-colour: badge on a photo
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close,
                size: 14,
                // fixed-colour: badge on a photo
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
