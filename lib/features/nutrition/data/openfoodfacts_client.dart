import 'dart:async';
import 'dart:convert';

import 'package:herculex/features/nutrition/data/remote_food.dart';
import 'package:http/http.dart' as http;

/// Thin wrapper over the public OpenFoodFacts API. No auth required.
/// Attribution string must appear somewhere in-app per OFF terms — we render
/// it in the food picker footer.
class OpenFoodFactsClient {
  static const _userAgent = 'Herculex/0.1 (personal-testing)';
  static const _base = 'https://world.openfoodfacts.org';

  final http.Client _http;
  OpenFoodFactsClient([http.Client? client]) : _http = client ?? http.Client();

  static const _timeout = Duration(seconds: 8);
  static const _productFields =
      'code,product_name,brands,nutriments,serving_quantity,serving_size,'
      'image_small_url';

  /// Returns null if barcode not found or product has no usable nutrition data.
  ///
  /// [host] is the Open Food Facts site to ask: `world` by default, or a
  /// country site such as `us`. A network failure or a timeout is a miss,
  /// never an exception: a scan must still end in a usable form.
  Future<RemoteFood?> lookupBarcode(
    String barcode, {
    String host = 'world',
  }) async {
    final uri = Uri.https(
      '$host.openfoodfacts.org',
      '/api/v2/product/$barcode.json',
      {'fields': _productFields},
    );
    try {
      final resp = await _http
          .get(uri, headers: {'User-Agent': _userAgent})
          .timeout(_timeout);
      if (resp.statusCode != 200) return null;
      final body = jsonDecode(resp.body);
      if (body is! Map<String, dynamic> || body['status'] != 1) return null;
      final product = body['product'];
      if (product is! Map<String, dynamic>) return null;
      return _toRemoteFood(product, barcode: barcode);
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<List<RemoteFood>> search(String query, {int pageSize = 20}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final uri = Uri.parse('$_base/cgi/search.pl').replace(
      queryParameters: {
        'search_terms': trimmed,
        'search_simple': '1',
        'action': 'process',
        'json': '1',
        'page_size': pageSize.toString(),
        'fields': [
          'code',
          'product_name',
          'brands',
          'nutriments',
          'serving_quantity',
          'serving_size',
          'image_small_url',
        ].join(','),
      },
    );
    final resp = await _http.get(uri, headers: {'User-Agent': _userAgent});
    if (resp.statusCode != 200) return const [];

    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final products = (body['products'] as List?) ?? const [];
    return products
        .map((p) => _toRemoteFood(p as Map<String, dynamic>))
        .whereType<RemoteFood>()
        .toList();
  }

  RemoteFood? _toRemoteFood(Map<String, dynamic> p, {String? barcode}) {
    final name = (p['product_name'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;

    final nutriments =
        (p['nutriments'] as Map?)?.cast<String, dynamic>() ?? const {};
    final servingGrams = _toDouble(p['serving_quantity']);
    final kcal = _kcalPer100g(nutriments, servingGrams);
    if (kcal <= 0) return null;

    final brand = (p['brands'] as String?)?.split(',').first.trim();
    final servingLabel = (p['serving_size'] as String?)?.trim();
    final imageUrl = p['image_small_url'] as String?;
    final code = (p['code'] as String?) ?? barcode;

    return RemoteFood(
      barcode: code,
      name: name,
      brand: brand?.isEmpty ?? true ? null : brand,
      kcalPer100g: kcal,
      proteinPer100g: _toDouble(nutriments['proteins_100g']) ?? 0,
      carbsPer100g: _toDouble(nutriments['carbohydrates_100g']) ?? 0,
      fatPer100g: _toDouble(nutriments['fat_100g']) ?? 0,
      fiberPer100g: _toDouble(nutriments['fiber_100g']),
      servingGrams: servingGrams,
      servingLabel: servingLabel,
      imageUrl: imageUrl,
    );
  }

  /// Calories per 100 g: the 100 g value, else kJ converted, else the
  /// per-serving value scaled by the serving size (a drink can list only
  /// "per can").
  double _kcalPer100g(Map<String, dynamic> n, double? servingGrams) {
    final per100 = _toDouble(n['energy-kcal_100g']);
    if (per100 != null && per100 > 0) return per100;
    final kj = _toDouble(n['energy-kj_100g']);
    if (kj != null && kj > 0) return kj / 4.184;
    final perServing = _toDouble(n['energy-kcal_serving']);
    if (perServing != null &&
        perServing > 0 &&
        servingGrams != null &&
        servingGrams > 0) {
      return perServing / servingGrams * 100;
    }
    return 0;
  }

  double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  void dispose() => _http.close();
}
