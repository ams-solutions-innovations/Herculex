import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';
import 'package:herculex/features/nutrition/domain/meal.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/gemini_photo_analysis_dialog.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';

GeminiFoodAnalysisResult _reading({
  String name = 'Chicken rice bowl',
  double kcal = 160,
  int photosAnalyzed = 1,
}) => GeminiFoodAnalysisResult(
  name: name,
  estimatedServingGrams: 420,
  portionAmount: 1,
  portionUnit: 'bowl',
  kcalPer100g: kcal,
  proteinPer100g: 12,
  carbsPer100g: 18,
  fatPer100g: 4,
  rating: 8,
  ratingReason: 'Balanced.',
  photosAnalyzed: photosAnalyzed,
);

/// Records the photos of every request and answers from a queue.
class _FakeAnalyzer extends GeminiFoodAnalyzerService {
  _FakeAnalyzer(this.answers) : super(const UnconfiguredGeminiBackend());

  final List<GeminiFoodAnalysisResult> answers;
  final requests = <List<File>>[];

  @override
  Future<GeminiFoodAnalysisResult> analyzeFoodPhotos({
    required List<File> imageFiles,
    String? userNote,
  }) async {
    requests.add(List.of(imageFiles));
    return answers.removeAt(0);
  }
}

void main() {
  late List<File> pickable;

  setUp(() {
    pickable = [File('/tmp/herculex_b.jpg'), File('/tmp/herculex_c.jpg')];
  });

  Future<_FakeAnalyzer> open(
    WidgetTester tester,
    List<GeminiFoodAnalysisResult> answers,
  ) async {
    final analyzer = _FakeAnalyzer(answers);
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          geminiFoodAnalyzerServiceProvider.overrideWithValue(analyzer),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: GeminiPhotoAnalysisDialog(
              imageFile: File('/tmp/herculex_a.jpg'),
              meal: Meal.lunch,
              date: DateTime(2026, 12, 20),
              pickPhoto: (_) async => pickable.removeAt(0),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return analyzer;
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  String textOf(WidgetTester tester, String label) =>
      tester.widget<TextField>(field(label)).controller!.text;

  testWidgets('starts with one photo and offers to add more', (tester) async {
    await open(tester, []);

    expect(find.byKey(const ValueKey('food-photo-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('food-photo-add')), findsOneWidget);
  });

  testWidgets('takes up to three photos and then stops offering more', (
    tester,
  ) async {
    await open(tester, []);

    await tester.tap(find.byKey(const ValueKey('food-photo-add')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('food-photo-add')));
    await tester.pump();

    expect(find.byKey(const ValueKey('food-photo-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('food-photo-add')), findsNothing);
  });

  testWidgets('a photo can be removed once there are several', (tester) async {
    await open(tester, []);
    expect(find.byTooltip('Remove photo'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('food-photo-add')));
    await tester.pump();
    await tester.tap(find.byTooltip('Remove photo').first);
    await tester.pump();

    expect(find.byKey(const ValueKey('food-photo-1')), findsNothing);
    expect(find.byKey(const ValueKey('food-photo-add')), findsOneWidget);
  });

  testWidgets('one analysis carries every photo', (tester) async {
    final analyzer = await open(tester, [_reading(photosAnalyzed: 2)]);
    await tester.tap(find.byKey(const ValueKey('food-photo-add')));
    await tester.pump();

    await tester.tap(find.text('Analyze with Herculex AI'));
    await tester.pumpAndSettle();

    expect(analyzer.requests, hasLength(1));
    expect(analyzer.requests.single.map((f) => f.path), [
      '/tmp/herculex_a.jpg',
      '/tmp/herculex_b.jpg',
    ]);
    expect(textOf(tester, 'Food name'), 'Chicken rice bowl');
    expect(find.byKey(const ValueKey('food-photos-partly-read')), findsNothing);
  });

  testWidgets('a re-analysis keeps what the user already typed', (
    tester,
  ) async {
    await open(tester, [
      _reading(),
      _reading(name: 'Rice dish', kcal: 171, photosAnalyzed: 2),
    ]);
    await tester.tap(find.text('Analyze with Herculex AI'));
    await tester.pumpAndSettle();

    await tester.enterText(field('Food name'), "Mum's pilaf");
    await tester.tap(find.byKey(const ValueKey('food-photo-add')));
    await tester.pump();
    await tester.tap(find.text('Re-analyze photos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyze with Herculex AI'));
    await tester.pumpAndSettle();

    expect(textOf(tester, 'Food name'), "Mum's pilaf");
    expect(
      textOf(tester, 'Calories / 100g'),
      '171',
      reason: 'a field the user left alone takes the better reading',
    );
  });

  testWidgets('says so when a server read fewer photos than were sent', (
    tester,
  ) async {
    // A function that predates multi-photo answers without `photosAnalyzed`.
    await open(tester, [_reading(photosAnalyzed: 1)]);
    await tester.tap(find.byKey(const ValueKey('food-photo-add')));
    await tester.pump();

    await tester.tap(find.text('Analyze with Herculex AI'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('food-photos-partly-read')),
      findsOneWidget,
    );
    expect(find.textContaining('Only 1 of 2 photos'), findsOneWidget);
  });
}
