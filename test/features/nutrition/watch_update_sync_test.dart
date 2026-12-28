import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/calendar_dates.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/analytics/domain/cns_trends.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

/// What the watch's screens read has to travel with the normal update, not only
/// when the watch asks for a sync.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(WearSyncService.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppDatabase db;
  late ProviderContainer container;
  late List<MethodCall> sent;

  setUp(() async {
    WearSyncService.resetForTesting();
    sent = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call);
      return null;
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    db = await openTestDatabase();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appDatabaseProvider.overrideWithValue(db),
        cnsTrendsProvider.overrideWith(
          (ref) async => const CnsTrendsResult(
            daily: [],
            currentLoad: 0.51,
            deloadSuggested: false,
            acuteWeeklyLoad: 0,
            chronicWeeklyLoad: 0,
          ),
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

  test('readiness goes to the watch with the normal update', () async {
    container.listen(wearSyncControllerProvider, (_, _) {});

    // The update is debounced by 750 ms.
    await Future<void>.delayed(const Duration(seconds: 2));

    final cns = sent.where((call) => call.method == 'syncCnsToWear');
    expect(cns, isNotEmpty);
    expect(cns.last.arguments, {'readiness_pct': 49, 'status': 'MODERATE'});
  });

  test('past days carry the water that was logged, not zeros', () async {
    final yesterday = container.read(localDayProvider).addDays(-1);
    await container
        .read(nutritionRepositoryProvider)
        .addWaterMl(yesterday, 750);
    container.listen(wearSyncControllerProvider, (_, _) {});

    await Future<void>.delayed(const Duration(seconds: 2));

    final macros = sent.lastWhere((call) => call.method == 'syncMacros');
    final arguments = (macros.arguments as Map).cast<String, dynamic>();
    final days =
        jsonDecode(arguments['nutrient_trends_json'] as String) as List;
    expect(days, hasLength(7));
    expect((days[5] as Map)['water'], 750);
    expect((days[4] as Map)['water'], 0);
  });
}
