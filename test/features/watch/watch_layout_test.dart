import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/design_system/tokens/hx_design.dart';
import 'package:herculex/features/nutrition/data/wear_sync_service.dart';
import 'package:herculex/features/watch/application/watch_layout_provider.dart';
import 'package:herculex/features/watch/application/watch_palettes.dart';
import 'package:herculex/features/watch/domain/watch_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<String> ids(WatchLayout layout) => [for (final t in layout.tiles) t.id];
List<String> shown(WatchLayout layout) => [
  for (final t in layout.tiles)
    if (t.shown) t.id,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WatchLayout', () {
    test('a layout survives the trip to JSON and back', () {
      final layout = WatchLayout(
        updatedAtEpochMs: 42,
        tiles: const [
          WatchTile('heart', shown: true),
          WatchTile('workout', shown: true),
          WatchTile('food', shown: false),
          WatchTile('readiness', shown: true),
          WatchTile('water', shown: false),
          WatchTile('fasting', shown: true),
        ],
        colours: 'sage',
        switches: const WatchSwitches(heart: false, askKeep: false),
      );

      final back = WatchLayout.fromJson(
        jsonDecode(jsonEncode(layout.toJson())) as Map<String, dynamic>,
      );

      expect(back.toJson(), layout.toJson());
      expect(back.updatedAtEpochMs, 42);
      expect(back.switches.heart, isFalse);
      expect(back.switches.weightColours, isTrue);
    });

    test('starts as the watch looks today', () {
      final layout = WatchLayout.standard;

      expect(shown(layout), ['workout', 'food', 'readiness', 'water']);
      expect(ids(layout), WatchLayout.tileIds);
      expect(layout.colours, WatchLayout.phoneColours);
      expect(layout.updatedAtEpochMs, 0);
      expect(layout.switches.toJson().values, everyElement(isTrue));
    });

    test('keeps a tile it does not know and adds the missing ones hidden', () {
      final layout = WatchLayout.fromJson({
        'tiles': [
          {'id': 'sleep', 'shown': true},
          {'id': 'water', 'shown': true},
          {'id': 'water', 'shown': false},
        ],
      });

      expect(ids(layout).take(2), ['sleep', 'water']);
      expect(ids(layout).toSet(), {'sleep', ...WatchLayout.tileIds});
      expect(ids(layout).length, WatchLayout.tileIds.length + 1);
      // Workout cannot be hidden, so it comes back shown.
      expect(shown(layout), ['sleep', 'water', 'workout']);
    });

    test('never hides Workout', () {
      final layout = WatchLayout.fromJson({
        'tiles': [
          {'id': 'workout', 'shown': false},
        ],
      });

      expect(shown(layout), contains('workout'));
    });

    test('reads junk as the standard layout', () {
      final layout = WatchLayout.fromJson({
        'updatedAtEpochMs': 'yesterday',
        'tiles': 'many',
        'colours': 7,
        'switches': null,
      });

      expect(layout.toJson(), WatchLayout.standard.toJson());
    });

    test('the newest edit wins, and a tie keeps this one', () {
      final mine = WatchLayout.standard.copyWith(
        updatedAtEpochMs: 10,
        colours: 'sage',
      );
      final theirs = WatchLayout.standard.copyWith(
        updatedAtEpochMs: 11,
        colours: 'pinky',
      );

      expect(mine.newer(theirs).colours, 'pinky');
      expect(theirs.newer(mine).colours, 'pinky');
      expect(mine.newer(mine.copyWith(colours: 'black')).colours, 'sage');
    });
  });

  group('watch colours', () {
    test('every theme and the Sage design has a palette', () {
      expect(watchPalettes().keys, [
        for (final theme in AppColorTheme.values) theme.name,
        'sage',
      ]);
    });

    test('Classic Blue is the palette the watch already draws', () {
      expect(watchPalettes()['classicBlue'], {
        'hero': 0x0A84FF,
        'ink': 0xFFFFFF,
        'deep': anything,
        'card': 0x161E2E,
        'button': 0x202A3C,
        'line': 0x3B4C69,
        'edge': 0x2B374E,
        'sub': 0xCBD5E1,
        'muted': 0x94A3B8,
        'rep': 0x4DA3FF,
        'food': 0x30D158,
        'ready': 0xBF5AF2,
        'fast': 0x64D2FF,
        'water': 0x4DA3FF,
      });
    });

    test('text on a light hero is dark, on a deep one white', () {
      final palettes = watchPalettes();

      expect(palettes['sage']!['hero'], 0x4BE3A0);
      expect(palettes['sage']!['ink'], 0x06130C);
      for (final light in ['vividGreen', 'sunnyYellow', 'oceanTeal']) {
        expect(palettes[light]!['ink'], lessThan(0x404040), reason: light);
      }
      for (final dark in ['siriousBlack', 'pinky', 'royalViolet']) {
        expect(palettes[dark]!['ink'], 0xFFFFFF, reason: dark);
      }
    });

    test('white stays readable on the darker shade of every theme', () {
      for (final entry in watchPalettes().entries) {
        if (entry.key == 'classicBlue') continue;
        final deep = Color(0xFF000000 | entry.value['deep']!);
        expect(
          1.05 / (deep.computeLuminance() + 0.05),
          greaterThan(4.0),
          reason: entry.key,
        );
      }
    });

    test('the Simplified design is its own colour choice', () {
      expect(
        watchPhoneColours(AppColorTheme.pinky, HxDesign.standard),
        'pinky',
      );
      expect(watchPhoneColours(AppColorTheme.pinky, HxDesign.sage), 'sage');
    });
  });

  group('sending it to the watch', () {
    const channel = MethodChannel(WearSyncService.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late SharedPreferences prefs;
    late List<Map<String, dynamic>> sent;

    ProviderContainer open() {
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      return container;
    }

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      WearSyncService.resetForTesting();
      sent = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'syncWatchLayout') {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          sent.add(
            jsonDecode(args['layout_json'] as String) as Map<String, dynamic>,
          );
        }
        return null;
      });
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
      WearSyncService.resetForTesting();
    });

    test('sends at start, and again when the phone changes colour or design, '
        'and when the arrangement changes', () async {
      final container = open();
      container.listen(watchLayoutSyncProvider, (_, _) {});
      await pumpEventQueue();

      expect(sent, hasLength(1));
      expect(sent.last['version'], 1);
      expect(sent.last['colours'], 'phone');
      expect(sent.last['phoneColours'], 'classicBlue');
      expect(
        (sent.last['palettes'] as Map)['classicBlue'],
        containsPair('hero', 0x0A84FF),
      );

      container.read(appColorThemeProvider.notifier).set(AppColorTheme.pinky);
      await pumpEventQueue();
      expect(sent, hasLength(2));
      expect(sent.last['phoneColours'], 'pinky');

      container.read(appDesignProvider.notifier).set(HxDesign.sage);
      await pumpEventQueue();
      expect(sent, hasLength(3));
      expect(sent.last['phoneColours'], 'sage');

      container
          .read(watchLayoutProvider.notifier)
          .edit(
            (layout) => layout.copyWith(
              switches: layout.switches.copyWith(heart: false),
            ),
          );
      await pumpEventQueue();
      expect(sent, hasLength(4));
      expect((sent.last['switches'] as Map)['heart'], isFalse);
      expect(sent.last['updatedAtEpochMs'], greaterThan(0));
    });

    test('sends nothing to a Wear OS watch', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final container = open();
      container.listen(watchLayoutSyncProvider, (_, _) {});
      await pumpEventQueue();

      expect(sent, isEmpty);
    });

    test(
      'an edit is kept, and an older one from the watch does not undo it',
      () {
        final notifier = open().read(watchLayoutProvider.notifier);
        notifier.edit((layout) => layout.copyWith(colours: 'sage'));

        final again = open();
        final kept = again.read(watchLayoutProvider);
        expect(kept.colours, 'sage');
        expect(kept.updatedAtEpochMs, greaterThan(0));

        final restored = again.read(watchLayoutProvider.notifier);
        restored.adopt(kept.copyWith(colours: 'pinky', updatedAtEpochMs: 1));
        expect(again.read(watchLayoutProvider).colours, 'sage');
        restored.adopt(
          kept.copyWith(
            colours: 'pinky',
            updatedAtEpochMs: kept.updatedAtEpochMs + 1,
          ),
        );
        expect(again.read(watchLayoutProvider).colours, 'pinky');
      },
    );
  });

  test('the palettes follow the phone tokens', () {
    final dark = HxColors.of(Brightness.dark, AppColorTheme.royalViolet);
    expect(
      watchPalettes()['royalViolet']!['card'],
      dark.surfaceContainer.toARGB32() & 0xFFFFFF,
    );
  });
}
