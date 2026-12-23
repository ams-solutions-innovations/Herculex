import 'package:flutter/material.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/workouts/presentation/sheets/equipment_variant_sheet.dart';
import 'package:herculex/features/workouts/presentation/widgets/exercise_artwork.dart';

/// Pill-shaped equipment & style chooser shown when tapping a collapsed
/// movement family (e.g. Squat, Overhead Press, Lat Pulldown) in the exercise
/// picker.
///
/// Equipment options render as stadium pills (Barbell, Bodyweight, Weighted,
/// Dumbbell, Kettlebell, ...). Single-variant equipment picks immediately in
/// one tap — so Bodyweight Squat never shows High-Bar / Low-Bar. Equipment with
/// multiple sub-styles (e.g. Barbell Back Squat -> Standard / High-Bar /
/// Low-Bar, or Cable Lat Pulldown -> grips) reveals a clean style pill strip
/// strictly scoped to that equipment.
class ExerciseStyleChooserSheet extends StatefulWidget {
  final String movement;
  final List<ExerciseCatalogData> variants;

  const ExerciseStyleChooserSheet({
    super.key,
    required this.movement,
    required this.variants,
  });

  static Future<({ExerciseCatalogData exercise, String? variant})?> show(
    BuildContext context,
    String movement,
    List<ExerciseCatalogData> variants,
  ) {
    return showModalBottomSheet<
      ({ExerciseCatalogData exercise, String? variant})
    >(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          ExerciseStyleChooserSheet(movement: movement, variants: variants),
    );
  }

  @override
  State<ExerciseStyleChooserSheet> createState() =>
      _ExerciseStyleChooserSheetState();
}

class _EquipmentBucket {
  final String key;
  final String label;
  final String glyphVariant;
  final List<ExerciseCatalogData> members;
  final String? syntheticVariant;

  const _EquipmentBucket({
    required this.key,
    required this.label,
    required this.glyphVariant,
    required this.members,
    this.syntheticVariant,
  });

  bool get hasMultipleStyles => syntheticVariant == null && members.length > 1;
}

class _ExerciseStyleChooserSheetState extends State<ExerciseStyleChooserSheet> {
  late final List<_EquipmentBucket> _buckets;
  String? _expandedBucketKey;

  @override
  void initState() {
    super.initState();
    _buckets = _buildBuckets(widget.variants);
    // Pre-expand the first multi-style bucket (e.g. Barbell on Squat, or Cable
    // on Lat Pulldown) so High-Bar / Low-Bar or grip pills are 1 tap away while
    // every single-style equipment pill (Bodyweight, Weighted, Kettlebell, ...)
    // stays 1 tap too.
    final firstMulti = _buckets.where((b) => b.hasMultipleStyles).firstOrNull;
    _expandedBucketKey = firstMulti?.key;
  }

  static List<_EquipmentBucket> _buildBuckets(
    List<ExerciseCatalogData> variants,
  ) {
    final grouped = <String, List<ExerciseCatalogData>>{};
    final order = <String>[];
    for (final v in variants) {
      final key = v.equipment.trim().isEmpty ? v.modality : v.equipment.trim();
      if (!grouped.containsKey(key)) {
        grouped[key] = <ExerciseCatalogData>[];
        order.add(key);
      }
      grouped[key]!.add(v);
    }

    final hasDedicatedWeighted = variants.any(
      (v) =>
          v.name.toLowerCase().contains('weighted') ||
          v.equipment.toLowerCase().contains('weighted'),
    );
    final weightedBase = hasDedicatedWeighted
        ? null
        : variants
              .where(
                (v) =>
                    v.modality == 'bodyweight' && v.supportsWeightedBodyweight,
              )
              .firstOrNull;

    final buckets = <_EquipmentBucket>[];
    var insertedWeighted = false;
    for (final key in order) {
      final members = grouped[key]!;
      final first = members.first;
      buckets.add(
        _EquipmentBucket(
          key: key,
          label: key,
          glyphVariant: first.modality == 'barbell' && key != 'Barbell'
              ? key
              : first.modality,
          members: members,
        ),
      );
      if (!insertedWeighted &&
          weightedBase != null &&
          first.modality == 'bodyweight') {
        buckets.add(
          _EquipmentBucket(
            key: '__weighted__',
            label: 'Weighted',
            glyphVariant: 'weighted',
            members: [weightedBase],
            syntheticVariant: 'weighted',
          ),
        );
        insertedWeighted = true;
      }
    }
    if (!insertedWeighted && weightedBase != null) {
      buckets.add(
        _EquipmentBucket(
          key: '__weighted__',
          label: 'Weighted',
          glyphVariant: 'weighted',
          members: [weightedBase],
          syntheticVariant: 'weighted',
        ),
      );
    }
    return buckets;
  }

