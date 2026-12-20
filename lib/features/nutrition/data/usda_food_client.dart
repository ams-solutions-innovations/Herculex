import 'dart:async';
import 'dart:convert';

import 'package:herculex/features/nutrition/data/remote_food.dart';
import 'package:http/http.dart' as http;

/// USDA FoodData Central, searched by barcode. Branded foods carry the GTIN
/// as `gtinUpc`, so a search for the code and a match on that field finds the
/// product. US-heavy, which is where Open Food Facts is thinnest.
///
/// Needs a free api.data.gov key. Without one nothing is asked.
class UsdaFoodClient {
  UsdaFoodClient({required this.apiKey, http.Client? client})
    : _http = client ?? http.Client();

  final String apiKey;
  final http.Client _http;

  static const _timeout = Duration(seconds: 8);

  bool get isConfigured => apiKey.isNotEmpty;

  /// The branded food whose barcode is one of [forms], or null.
  Future<RemoteFood?> lookupBarcode(List<String> forms) async {
    if (!isConfigured || forms.isEmpty) return null;
    final uri = Uri.https('api.nal.usda.gov', '/fdc/v1/foods/search', {
      'api_key': apiKey,
      'query': forms.first,
      'dataType': 'Branded',
      'pageSize': '10',
    });
    try {
      final resp = await _http.get(uri).timeout(_timeout);
      if (resp.statusCode != 200) return null;
      final body = jsonDecode(resp.body);
      if (body is! Map<String, dynamic>) return null;
      final foods = body['foods'];
      if (foods is! List) return null;
      final wanted = {for (final f in forms) _significant(f)};
      for (final food in foods) {
        if (food is! Map<String, dynamic>) continue;
        final gtin = food['gtinUpc'];
        if (gtin is! String || !wanted.contains(_significant(gtin))) continue;
        final parsed = parse(food, barcode: forms.first);
        if (parsed != null) return parsed;
      }
      return null;
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    }
  }

  static String _significant(String code) =>
      code.replaceFirst(RegExp(r'^0+'), '');

  /// FoodData Central nutrient numbers: 208 energy (kcal), 203 protein,
  /// 205 carbohydrate, 204 fat, 291 fibre. Branded values are per 100 g.
  static RemoteFood? parse(Map<String, dynamic> food, {String? barcode}) {
    final name = (food['description'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;
    final nutrients = <String, double>{};
    for (final n in (food['foodNutrients'] as List?) ?? const []) {
      if (n is! Map) continue;
      final number = n['nutrientNumber']?.toString();
      final value = n['value'];
      if (number != null && value is num) nutrients[number] = value.toDouble();
    }
    final kcal = nutrients['208'] ?? 0;
    if (kcal <= 0) return null;

    final brand = ((food['brandName'] ?? food['brandOwner']) as String?)
        ?.trim();
    final size = food['servingSize'];
    final unit = (food['servingSizeUnit'] as String?)?.toLowerCase();
    final grams = size is num && (unit == 'g' || unit == 'ml' || unit == 'grm')
        ? size.toDouble()
        : null;
    return RemoteFood(
      barcode: barcode,
      name: _titleCase(name),
      brand: brand == null || brand.isEmpty ? null : _titleCase(brand),
      kcalPer100g: kcal,
      proteinPer100g: nutrients['203'] ?? 0,
      carbsPer100g: nutrients['205'] ?? 0,
      fatPer100g: nutrients['204'] ?? 0,
      fiberPer100g: nutrients['291'],
      servingGrams: grams,
      servingLabel: (food['householdServingFullText'] as String?)?.trim(),
    );
  }

  /// FoodData Central writes branded names in capitals.
  static String _titleCase(String s) {
    if (s != s.toUpperCase()) return s;
    return s
        .toLowerCase()
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  void dispose() => _http.close();
}
