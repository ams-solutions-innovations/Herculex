import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/env.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/product_catalogue_repository.dart';
import 'package:herculex/features/nutrition/domain/barcode_utils.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/barcode_product_review_dialog.dart';
import 'package:herculex/features/nutrition/presentation/sheets/custom_food_form_sheet.dart';
import 'package:herculex/services/ai/pending_ai_scan_service.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:image_picker/image_picker.dart';

/// Resolves a scanned barcode the local catalogue doesn't have:
///
/// 1. Check the shared/public `product_catalogue` — a community-contributed
///    hit needs no photo or AI call at all.
/// 2. Ask Open Food Facts (every length the code may be filed under) and
///    USDA FoodData Central; a hit is saved locally under the scanned code.
/// 3. Otherwise say what was scanned and offer to photograph the product so
///    Gemini can search the web for its nutrition facts; the result is
///    editable before saving, and saving both logs it locally and publishes
///    it back to the shared catalogue for the next scan.
/// 4. If the user chooses "Create this food", Supabase isn't configured, or
///    the AI lookup doesn't pan out, falls back to the manual-entry form with
///    the code filled in.
///
/// Shared by `quick_scan_food.dart`'s `scanAndLogFood` and
/// `food_picker_sheet.dart`'s `_scan()`, which used to duplicate this
/// lookup-miss handling inline.
Future<FoodData?> resolveUnknownBarcode(
  BuildContext context,
  WidgetRef ref,
  String barcode,
) async {
  if (Env.hasSupabase) {
    final public = await ref
        .read(productCatalogueRepositoryProvider)
        .lookupByBarcode(barcode);
    if (public != null) {
      return ref
          .read(nutritionRepositoryProvider)
          .createCustomFood(
            name: public.name,
            brand: public.brand,
            barcode: barcode,
            kcalPer100g: public.kcalPer100g,
            proteinPer100g: public.proteinPer100g,
            carbsPer100g: public.carbsPer100g,
            fatPer100g: public.fatPer100g,
            servingGrams: public.servingGrams,
            servingLabel: public.servingLabel,
            referenceBasis: public.referenceBasis,
            sodiumMgPer100g: public.sodiumMgPer100g,
            potassiumMgPer100g: public.potassiumMgPer100g,
            cholesterolMgPer100g: public.cholesterolMgPer100g,
            sourceMetadataJson: jsonEncode({
              'source': 'community',
              'nutrients': {'fiber': public.fiberPer100g}
                ..removeWhere((_, value) => value == null),
            }),
          );
    }
  }

  if (!context.mounted) return null;
  final online = await _searchOnline(context, ref, barcode);
  if (online != null) return online;

  if (!context.mounted) return null;
  final wantsPhoto = await _confirmMissPrompt(context, barcode);
  if (wantsPhoto == true && Env.hasSupabase) {
    if (!context.mounted) return null;
    final imageFile = await _pickProductPhoto(context, ref, barcode);
    if (imageFile != null) {
      if (!context.mounted) return null;
      final food = await BarcodeProductReviewDialog.show(
        context,
        imageFile: imageFile,
        barcode: barcode,
      );
      if (food != null) return food;
    }
  }

  if (!context.mounted) return null;
  return CustomFoodFormSheet.show(context, initialBarcode: barcode);
}

/// Asks Open Food Facts and USDA while a spinner shows. A hit is saved as a
/// food of the user's own under the scanned code, so the next scan finds it
/// without asking again.
Future<FoodData?> _searchOnline(
  BuildContext context,
  WidgetRef ref,
  String barcode,
) async {
  final normalized = normalizeBarcode(barcode);
  if (normalized == null) return null;
  final notice = AppNotice.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    final hit = await ref.read(onlineBarcodeLookupProvider).find(normalized);
    if (hit == null) return null;
    final saved = await ref
        .read(nutritionRepositoryProvider)
        .saveOnlineFood(hit);
    notice.show('Found on ${hit.source.label}. Saved to your foods.');
    return saved;
  } finally {
    navigator.pop();
  }
}

/// Says what was scanned and offers to create the food. The photo route
/// (Herculex AI reads the label) needs the account, so it is offered only
/// when one is configured. Resolves true for the photo.
Future<bool?> _confirmMissPrompt(BuildContext context, String barcode) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Product not found'),
      content: Text(
        'Scanned code $barcode is not in the catalogue, Open Food Facts or '
        'USDA. Create this food once and the next scan finds it.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Create this food'),
        ),
        if (Env.hasSupabase)
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Photograph product'),
          ),
      ],
    ),
  );
}

Future<File?> _pickProductPhoto(
  BuildContext context,
  WidgetRef ref,
  String barcode,
) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(Icons.camera_alt, color: AppColors.primary),
            title: const Text('Take photo with camera'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Choose image from gallery'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  final notices = AppNotice.of(context);
  await ref
      .read(pendingAiScanServiceProvider)
      .setPendingContext(
        PendingAiScanContext(
          type: AiScanContextType.food,
          extra: {'barcode': barcode},
        ),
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
  await ref.read(pendingAiScanServiceProvider).clearPendingContext();
  if (picked == null) return null;
  return File(picked.path);
}
