import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/components/hx_rising_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_breathing_guide.dart';

/// A quiet full-screen pause before bed: the guided breathing and a way out. It keeps no state and saves nothing, so it reads no providers.
class SleepWindDownView extends StatelessWidget {
  const SleepWindDownView({super.key});

  /// The height the moon and the breathing guide need together.
  static const double _moonRoom = 540;

  /// Back to wherever it was opened from, or to Sleep when it was the first
  /// screen (a notification that launched the app).
  static void leave(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.sleep);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            children: [
              Text(
                'Wind down',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Dim the lights and let your shoulders drop.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: hx.onSurfaceVariant,
                ),
              ),
              // Scrolls rather than shrinks, so large text stays large.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => Center(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          // Only where it leaves Start in view.
                          if (context.hxLook.showsDoodles &&
                              box.maxHeight >= _moonRoom) ...[
                            const HxRisingDoodle(HxDoodleId.moon, size: 96),
                            const SizedBox(height: HxSpace.x2),
                          ],
                          const SleepBreathingGuide(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => leave(context),
                  child: const Text("I'm done"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
