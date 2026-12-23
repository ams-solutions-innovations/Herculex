import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/barcode_product_review_dialog.dart';

const _notice =
    'Other Herculex users will see this product. Your photo and your name are '
    'not shared.';
const _save = 'Confirm and add to database';

class _Analyzer extends Fake implements GeminiFoodAnalyzerService {
  @override
  Future<GeminiBarcodeProductResult> analyzeBarcodeProduct({
    required File imageFile,
    required String barcode,
    String? userNote,
  }) async => const GeminiBarcodeProductResult(
    found: true,
    name: 'Oat drink',
    brand: 'Alpro',
    servingGrams: 250,
    portionAmount: 1,
    portionUnit: 'glass',
    kcalPer100g: 46,
    proteinPer100g: 1,
    carbsPer100g: 6.7,
    fatPer100g: 1.5,
    confidence: 0.9,
  );
}

void main() {
  Future<void> pumpDialog(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          geminiFoodAnalyzerServiceProvider.overrideWithValue(_Analyzer()),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: BarcodeProductReviewDialog(
              imageFile: File('unused.jpg'),
              barcode: '5411188110835',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the save screen says the product is shared', (tester) async {
    await pumpDialog(tester);
    await tester.scrollUntilVisible(
      find.text(_save),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(_notice), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text(_notice)).dy,
      lessThan(tester.getTopLeft(find.text(_save)).dy),
    );
  });

  testWidgets('the notice is on screen with Save on a 320 px phone at 200% '
      'text', (tester) async {
    await pumpDialog(tester, size: const Size(320, 568), textScale: 2);
    await tester.scrollUntilVisible(
      find.text(_save),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(_save));
    await tester.pumpAndSettle();
    final screen = tester.getRect(find.byType(Scaffold));
    expect(screen.contains(tester.getCenter(find.text(_notice))), isTrue);
    expect(screen.contains(tester.getCenter(find.text(_save))), isTrue);
    expect(tester.takeException(), isNull);
  });
}
