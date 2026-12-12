import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/synced_preferences.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/auth/data/local_account_wiper.dart';
import 'package:herculex/features/health/application/health_reconnect_provider.dart';
import 'package:herculex/features/health/data/health_grant_store.dart';
import 'package:herculex/features/health/data/health_reconnect_prompt.dart';
import 'package:herculex/features/health/presentation/health_reconnect_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/test_database.dart';

const _ios = PlatformCapabilities(isWeb: false, platform: TargetPlatform.iOS);

/// The health permission belongs to the phone, so clearing it for another
/// account leaves HealthKit granted and the app not reading. The new account
/// is asked to reconnect instead of being shown empty screens.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const flag = HealthReconnectPrompt.key;
  const grant = HealthGrantStore.syncKey;

  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  group('the wipe', () {
    late AppDatabase db;
    setUp(() async => db = await openTestDatabase());
    tearDown(() => db.close());

    Future<SharedPreferences> wipe(
      Map<String, Object> values, {
      bool keepDeviceScoped = true,
    }) async {
      final prefs = await prefsWith(values);
      await LocalAccountWiper(
        database: db,
        preferences: prefs,
      ).wipe(keepDeviceScoped: keepDeviceScoped);
      return prefs;
    }

    test('on a switch remembers that Health was connected', () async {
      final prefs = await wipe({grant: true});

      expect(prefs.getBool(flag), isTrue);
      expect(prefs.getBool(grant), isNull);
    });

    test('and still remembers after a second switch', () async {
      final prefs = await wipe({flag: true});

      expect(prefs.getBool(flag), isTrue);
    });

    test('asks nothing where Health was never connected', () async {
      final prefs = await wipe({'theme_mode': 'dark'});

      expect(prefs.getBool(flag), isNull);
    });

    test('leaves nothing behind when everything is erased', () async {
      final prefs = await wipe({grant: true}, keepDeviceScoped: false);

      expect(prefs.getKeys(), isEmpty);
    });

    test('the prompt belongs to this phone, not to the account', () {
      expect(SyncedPreferenceKeys.isSynced(flag), isFalse);
    });
  });

  group('the prompt', () {
    ProviderContainer containerFor(
      SharedPreferences prefs, {
      PlatformCapabilities capabilities = _ios,
    }) {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          platformCapabilitiesProvider.overrideWithValue(capabilities),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('is up after a wipe, until dismissed', () async {
      final prefs = await prefsWith({flag: true});
      final container = containerFor(prefs);
      expect(container.read(healthReconnectPromptProvider), isTrue);

      await container.read(healthReconnectPromptProvider.notifier).dismiss();

      expect(container.read(healthReconnectPromptProvider), isFalse);
      expect(prefs.getBool(flag), isNull);
    });

    test('is not up once Health is connected', () async {
      final container = containerFor(
        await prefsWith({flag: true, grant: true}),
      );

      expect(container.read(healthReconnectPromptProvider), isFalse);
    });

    test('is not up where there is no health store', () async {
      final container = containerFor(
        await prefsWith({flag: true}),
        capabilities: const PlatformCapabilities.web(),
      );

      expect(container.read(healthReconnectPromptProvider), isFalse);
    });

    testWidgets('the card names the store and can be dismissed', (
      tester,
    ) async {
      final prefs = await prefsWith({flag: true});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            platformCapabilitiesProvider.overrideWithValue(_ios),
          ],
          child: const MaterialApp(home: Scaffold(body: HealthReconnectCard())),
        ),
      );
      await tester.pump();

      expect(find.text('Reconnect Apple Health'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pumpAndSettle();

      expect(find.text('Reconnect Apple Health'), findsNothing);
    });
  });
}
