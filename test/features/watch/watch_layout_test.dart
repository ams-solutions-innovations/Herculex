import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/hx_colors.dart';
import 'package:herculex/design_system/tokens/hx_design.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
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

class _FixedClock implements Clock {
  @override
  DateTime now() => DateTime.fromMillisecondsSinceEpoch(5000);
}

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

    test('moving and hiding keeps a tile this version does not know', () {
      final layout = WatchLayout.fromJson({
        'tiles': [
          {'id': 'sleep', 'shown': true},
          {'id': 'workout', 'shown': true},
          {'id': 'food', 'shown': true},
        ],
      });

      final moved = layout
          .withTileAt('food', 0)
          .withTileShown('food', shown: false)
          .withTileShown('workout', shown: false);

      expect(ids(moved).first, 'food');
      expect(ids(moved).last, 'sleep');
      expect(shown(moved), ['workout', 'sleep']);
      expect(moved.withTileAt('sleep', 0), same(moved));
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

  test('an edit on the phone is stamped with the app clock', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        clockProvider.overrideWithValue(_FixedClock()),
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(watchLayoutProvider.notifier);

    notifier.edit((l) => l.copyWith(colours: 'sage'));
    expect(container.read(watchLayoutProvider).updatedAtEpochMs, 5000);

    // A clock that has not moved still makes the next edit newer.
    notifier.edit((l) => l.copyWith(colours: 'pinky'));
    expect(container.read(watchLayoutProvider).updatedAtEpochMs, 5001);
  });

  group('watch colours', () {
    test('every theme and Simplified design has a palette', () {
      expect(watchPalettes().keys, [
        for (final theme in AppColorTheme.values) theme.name,
        'sage',
        'ink',
        'frost',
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

  group('arranged on the watch', () {
    const channel = MethodChannel(WearSyncService.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late SharedPreferences prefs;
    late List<MethodCall> sent;
    late ProviderContainer container;

    setUp(() async {
      WearSyncService.resetForTesting();
      sent = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        sent.add(call);
        return null;
      });
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      // Creating the service hooks the channel up, as the app does at start.
      container.read(wearSyncServiceProvider);
    });

    tearDown(() {
      container.dispose();
      messenger.setMockMethodCallHandler(channel, null);
      WearSyncService.resetForTesting();
    });

    Future<void> fromWatch(String id, String layoutJson) async {
      await messenger.handlePlatformMessage(
        WearSyncService.channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onWatchLayoutCommand', {
            'command_json': jsonEncode({
              'commandId': id,
              'layout_json': layoutJson,
            }),
          }),
        ),
        (_) {},
      );
      await pumpEventQueue();
    }

    String arranged(int at, String colours) => jsonEncode(
      WatchLayout.standard
          .copyWith(updatedAtEpochMs: at, colours: colours)
          .toJson(),
    );

    List<Object?> acknowledged() => [
      for (final call in sent)
        if (call.method == 'markWatchLayoutCommandApplied')
          (call.arguments as Map)['command_id'],
    ];

    test('the watch\'s edit is kept and acknowledged', () async {
      container.read(watchLayoutInboxProvider);
      await fromWatch('a', arranged(50, 'sage'));

      expect(container.read(watchLayoutProvider).colours, 'sage');
      expect(acknowledged(), ['a']);
    });

    test('an older edit changes nothing and is still acknowledged', () async {
      container.read(watchLayoutInboxProvider);
      await fromWatch('new', arranged(50, 'sage'));
      await fromWatch('old', arranged(40, 'pinky'));

      expect(container.read(watchLayoutProvider).colours, 'sage');
      expect(acknowledged(), ['new', 'old']);
    });

    test('an edit that arrives before the app listens waits for it', () async {
      await fromWatch('early', arranged(50, 'sage'));
      expect(acknowledged(), isEmpty);

      container.read(watchLayoutInboxProvider);
      await pumpEventQueue();

      expect(container.read(watchLayoutProvider).colours, 'sage');
      expect(acknowledged(), ['early']);
    });

    test(
      'an unreadable edit is dropped instead of being sent forever',
      () async {
        container.read(watchLayoutInboxProvider);
        await fromWatch('broken', 'not json');

        expect(container.read(watchLayoutProvider), isA<WatchLayout>());
        expect(container.read(watchLayoutProvider).updatedAtEpochMs, 0);
        expect(acknowledged(), ['broken']);
      },
    );

    test('the message offers the same colours as the phone page', () {
      final message =
          jsonDecode(
                encodeWatchLayout(WatchLayout.standard, phoneColours: 'sage'),
              )
              as Map<String, dynamic>;
      final choices = message['choices'] as List;

      expect(choices.first, {'id': 'phone', 'name': 'Same as phone'});
      expect(
        [for (final c in choices) (c as Map)['id']],
        [for (final c in watchColourChoices) c.id],
      );
      expect([
        for (final c in choices.skip(1)) (c as Map)['id'],
      ], everyElement(isIn((message['palettes'] as Map).keys)));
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
