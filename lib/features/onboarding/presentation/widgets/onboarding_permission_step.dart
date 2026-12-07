import 'package:flutter/material.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_controls.dart';
import 'package:herculex/services/platform/app_permissions.dart';

/// What one permission screen says. The summary names what the app uses and
/// what for, which is also what Google Play expects in front of a prompt.
class OnboardingPermissionCopy {
  const OnboardingPermissionCopy({
    required this.icon,
    required this.title,
    required this.summary,
    required this.uses,
    required this.refused,
  });

  factory OnboardingPermissionCopy.of(
    AppPermission permission,
    PlatformCapabilities capabilities,
  ) {
    final health = capabilities.isIOS ? 'Apple Health' : 'Health Connect';
    return switch (permission) {
      AppPermission.notifications => const OnboardingPermissionCopy(
        icon: Icons.notifications_active_rounded,
        title: 'Notifications',
        summary:
            'Herculex sends notifications so you hear when your rest is over, '
            'even with the screen off.',
        uses: [
          'Rest timer and live workout',
          'Meal, fasting and supplement reminders',
          'Your weekly report',
        ],
        refused: 'Notifications are off. You can turn them on in Settings.',
      ),
      AppPermission.camera => const OnboardingPermissionCopy(
        icon: Icons.photo_camera_rounded,
        title: 'Camera',
        summary:
            'Herculex uses your camera to scan codes and take photos when you '
            'ask it to.',
        uses: [
          'Food barcodes and labels',
          'Progress and physique photos',
          'Gym Buddy QR codes',
        ],
        refused: 'The camera is off. You can turn it on in Settings.',
      ),
      AppPermission.voice => const OnboardingPermissionCopy(
        icon: Icons.mic_rounded,
        title: 'Microphone and speech',
        summary:
            'Herculex records your voice to log food, only while you make a '
            'voice entry.',
        uses: [
          'Say what you ate instead of typing it',
          'Your phone\'s speech recognition turns it into text',
        ],
        refused: 'Voice logging is off. You can turn it on in Settings.',
      ),
      AppPermission.health => OnboardingPermissionCopy(
        icon: Icons.favorite_rounded,
        title: 'Health data',
        summary:
            'Herculex reads steps, sleep, heart rate and workouts from '
            '$health to work out your recovery and daily energy.',
        uses: const [
          'Workouts from your watch count towards recovery',
          'Your workouts, water and food can be saved back',
        ],
        refused:
            '$health is not connected. You can connect it any time in '
            'Settings, under Data & Library.',
      ),
      AppPermission.calendar => const OnboardingPermissionCopy(
        icon: Icons.event_rounded,
        title: 'Calendar',
        summary:
            'Herculex uses your calendar to add your scheduled workouts, once '
            'you switch calendar sync on.',
        uses: ['Training sits next to the rest of your week'],
        refused: 'Calendar access is off. You can turn it on in Settings.',
      ),
      AppPermission.overlay => const OnboardingPermissionCopy(
        icon: Icons.bubble_chart_rounded,
        title: 'Workout bubble',
        summary:
            'Herculex draws a small workout control over other apps, only '
            'while a workout is running.',
        uses: [
          'Your set and rest timer stay in reach',
          'Android opens a settings screen where you switch it on',
        ],
        refused:
            'The workout bubble is off. You can turn it on in Settings, '
            'under Permissions.',
      ),
    };
  }

  final IconData icon;
  final String title;
  final String summary;
  final List<String> uses;

  /// Shown when the person (or the system) said no.
  final String refused;
}

/// One permission group, explained before the system asks for it.
class OnboardingPermissionStep extends StatelessWidget {
  const OnboardingPermissionStep({
    super.key,
    required this.copy,
    required this.alreadyGranted,
  });

  final OnboardingPermissionCopy copy;
  final bool alreadyGranted;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: hx.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(copy.icon, size: 34, color: hx.primaryText),
          ),
        ),
        const SizedBox(height: 20),
        OnboardingHeading(title: copy.title, subtitle: copy.summary),
        const SizedBox(height: 24),
        for (final use in copy.uses) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.check_rounded, size: 20, color: hx.primary),
              const SizedBox(width: HxSpace.x3),
              Expanded(
                child: Text(
                  use,
                  style: text.bodyMedium?.copyWith(
                    color: hx.onSurface,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (alreadyGranted) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.check_circle_rounded, size: 20, color: hx.primary),
              const SizedBox(width: HxSpace.x3),
              Text(
                'Already allowed',
                style: text.labelLarge?.copyWith(
                  color: hx.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
