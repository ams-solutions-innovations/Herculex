import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/gemini_food_analyzer_service.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

/// Answers like the server: a food goes to the meal it was said to be in, else
/// to the preferred one, and only meals it was told about are on its list.
class _FakeBackend implements GeminiBackend, RamblerMealBackend {
  List<({String key, String label})> slots = const [];

  Map<String, dynamic> _item(String meal, String name) => {
    'mealKey': meal,
    'name': name,
    'servingGrams': 100,
    'portionAmount': 100,
    'portionUnit': 'g',
    'kcalPer100g': 100,
    'proteinPer100g': 1,
    'carbsPer100g': 1,
    'fatPer100g': 1,
  };

  @override
  Future<Map<String, dynamic>> analyzeRamblerMeal({
    required String text,
    required List<AiPhoto> photos,
    required List<({String key, String label})> mealSlots,
    String? preferredMealKey,
  }) async {
    slots = mealSlots;
    return {
      'suggestedMealKey': 'nope',
      'items': [
        _item(preferredMealKey!, 'Shake'),
        _item('dinner', 'Golaz'),
        _item('brunch', 'Skyr'),
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> analyzeRamblerText({
    required String text,
    String? preferredMealKey,
  }) async => {
    'suggestedMealKey': 'snack',
    'items': [_item('snack', 'Shake')],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(WearSyncService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppDatabase db;
  late ProviderContainer container;
  final backend = _FakeBackend();

  setUp(() async {
    WearSyncService.resetForTesting();
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    SharedPreferences.setMockInitialValues({
      'nutrition_meal_slots_v1': jsonEncode([
        {'key': 'breakfast', 'label': 'Breakfast'},
        {'key': 'dinner', 'label': 'Dinner'},
        {'key': 'custom_pre', 'label': 'Pre-workout'},
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        geminiFoodAnalyzerServiceProvider.overrideWithValue(
          GeminiFoodAnalyzerService(backend),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    messenger.setMockMethodCallHandler(channel, null);
    WearSyncService.resetForTesting();
  });

  test(
    'the meal picked on the watch is honoured, own meals included',
    () async {
      // The app's side of the channel, which the service sets up at launch.
      WearSyncService.initialize();
      container.listen(wearSyncControllerProvider, (_, _) {});
      const codec = StandardMethodCodec();
      await messenger.handlePlatformMessage(
        WearSyncService.channelName,
        codec.encodeMethodCall(
          MethodCall('onWatchRamblerCommand', {
            'command_json': jsonEncode({
              'commandId': 'rambler-1',
              'text': 'a shake and golaz for dinner',
              'mealKey': 'custom_pre',
            }),
          }),
        ),
        (_) {},
      );
      await Future<void>.delayed(const Duration(seconds: 2));

      final entries = await db.select(db.foodEntries).get();
      expect(backend.slots.map((s) => s.key), [
        'breakfast',
        'dinner',
        'custom_pre',
      ]);
      // Said on the watch, said in the words, and a meal that does not exist.
      expect(entries.map((e) => e.meal), [
        'custom_pre',
        'dinner',
        'custom_pre',
      ]);
    },
  );
}
