import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/features/nutrition/data/nutrition_repository.dart';
import 'package:herculex/features/nutrition/data/online_barcode_lookup.dart';
import 'package:herculex/features/nutrition/data/remote_food.dart';
import 'package:herculex/features/nutrition/data/openfoodfacts_client.dart';
import 'package:herculex/features/nutrition/data/usda_food_client.dart';
import 'package:herculex/features/nutrition/domain/barcode_utils.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/test_database.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _offProduct(String code, Map<String, dynamic> extra) => {
  'status': 1,
  'code': code,
  'product': {
    'code': code,
    'product_name': 'Monster Ultra White',
    'brands': 'Monster',
    ...extra,
  },
};

void main() {
  const white = '5060337501316';

  group('OpenFoodFactsClient', () {
    test('reads per 100 g values', () async {
      final client = OpenFoodFactsClient(
        MockClient(
          (_) async => _json(
            _offProduct(white, {
              'nutriments': {
                'energy-kcal_100g': 2.2,
                'proteins_100g': 0,
                'carbohydrates_100g': 0.5,
                'fat_100g': 0,
              },
              'serving_quantity': 500,
            }),
          ),
        ),
      );
      final food = await client.lookupBarcode(white);
      expect(food?.name, 'Monster Ultra White');
      expect(food?.kcalPer100g, 2.2);
      expect(food?.servingGrams, 500);
    });

    test('a drink listing only "per can" is scaled to 100 g', () async {
      final client = OpenFoodFactsClient(
        MockClient(
          (_) async => _json(
            _offProduct(white, {
              'nutriments': {'energy-kcal_serving': 10},
              'serving_quantity': 500,
            }),
          ),
        ),
      );
      expect(
        (await client.lookupBarcode(white))?.kcalPer100g,
        closeTo(2, 1e-9),
      );
    });

    test('a timeout, a bad body or an error status is a miss', () async {
      for (final handler in <Future<http.Response> Function(http.Request)>[
        (_) async => http.Response('not json', 200),
        (_) async => http.Response('', 503),
        (_) async => throw http.ClientException('offline'),
      ]) {
        final client = OpenFoodFactsClient(MockClient(handler));
        expect(await client.lookupBarcode(white), isNull);
      }
    });

    test('asks the host it is given', () async {
      Uri? seen;
      final client = OpenFoodFactsClient(
        MockClient((r) async {
          seen = r.url;
          return _json({'status': 0});
        }),
      );
      await client.lookupBarcode(white, host: 'us');
      expect(seen?.host, 'us.openfoodfacts.org');
    });
  });

  group('UsdaFoodClient', () {
    final branded = {
      'foods': [
        {
          'description': 'MONSTER ENERGY ULTRA WHITE',
          'brandOwner': 'MONSTER BEVERAGE CORP',
          'gtinUpc': '070847811169',
          'servingSize': 473,
          'servingSizeUnit': 'ml',
          'householdServingFullText': '1 can',
          'foodNutrients': [
            {'nutrientNumber': '208', 'value': 2, 'unitName': 'KCAL'},
            {'nutrientNumber': '203', 'value': 0, 'unitName': 'G'},
            {'nutrientNumber': '205', 'value': 0.4, 'unitName': 'G'},
            {'nutrientNumber': '204', 'value': 0, 'unitName': 'G'},
          ],
        },
      ],
    };

    test('without a key nothing is asked', () async {
      var asked = false;
      final client = UsdaFoodClient(
        apiKey: '',
        client: MockClient((_) async {
          asked = true;
          return _json(branded);
        }),
      );
      expect(await client.lookupBarcode(['070847811169']), isNull);
      expect(asked, isFalse);
    });

    test(
      'matches the GTIN ignoring leading zeros and reads the label',
      () async {
        final client = UsdaFoodClient(
          apiKey: 'k',
          client: MockClient((_) async => _json(branded)),
        );
        final food = await client.lookupBarcode([
          '0070847811169',
          '070847811169',
        ]);
        expect(food?.name, 'Monster Energy Ultra White');
        expect(food?.brand, 'Monster Beverage Corp');
        expect(food?.kcalPer100g, 2);
        expect(food?.carbsPer100g, 0.4);
        expect(food?.servingGrams, 473);
      },
    );

    test('a different product in the results is not taken', () async {
      final other = {
        'foods': [
          {
            ...(branded['foods']! as List).first as Map,
            'gtinUpc': '012345678905',
          },
        ],
      };
      final client = UsdaFoodClient(
        apiKey: 'k',
        client: MockClient((_) async => _json(other)),
      );
      expect(await client.lookupBarcode(['070847811169']), isNull);
    });
  });

  group('OnlineBarcodeLookup', () {
    final code = normalizeBarcode(white)!;

    OnlineBarcodeLookup build(
      Future<http.Response> Function(http.Request) off, {
      http.Client? usda,
      String usdaKey = '',
      List<String>? log,
    }) => OnlineBarcodeLookup(
      openFoodFacts: OpenFoodFactsClient(MockClient(off)),
      usda: UsdaFoodClient(apiKey: usdaKey, client: usda),
      log: log?.add,
    );

    test(
      'finds it under the zero-padded form and saves the scanned code',
      () async {
        final asked = <String>[];
        final lookup = build((r) async {
          asked.add(r.url.path);
          if (r.url.path.contains('/05060337501316.json')) {
            return _json(
              _offProduct('05060337501316', {
                'nutriments': {'energy-kcal_100g': 2.2},
              }),
            );
          }
          return _json({'status': 0});
        });
        final hit = await lookup.find(code);
        expect(hit?.source, BarcodeSource.openFoodFacts);
        expect(hit?.food.barcode, white);
        expect(asked.length, 2);
      },
    );

    test('falls back to the US site, then to USDA', () async {
      final hosts = <String>[];
      final lookup = build(
        (r) async {
          hosts.add(r.url.host);
          return _json({'status': 0});
        },
        usdaKey: 'k',
        usda: MockClient(
          (_) async => _json({
            'foods': [
              {
                'description': 'Monster',
                'gtinUpc': white,
                'foodNutrients': [
                  {'nutrientNumber': '208', 'value': 2},
                ],
              },
            ],
          }),
        ),
      );
      final hit = await lookup.find(code);
      expect(hosts, contains('us.openfoodfacts.org'));
      expect(hit?.source, BarcodeSource.usda);
      expect(hit?.food.barcode, white);
    });

    test('a total miss logs the code and what was asked', () async {
      final log = <String>[];
      final lookup = build((_) async => _json({'status': 0}), log: log);
      expect(await lookup.find(code), isNull);
      expect(log.single, contains(white));
      expect(log.single, contains('USDA not configured'));
    });
  });

  group('saving a hit', () {
    test(
      'the next scan finds it locally, under any equivalent length',
      () async {
        final db = await openTestDatabase();
        addTearDown(db.close);
        final repo = NutritionRepository(
          db,
          OpenFoodFactsClient(),
          const SystemClock(),
        );
        expect(await repo.lookupBarcode('070847811169'), isNull);

        await repo.saveOnlineFood(
          const OnlineBarcodeHit(
            RemoteFood(
              barcode: '070847811169',
              name: 'Monster Energy Ultra White',
              kcalPer100g: 2,
              proteinPer100g: 0,
              carbsPer100g: 0.4,
              fatPer100g: 0,
            ),
            BarcodeSource.usda,
          ),
        );

        final again = await repo.lookupBarcode('070847811169');
        expect(again?.name, 'Monster Energy Ultra White');
        expect(again?.sourceMetadataJson, contains('usda'));
        // The same product scanned as an EAN-13 with a leading zero.
        final padded = await repo.lookupBarcode('0070847811169');
        expect(padded?.id, again?.id);
      },
    );
  });
}
