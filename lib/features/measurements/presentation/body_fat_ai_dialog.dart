import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/storage/local_photo_store.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/measurements/data/body_fat_ai_service.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/services/ai/pending_ai_scan_service.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

class BodyFatAiDialog extends ConsumerStatefulWidget {
  final File? initialImage;

  const BodyFatAiDialog({super.key, this.initialImage});

  static Future<bool?> show(BuildContext context, {File? initialImage}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BodyFatAiDialog(initialImage: initialImage),
    );
  }

  @override
  ConsumerState<BodyFatAiDialog> createState() => _BodyFatAiDialogState();
}

class _BodyFatAiDialogState extends ConsumerState<BodyFatAiDialog> {
  final _noteCtrl = TextEditingController();
  final List<File> _selectedFiles = [];

  bool _analyzing = false;
  bool _saving = false;
  bool _privacyConsentGranted = false;
  bool _blurFaces = true;
  String? _error;
  BodyFatAiResult? _result;
  Map<String, double> _latestMeasurements = {};
  List<ProgressPhotoData> _savedPhotos = [];
  bool _loadingContext = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialImage != null) {
      _selectedFiles.add(widget.initialImage!);
    }
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    try {
      final repo = ref.read(measurementsRepositoryProvider);
      final measurements = await repo.getLatestMeasurements();
      final photos = await repo.getRecentPhotos(limit: 12);
      if (mounted) {
        setState(() {
          _latestMeasurements = measurements;
          _savedPhotos = photos;
          _loadingContext = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingContext = false);
      }
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFromGalleryOrCamera(ImageSource source) async {
    Haptics.light();
    if (_selectedFiles.length >= BodyFatAiService.maxPhotos) {
      setState(
        () => _error =
            'You can select up to ${BodyFatAiService.maxPhotos} photos.',
      );
      return;
    }
    final notices = AppNotice.of(context);
    try {
      await ref
          .read(pendingAiScanServiceProvider)
          .setPendingContext(
            PendingAiScanContext(type: AiScanContextType.bodyFat),
          );
      final picked = await pickOrExplain(
        notices,
        () => ImagePicker().pickImage(
          source: source,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 85,
        ),
      );
      if (picked != null && mounted) {
        setState(() {
          _selectedFiles.add(File(picked.path));
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not select image. Please check photo permissions and try again.',
        );
      }
    } finally {
      await ref.read(pendingAiScanServiceProvider).clearPendingContext();
    }
  }

  void _toggleSavedPhoto(ProgressPhotoData photo) {
    Haptics.selection();
    final file = LocalPhotoStore.resolveSync(photo.filePath);
    setState(() {
      final existingIndex = _selectedFiles.indexWhere(
        (f) => f.path == file.path,
      );
      if (existingIndex >= 0) {
        _selectedFiles.removeAt(existingIndex);
        _error = null;
      } else if (_selectedFiles.length >= BodyFatAiService.maxPhotos) {
        _error = 'You can select up to ${BodyFatAiService.maxPhotos} photos.';
      } else {
        _selectedFiles.add(file);
        _error = null;
      }
    });
  }

  Future<void> _runAnalysis() async {
    Haptics.medium();
    setState(() {
      _analyzing = true;
      _error = null;
    });

    try {
      final profile = ref.read(profileProvider).asData?.value;
      final aiService = ref.read(bodyFatAiServiceProvider);

      final result = await aiService.estimateBodyFat(
        imageFiles: _selectedFiles,
        consentGranted: _privacyConsentGranted,
        blurFaces: _blurFaces,
        profile: profile,
        measurements: _latestMeasurements,
        userNote: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      );

      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _result = result;
      });
      Haptics.heavy();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _saveToMeasurements() async {
    if (_result == null) return;
    Haptics.medium();
    setState(() => _saving = true);

    try {
      final repo = ref.read(measurementsRepositoryProvider);
      final todayIso = DateFormat('yyyy-MM-dd').format(DateTime.now());

      await repo.logMeasurement(
        dateIso: todayIso,
        metric: 'body_fat',
        value: _result!.estimatedBfPercent,
      );

      if (!mounted) return;
      AppNotice.show(
        context,
        'Body fat (${_result!.estimatedBfPercent.toStringAsFixed(1)}%) saved!',
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save body fat measurement. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = ref.watch(profileProvider).asData?.value;
    final mediaQuery = MediaQuery.of(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.90,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, scrollController) => Container(
        padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.outlineVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.auto_awesome,
                      size: 22,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Herculex AI Body Fat Estimation',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Multimodal analysis of photos and measurements',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                children: [
                  if (_loadingContext)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24.0),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else ...[
                    // ── Biometrics Context Card ──
                    _buildBiometricContext(profile),
                    const SizedBox(height: 16),

                    if (_error != null) ...[
                      _buildErrorBox(_error!),
                      const SizedBox(height: 16),
                    ],

                    if (_result == null && !_analyzing) ...[
                      // ── Photo Selection Section ──
                      _buildPhotoSection(theme),
                      const SizedBox(height: 20),

                      if (_selectedFiles.isNotEmpty) ...[
                        _buildPrivacyControls(theme),
                        const SizedBox(height: 20),
                      ],

                      // ── Note Field ──
                      Text(
                        'Note on condition / photo (optional)',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _noteCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: 'e.g. fasted morning, good lighting...',
                          filled: true,
                          fillColor: AppColors.surfaceContainer,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.all(12),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Trigger Button ──
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton.icon(
                          onPressed:
                              (_selectedFiles.isNotEmpty &&
                                  !_privacyConsentGranted)
                              ? null
                              : _runAnalysis,
                          icon: const Icon(Icons.auto_awesome),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _selectedFiles.isNotEmpty
                                  ? 'Analyze (${_selectedFiles.length} photos) with Herculex AI'
                                  : 'Calculate estimate from measurements & profile',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ] else if (_analyzing) ...[
                      const SizedBox(height: 48),
                      Center(
                        child: Column(
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 20),
                            Text(
                              'Herculex AI is analyzing body composition...',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Evaluating vascularity, muscle definition, and fat distribution',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 48),
                    ] else if (_result != null) ...[
                      // ── Result Display ──
                      _buildResultCards(theme, profile),
                      const SizedBox(height: 24),

                      // ── Save Button ──
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _saveToMeasurements,
                          icon: _saving
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.hxSwap(
                                      Colors.white,
                                      (hx) => hx.onPrimary,
                                    ),
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _saving
                                  ? 'Saving...'
                                  : 'Save to Body Measurements',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: context.hxSwap(
                              Colors.green.shade700,
                              (hx) => hx.success,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: TextButton.icon(
                          onPressed: () => setState(() => _result = null),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Re-analyze'),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBiometricContext(Profile? profile) {
    final theme = Theme.of(context);
    final weight = profile?.weightKg;
    final height = profile?.heightCm;
    final isMale = profile?.sex != BiologicalSex.female;
    final waist = _latestMeasurements['waist'];
    final neck = _latestMeasurements['neck'];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.person_outline, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                'Biometric Profile',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _contextChip('Sex', isMale ? 'Male' : 'Female', Icons.wc),
              if (weight != null)
                _contextChip(
                  'Weight',
                  '${weight.toStringAsFixed(1)} kg',
                  Icons.monitor_weight_outlined,
                ),
              if (height != null)
                _contextChip(
                  'Height',
                  '${height.toStringAsFixed(0)} cm',
                  Icons.height,
                ),
              if (waist != null)
                _contextChip(
                  'Waist',
                  '${waist.toStringAsFixed(1)} cm',
                  Icons.straighten,
                ),
              if (neck != null)
                _contextChip(
                  'Neck',
                  '${neck.toStringAsFixed(1)} cm',
                  Icons.straighten,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _contextChip(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.secondary),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 12,
              color: context.hxSwap(Colors.grey, (hx) => hx.onSurfaceVariant),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoSection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Physique Photos (${_selectedFiles.length}/${BodyFatAiService.maxPhotos} selected)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.camera_alt_outlined, size: 20),
                  tooltip: 'Camera',
                  onPressed: () => _pickFromGalleryOrCamera(ImageSource.camera),
                ),
                IconButton(
                  icon: const Icon(Icons.photo_library_outlined, size: 20),
                  tooltip: 'Gallery',
                  onPressed: () =>
                      _pickFromGalleryOrCamera(ImageSource.gallery),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'For the most accurate estimate, choose photos from the front, side, or back.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(height: 12),

        // Selected photos preview
        if (_selectedFiles.isNotEmpty) ...[
          SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _selectedFiles.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, idx) {
                final file = _selectedFiles[idx];
                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        file,
                        width: 90,
                        height: 110,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () {
                          Haptics.light();
                          setState(() => _selectedFiles.removeAt(idx));
                        },
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            // fixed-colour: on a photo
                            color: Colors.black.withValues(alpha: 0.7),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close,
                            size: 12,
                            // fixed-colour: on a photo
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Saved progress photos picker (if any available)
        if (_savedPhotos.isNotEmpty) ...[
          Text(
            'Select from saved progress photos:',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.secondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 95,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _savedPhotos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final photo = _savedPhotos[index];
                final file = LocalPhotoStore.resolveSync(photo.filePath);
                final isSelected = _selectedFiles.any(
                  (f) => f.path == file.path,
                );

                return GestureDetector(
                  onTap: () => _toggleSavedPhoto(photo),
                  child: Container(
                    width: 75,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primary
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: file.existsSync()
                              ? Image.file(file, fit: BoxFit.cover)
                              : Container(
                                  color: AppColors.surfaceContainer,
                                  child: const Icon(Icons.image, size: 20),
                                ),
                        ),
                        if (isSelected)
                          Container(
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.check_circle,
                                // fixed-colour: on a photo
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        Positioned(
                          bottom: 2,
                          left: 2,
                          right: 2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              // fixed-colour: on a photo
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              photo.pose.toUpperCase(),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                // fixed-colour: on a photo
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPrivacyControls(ThemeData theme) {
    return Material(
      color: AppColors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            key: const Key('body-fat-blur-faces'),
            value: _blurFaces,
            onChanged: (value) => setState(() => _blurFaces = value),
            title: Text(
              'Blur face on device before upload',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              'Detects and pixelates your face locally before sending photos.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondary,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 2,
            ),
          ),
          const Divider(height: 1),
          CheckboxListTile(
            key: const Key('body-fat-privacy-consent'),
            value: _privacyConsentGranted,
            onChanged: (value) =>
                setState(() => _privacyConsentGranted = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              'I agree to send these photos to Herculex AI (powered by Google Gemini)',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              'EXIF and GPS metadata are stripped on your device. Photos are used only for this analysis and are not stored on Herculex servers.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondary,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultCards(ThemeData theme, Profile? profile) {
    final r = _result!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Main BF% Gauge Card ──
        Container(
          padding: const EdgeInsets.all(20),
          decoration: context.hxFlat(
            BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.primary.withValues(alpha: 0.18),
                  AppColors.primary.withValues(alpha: 0.05),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.35),
              ),
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 14,
                            color: context.hxSwap(
                              Colors.white,
                              (hx) => hx.onPrimary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              r.isAiGenerated
                                  ? 'AI Multimodal Estimate'
                                  : 'Biometric Calculation',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.hxSwap(
                                  Colors.white,
                                  (hx) => hx.onPrimary,
                                ),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (r.confidence != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      'Confidence: ${(r.confidence! * 100).toStringAsFixed(0)}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${r.estimatedBfPercent.toStringAsFixed(1)} %',
                style: theme.textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                  letterSpacing: -1,
                ),
              ),
              if (r.bfRangeMin != null && r.bfRangeMax != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Range: ${r.bfRangeMin!.toStringAsFixed(1)} % - ${r.bfRangeMax!.toStringAsFixed(1)} %',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── Lean vs Fat Mass Row ──
        if (r.leanMassKg != null && r.fatMassKg != null)
          Row(
            children: [
              Expanded(
                child: _massCard(
                  title: 'Lean Muscle Mass',
                  value: '${r.leanMassKg!.toStringAsFixed(1)} kg',
                  subtitle: 'Lean body mass',
                  icon: Icons.fitness_center,
                  accentColor: context.hxInk(Colors.blueAccent),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _massCard(
                  title: 'Fat Mass',
                  value: '${r.fatMassKg!.toStringAsFixed(1)} kg',
                  subtitle: 'Body fat',
                  icon: Icons.pie_chart_outline,
                  accentColor: context.hxInk(Colors.orangeAccent),
                ),
              ),
            ],
          ),
        const SizedBox(height: 16),

        // ── Analysis Explanation ──
        _infoSection(
          title: 'Visual & Biometric Analysis',
          icon: Icons.psychology_alt_outlined,
          content: r.explanation,
          theme: theme,
        ),

        if (r.fatDistribution != null && r.fatDistribution!.isNotEmpty) ...[
          const SizedBox(height: 12),
          _infoSection(
            title: 'Fat Distribution',
            icon: Icons.accessibility_new,
            content: r.fatDistribution!,
            theme: theme,
          ),
        ],

        if (r.recommendations != null && r.recommendations!.isNotEmpty) ...[
          const SizedBox(height: 12),
          _infoSection(
            title: 'Training & Nutrition Recommendation',
            icon: Icons.lightbulb_outline,
            content: r.recommendations!,
            theme: theme,
          ),
        ],
      ],
    );
  }

  Widget _massCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 16, color: accentColor),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.secondary.withValues(alpha: 0.8),
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoSection({
    required String title,
    required IconData icon,
    required String content,
    required ThemeData theme,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBox(String error) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.hxSwap(
          Colors.red.shade900.withValues(alpha: 0.2),
          (hx) => hx.danger.withValues(alpha: 0.10),
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.hxSwap(Colors.red.shade400, (hx) => hx.danger),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            color: context.hxSwap(Colors.red.shade300, (hx) => hx.danger),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              error,
              style: TextStyle(
                color: context.hxSwap(Colors.red.shade300, (hx) => hx.danger),
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