  /// Derives a concise style pill label inside a multi-variant equipment bucket
  /// (e.g. "High-Bar Back Squat" -> "High-Bar", "Lat Pulldown (Wide Grip)" ->
  /// "Wide Grip", "Barbell Back Squat" -> "Standard").
  String _styleLabelFor(ExerciseCatalogData v, _EquipmentBucket bucket) {
    final name = v.name.trim();
    final paren = RegExp(r'\(([^)]+)\)\s*$').firstMatch(name);
    if (paren != null) {
      final inner = paren.group(1)!.trim();
      if (inner.isNotEmpty) return inner;
    }
    final lower = name.toLowerCase();
    if (lower.startsWith('high-bar ') || lower.startsWith('high bar ')) {
      return 'High-Bar';
    }
    if (lower.startsWith('low-bar ') || lower.startsWith('low bar ')) {
      return 'Low-Bar';
    }
    // Strip equipment prefix and movement base to see if a qualifier remains.
    var stripped = name;
    final eqPrefix = RegExp(
      '^${RegExp.escape(bucket.label)}\\s+',
      caseSensitive: false,
    );
    stripped = stripped.replaceFirst(eqPrefix, '').trim();
    final mvLower = widget.movement.trim().toLowerCase();
    final strippedLower = stripped.toLowerCase();
    if (strippedLower == mvLower ||
        strippedLower == 'back $mvLower' ||
        strippedLower == 'standard $mvLower' ||
        strippedLower == 'conventional $mvLower') {
      return 'Standard';
    }
    if (strippedLower.endsWith(' $mvLower')) {
      final prefix = stripped
          .substring(0, stripped.length - mvLower.length)
          .trim();
      if (prefix.isNotEmpty) return prefix;
    }
    return stripped.isEmpty ? name : stripped;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.of(context).size.height * 0.72;
    final expanded = _expandedBucketKey == null
        ? null
        : _buckets.where((b) => b.key == _expandedBucketKey).firstOrNull;
    final singleBucketMultiStyle =
        _buckets.length == 1 && _buckets.first.hasMultipleStyles;
    final heroExercise = (expanded?.members ?? widget.variants).firstWhere(
      (v) => exerciseArtworkAsset(v) != null,
      orElse: () => widget.variants.first,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color:
              theme.bottomSheetTheme.backgroundColor ??
              AppColors.surfaceContainerLowest,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.outlineVariant.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ExerciseArtwork(
                      exercise: heroExercise,
                      size: 44,
                      radius: 12,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.movement,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            singleBucketMultiStyle
                                ? 'Choose a style'
                                : 'Choose equipment or style',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!singleBucketMultiStyle) ...[
                          Wrap(
                            spacing: 8,
                            runSpacing: 10,
                            children: [
                              for (final bucket in _buckets)
                                EquipmentPill(
                                  label: bucket.label,
                                  variant: bucket.glyphVariant,
                                  selected:
                                      bucket.hasMultipleStyles &&
                                      bucket.key == _expandedBucketKey,
                                  badge: bucket.hasMultipleStyles
                                      ? '${bucket.members.length}'
                                      : null,
                                  onTap: () {
                                    if (bucket.hasMultipleStyles) {
                                      setState(() {
                                        _expandedBucketKey = bucket.key;
                                      });
                                      return;
                                    }
                                    final ex = bucket.members.first;
                                    Navigator.of(context).pop((
                                      exercise: ex,
                                      variant:
                                          bucket.syntheticVariant ??
                                          ex.modality,
                                    ));
                                  },
                                ),
                            ],
                          ),
                        ],
                        if (expanded != null && expanded.hasMultipleStyles) ...[
                          if (!singleBucketMultiStyle) ...[
                            const SizedBox(height: 18),
                            Text(
                              '${expanded.label} style',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: AppColors.secondary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          Wrap(
                            spacing: 8,
                            runSpacing: 10,
                            children: [
                              for (final v in expanded.members)
                                EquipmentPill(
                                  label: _styleLabelFor(v, expanded),
                                  variant: v.modality,
                                  thumbnailExercise: v,
                                  onTap: () => Navigator.of(
                                    context,
                                  ).pop((exercise: v, variant: v.modality)),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
