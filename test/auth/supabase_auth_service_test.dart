import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/features/auth/data/supabase_auth_service.dart';
import 'package:herculex/features/auth/domain/auth_outcomes.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ios = PlatformCapabilities(isWeb: false, platform: TargetPlatform.iOS);

/// A client whose every HTTP call is answered by [handler] — no network.
SupabaseClient _client(http.Response Function(http.Request) handler) =>
    SupabaseClient(
      'https://test.supabase.co',
      'anon-key',
      httpClient: MockClient((request) async => handler(request)),
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );

http.Response _json(int status, Map<String, Object?> body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// What `POST /auth/v1/signup` returns while email confirmation is on:
/// the user exists, but there is no session until the link is tapped.
final _unconfirmedUser = <String, Object?>{
  'id': '11111111-1111-1111-1111-111111111111',
  'aud': 'authenticated',
  'role': '',
  'email': 'athlete@example.com',
  'app_metadata': {
    'provider': 'email',
    'providers': ['email'],
  },
  'user_metadata': <String, Object?>{},
  'identities': <Object?>[],
  'created_at': '2026-12-01T07:17:00Z',
  'confirmation_sent_at': '2026-12-01T07:17:00Z',
};

class _RecordingGoogleSignIn extends Fake implements GoogleSignIn {
  int signInCalls = 0;

  @override
  Future<GoogleSignInAccount?> signIn() async {
    signInCalls++;
    return null;
  }
}

void main() {
  group('SupabaseAuthService', () {
    test(
      'sign-up awaiting email confirmation is reported as pending, not as an '
      'error',
      () async {
        final service = SupabaseAuthService(
          _client((_) => _json(200, _unconfirmedUser)),
          capabilities: _ios,
        );

        await expectLater(
          service.registerWithEmail(
            email: 'athlete@example.com',
            password: 'long-enough-password',
          ),
          throwsA(isA<EmailConfirmationPending>()),
        );
      },
    );

    test(
      'Supabase errors surface as an AuthFailure carrying only the message',
      () async {
        final service = SupabaseAuthService(
          _client(
            (_) => _json(400, {
              'code': 400,
              'error_code': 'invalid_credentials',
              'msg': 'Invalid login credentials',
            }),
          ),
          capabilities: _ios,
        );

        final error = await service
            .loginWithEmail(email: 'athlete@example.com', password: 'wrong-pw')
            .then<Object?>((_) => null, onError: (Object e) => e);

        expect(error, isA<AuthFailure>());
        expect('$error', 'Invalid login credentials');
      },
    );

    test('Google on iOS without an iOS client id fails cleanly instead of '
        'reaching the native SDK, which aborts the app', () async {
      final google = _RecordingGoogleSignIn();
      final service = SupabaseAuthService(
        _client((_) => _json(500, {})),
        googleSignIn: google,
        capabilities: _ios,
        googleWebClientId: 'web-client.apps.googleusercontent.com',
        googleIosClientId: '',
      );

      await expectLater(
        service.signInWithGoogle(),
        throwsA(isA<AuthFailure>()),
      );
      expect(google.signInCalls, 0);
    });
  });
}
