import 'package:flutter/foundation.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/nutrition/data/remote_food.dart';
import 'package:herculex/features/nutrition/data/usda_food_client.dart';
import 'package:herculex/features/nutrition/domain/barcode_utils.dart';

/// Where an online hit came from.
enum BarcodeSource {
  openFoodFacts('openfoodfacts', 'Open Food Facts'),
  usda('usda', 'USDA FoodData Central');

  const BarcodeSource(this.id, this.label);
  final String id;
  final String label;
}

class OnlineBarcodeHit {
  const OnlineBarcodeHit(this.food, this.source);
  final RemoteFood food;
  final BarcodeSource source;
}

/// What a scan tries after the local catalogue and the community catalogue
/// have missed, in order: Open Food Facts world site under every length the
/// code may be filed under, its US site, then USDA FoodData Central (when a
/// key is set). The first usable product wins. Every miss is logged with the
/// code, so "not read" and "not found" can be told apart.
class OnlineBarcodeLookup {
  OnlineBarcodeLookup({
    required OpenFoodFactsClient openFoodFacts,
    required UsdaFoodClient usda,
    void Function(String message)? log,
  }) : _off = openFoodFacts,
       _usda = usda,
       _log = log ?? debugPrint;

  final OpenFoodFactsClient _off;
  final UsdaFoodClient _usda;
  final void Function(String message) _log;

  Future<OnlineBarcodeHit?> find(NormalizedBarcode code) async {
    final forms = code.equivalentForms;
    // The same database answers every host; the world site is asked under
    // every length at once, the US site once under the code as scanned.
    final world = await Future.wait([
      for (final form in forms) _off.lookupBarcode(form),
    ]);
    final fromWorld = world.whereType<RemoteFood>().firstOrNull;
    final off = fromWorld ?? await _off.lookupBarcode(forms.first, host: 'us');
    if (off != null) {
      return OnlineBarcodeHit(
        _withBarcode(off, code.value),
        BarcodeSource.openFoodFacts,
      );
    }
    final usda = await _usda.lookupBarcode(forms);
    if (usda != null) {
      return OnlineBarcodeHit(
        _withBarcode(usda, code.value),
        BarcodeSource.usda,
      );
    }
    _log(
      'barcode miss: ${code.value} (${code.format.name}); asked Open Food '
      'Facts as ${forms.join(', ')}'
      '${_usda.isConfigured ? ' and USDA' : ', USDA not configured'}',
    );
    return null;
  }

  /// The scanned code is the one saved, whatever length the source used, so
  /// the next scan of the same label finds it locally.
  RemoteFood _withBarcode(RemoteFood f, String barcode) => RemoteFood(
    barcode: barcode,
    name: f.name,
    brand: f.brand,
    kcalPer100g: f.kcalPer100g,
    proteinPer100g: f.proteinPer100g,
    carbsPer100g: f.carbsPer100g,
    fatPer100g: f.fatPer100g,
    fiberPer100g: f.fiberPer100g,
    servingGrams: f.servingGrams,
    servingLabel: f.servingLabel,
    imageUrl: f.imageUrl,
  );
}
