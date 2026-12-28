import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/features/watch/application/watch_layout_provider.dart';
import 'package:herculex/features/watch/application/watch_palettes.dart';
import 'package:herculex/features/watch/presentation/widgets/watch_colours_tab.dart';
import 'package:herculex/features/watch/presentation/widgets/watch_home_tab.dart';
import 'package:herculex/features/watch/presentation/widgets/watch_preview.dart';
import 'package:herculex/features/watch/presentation/widgets/watch_workout_tab.dart';

/// Arrange the Apple Watch from the phone, with a live preview.
class MyWatchView extends ConsumerStatefulWidget {
  const MyWatchView({super.key});

  @override
  ConsumerState<MyWatchView> createState() => _MyWatchViewState();
}

class _MyWatchViewState extends ConsumerState<MyWatchView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final layout = ref.watch(watchLayoutProvider);
    final palette = watchPaletteFor(
      layout.colours,
      watchPhoneColours(
        ref.watch(appColorThemeProvider),
        ref.watch(appDesignProvider),
      ),
    );

    return HxScreenShell(
      title: 'My watch',
      titleIcon: Icons.watch_rounded,
      children: [
        Center(
          child: WatchPreview(layout: layout, palette: palette),
        ),
        const SizedBox(height: 16),
        HxTopTabs(
          labels: const ['Home', 'Workout', 'Colours'],
          index: _tab,
          onChanged: (tab) => setState(() => _tab = tab),
        ),
        const SizedBox(height: 16),
        switch (_tab) {
          0 => WatchHomeTab(palette: palette),
          1 => const WatchWorkoutTab(),
          _ => const WatchColoursTab(),
        },
        const SizedBox(height: 32),
      ],
    );
  }
}
