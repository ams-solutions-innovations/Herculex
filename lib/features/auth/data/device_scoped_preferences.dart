import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/features/auth/data/local_auth_repository.dart';
import 'package:herculex/features/settings/application/night_mode_providers.dart';
import 'package:herculex/services/platform/widget_appearance.dart';

/// SharedPreferences keys that belong to this phone, not to whoever is signed
/// in. They are the only keys that survive an account switch; everything
/// else, synced or not, goes (founder decision, 2026-12-01).
///
/// * the session cache: wiping it right after sign-in would sign the new
///   account straight back out. (The bearer tokens are not here; they live in
///   the keychain via `SecureAuthStorage`.)
/// * light/dark mode, Auto night and the zone it reads, and the home-screen
///   widget look: per-screen and per-device choices, none of them personal
///   data. The bedtime Auto night stores is the account's, so it goes.
///
/// Adding a key here is a review decision, which is why
/// `local_account_wiper_test.dart` pins the exact list.
abstract final class DeviceScopedPreferenceKeys {
  static const exact = <String>{
    LocalAuthRepository.prefsKey,
    ThemeNotifier.prefsKey,
    NightPrefs.auto,
    NightPrefs.zone,
    WidgetAppearanceNotifier.themeModeKey,
    WidgetAppearanceNotifier.colorThemeKey,
    WidgetAppearanceNotifier.transparencyKey,
    WidgetAppearanceNotifier.shapeKey,
  };

  static bool isDeviceScoped(String key) => exact.contains(key);
}
