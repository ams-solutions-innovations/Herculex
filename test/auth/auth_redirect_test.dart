import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/auth/domain/auth_redirect.dart';

void main() {
  group('isTrustedAuthCallback', () {
    test('accepts the PKCE code callback from a confirmation email', () {
      expect(
        isTrustedAuthCallback(
          Uri.parse('io.supabase.herculex://login-callback/?code=abc123'),
        ),
        isTrue,
      );
    });

    test('accepts the web OAuth return to the app origin', () {
      expect(
        isTrustedAuthCallback(Uri.parse('https://app.example/?code=abc123')),
        isTrue,
      );
    });

    test('accepts an error callback so an expired link can be reported', () {
      expect(
        isTrustedAuthCallback(
          Uri.parse(
            'io.supabase.herculex://login-callback/'
            '#error=access_denied&error_description=Link+expired',
          ),
        ),
        isTrue,
      );
    });

    test('rejects tokens handed over in the link: any page could otherwise sign '
        'the user into an account it controls', () {
      for (final link in [
        'io.supabase.herculex://login-callback/#access_token=x&refresh_token=y'
            '&expires_in=3600&token_type=bearer',
        'io.supabase.herculex://login-callback/?access_token=x&refresh_token=y',
        'io.supabase.herculex://login-callback/?code=abc#access_token=x',
      ]) {
        expect(isTrustedAuthCallback(Uri.parse(link)), isFalse, reason: link);
      }
    });

    test('ignores links that are not auth callbacks at all', () {
      expect(
        isTrustedAuthCallback(Uri.parse('wear://phone/herculex/sync')),
        isFalse,
      );
    });

    test('a malformed fragment is rejected, not thrown', () {
      expect(
        isTrustedAuthCallback(
          Uri.parse('io.supabase.herculex://login-callback/#code=%E0%A4%A'),
        ),
        isFalse,
      );
    });
  });
}
