import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/workouts/data/google_calendar_auth.dart';

const _ios = PlatformCapabilities(isWeb: false, platform: TargetPlatform.iOS);
const _android = PlatformCapabilities(
  isWeb: false,
  platform: TargetPlatform.android,
);

void main() {
  // Regression: two crashes on 2026-12-02. On iOS, GoogleSignIn without an
  // iOS client id raises an Objective-C exception that aborts the app, so
  // Connect Google Calendar killed it.
  test(
    'never builds a GoogleSignIn client when sign-in cannot run here',
    () async {
      var built = 0;
      final auth = GoogleSignInCalendarAuth(
        newClient: () {
          built++;
          return GoogleSignIn();
        },
        isConfigured: false,
      );

      expect(await auth.accessToken(interactive: true), isNull);
      expect(await auth.accessToken(), isNull);
      expect(built, 0);
    },
  );

  test('an iPhone needs the iOS client id as well as the web one', () {
    expect(
      GoogleSignInCalendarAuth.isConfiguredFor(
        _ios,
        webClientId: 'web',
        iosClientId: '',
      ),
      isFalse,
    );
    expect(
      GoogleSignInCalendarAuth.isConfiguredFor(
        _ios,
        webClientId: 'web',
        iosClientId: 'ios',
      ),
      isTrue,
    );
    expect(
      GoogleSignInCalendarAuth.isConfiguredFor(
        _android,
        webClientId: 'web',
        iosClientId: '',
      ),
      isTrue,
    );
    expect(
      GoogleSignInCalendarAuth.isConfiguredFor(
        _android,
        webClientId: '',
        iosClientId: '',
      ),
      isFalse,
    );
  });
}
