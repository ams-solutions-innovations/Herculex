import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/env.dart';
import 'package:herculex/features/auth/domain/auth_outcomes.dart';
import 'package:herculex/features/auth/domain/auth_provider_service.dart';
import 'package:herculex/features/auth/domain/auth_redirect.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
// `AuthProvider` below always means the app's own domain enum; Supabase names
// its equivalent `OAuthProvider`, so there is no collision.
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed credential provider. Replaces the native Kotlin
/// `FirebaseAuthRepository` reached over the `com.ams.herculex/auth`
/// `MethodChannel`.
///
/// Being pure Dart, this works on iOS — the Firebase bridge never did (there
/// was no `GoogleService-Info.plist`, no Podfile, and no native implementation,
/// so every call threw `MissingPluginException`).
class SupabaseAuthService implements AuthProviderService {
  SupabaseAuthService(
    this._client, {
    GoogleSignIn? googleSignIn,
    PlatformCapabilities? capabilities,
    String? googleWebClientId,
    String? googleIosClientId,
  }) : _googleSignInOverride = googleSignIn,
       _caps = capabilities ?? PlatformCapabilities.current(),
       _googleWebClientId = googleWebClientId ?? Env.googleWebClientId,
       _googleIosClientId = googleIosClientId ?? Env.googleIosClientId;

  final SupabaseClient _client;
  final PlatformCapabilities _caps;
  final GoogleSignIn? _googleSignInOverride;
  final String _googleWebClientId;
  final String _googleIosClientId;

  /// Native account-picker sign-in. Created on first use, and never on the
  /// web: the web build signs in through Supabase's OAuth redirect instead,
  /// and the web flavour of `google_sign_in` rejects `serverClientId`.
  late final GoogleSignIn _googleSignIn =
      _googleSignInOverride ??
      GoogleSignIn(
        // Supabase verifies the ID token against the *web* client id even
        // on Android, so it goes in `serverClientId`, not `clientId`.
        serverClientId: _googleWebClientId.isEmpty ? null : _googleWebClientId,
        clientId: _googleIosClientId.isEmpty ? null : _googleIosClientId,
      );

  /// Every provider-specific exception becomes an [AuthFailure] here, so the
  /// UI only ever sees a sentence it can show as-is. [AuthFailure],
  /// [EmailConfirmationPending], [AccountAlreadyExists] and
  /// [AuthRedirectStarted] pass through. [method] names the sign-in option
  /// ("Apple") for messages that need it.
  Future<T> _guard<T>(Future<T> Function() body, {String? method}) async {
    try {
      return await body();
    } on AuthException catch (e) {
      throw AuthFailure(failureMessage(e, method: method));
    } on SignInWithAppleAuthorizationException catch (e) {
      throw AuthFailure(
        e.code == AuthorizationErrorCode.canceled
            ? 'Apple sign-in was cancelled.'
            : 'Apple sign-in failed (${e.code.name}). Please try again.',
      );
    }
  }

  /// The sentence shown for a Supabase auth error. Most server messages
  /// already read fine ("Invalid login credentials"); these do not.
  @visibleForTesting
  static String failureMessage(AuthException error, {String? method}) =>
      switch (error.code) {
        // "Provider (issuer "https://appleid.apple.com") is not enabled":
        // the provider is switched off in the Supabase dashboard.
        'provider_disabled' =>
          "Sign in with ${method ?? 'this option'} isn't switched on yet. "
              'Use email for now.',
        // Covers both the per-address cooldown and the project-wide hourly
        // cap of Supabase's built-in mailer.
        'over_email_send_rate_limit' =>
          'Too many emails were sent just now. Please wait a few minutes, '
              'then try again.',
        // Supabase's built-in mailer delivers only to the project team; seen
        // until custom SMTP is set up.
        'email_address_not_authorized' =>
          "We couldn't send an email to this address. Please try again later.",
        _ => error.message,
      };

  /// Where Supabase sends the browser (or the app) back after an emailed
  /// link or an OAuth hop. Native builds use the deep link; the web uses its
  /// own origin, so production, preview deploys and localhost all work as
  /// long as they are on the Supabase redirect allowlist.
  String _redirectUrl([String path = '']) =>
      _caps.isWeb ? '${Uri.base.origin}$path' : Env.authCallbackUrl;

  @override
  Future<AuthSession?> getCurrentUser() async {
    final session = _client.auth.currentSession;
    return session == null ? null : mapSession(session);
  }

  @override
  Stream<AuthSession?> authStateChanges() => reportLinkFailures(
    _client.auth.onAuthStateChange,
  ).map((event) => event.session == null ? null : mapSession(event.session!));

  @override
  Stream<void> passwordRecoveries() =>
      recoveriesFrom(_client.auth.onAuthStateChange);

  /// The recovery events on [source]. Like link failures, each is reported
  /// once however often Supabase replays it. Errors are dropped: they already
  /// travel through [authStateChanges].
  @visibleForTesting
  static Stream<void> recoveriesFrom(Stream<AuthState> source) =>
      source.transform(
        StreamTransformer<AuthState, void>.fromHandlers(
          handleData: (state, sink) {
            if (state.event != AuthChangeEvent.passwordRecovery) return;
            if (_reportedRecoveries[state] == true) return;
            _reportedRecoveries[state] = true;
            sink.add(null);
          },
          handleError: (_, _, _) {},
        ),
      );

  static final _reportedRecoveries = Expando<bool>();

  /// Whether an auth-stream error means an emailed link could not be used.
  /// The same stream carries token-refresh failures, which must not claim a
  /// link expired.
  @visibleForTesting
  static bool isLinkFailure(Object error) {
    if (error is! AuthException) return false;
    if (error is AuthPKCEGrantCodeExchangeError) return true;
    const codes = {
      'otp_expired',
      'flow_state_not_found',
      'flow_state_expired',
      'bad_code_verifier',
    };
    // A redirect that carries an error puts its `error_code` in statusCode.
    return codes.contains(error.code) ||
        codes.contains(error.statusCode) ||
        // The link was opened somewhere that never started the sign-up.
        error.message.startsWith('Code verifier could not be found');
  }

  /// Turns link failures on [source] into [AuthLinkFailure]. Supabase replays
  /// its whole auth history, errors included, to every new listener, and the
  /// app listens again whenever an account wipe rebuilds the providers, so
  /// each failure is passed on only once. Everything else passes untouched.
  @visibleForTesting
  static Stream<T> reportLinkFailures<T>(Stream<T> source) => source.transform(
    StreamTransformer<T, T>.fromHandlers(
      handleError: (error, stackTrace, sink) {
        if (!isLinkFailure(error)) {
          sink.addError(error, stackTrace);
        } else if (_reportedLinkFailures[error] != true) {
          _reportedLinkFailures[error] = true;
          sink.addError(AuthLinkFailure(), stackTrace);
        }
      },
    ),
  );

  static final _reportedLinkFailures = Expando<bool>();

  @override
  Future<AuthSession> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) => _guard(() async {
    final res = await _client.auth.signUp(
      email: email,
      password: password,
      data: displayName == null || displayName.trim().isEmpty
          ? null
          : {'full_name': displayName.trim()},
      emailRedirectTo: _redirectUrl(),
    );
    // A confirmed account answers sign-up with a look-alike user that has
    // no identities, and no email goes out. Without this check the user is
    // told to wait for a link that never comes.
    if (res.session == null && res.user?.identities?.isEmpty == true) {
      throw const AccountAlreadyExists();
    }
    return _require(res.session, res.user, 'registerWithEmail');
  });

  @override
  Future<AuthSession> loginWithEmail({
    required String email,
    required String password,
  }) => _guard(() async {
    final res = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    return _require(res.session, res.user, 'loginWithEmail');
  });

  @override
  Future<AuthSession> signInWithGoogle() =>
      _guard(_signInWithGoogle, method: 'Google');

  Future<AuthSession> _signInWithGoogle() async {
    if (_caps.isWeb) {
      // Full-page redirect to Google and back. supabase_flutter exchanges the
      // returned `?code=` on startup and the session arrives through
      // [authStateChanges]; there is nothing to return from here.
      await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: _redirectUrl(),
      );
      throw const AuthRedirectStarted('Google');
    }
    if (_googleWebClientId.isEmpty) {
      throw const AuthFailure(
        'Google sign-in is not configured. Build with '
        '--dart-define=GOOGLE_WEB_CLIENT_ID=...',
      );
    }
    // Without an iOS client id the native GoogleSignIn SDK raises an
    // Objective-C exception that aborts the whole app — it cannot be caught
    // from Dart. The id must also be registered as a reversed-client-id URL
    // scheme in ios/Runner/Info.plist, or the SDK aborts for that instead.
    if (_caps.isIOS && _googleIosClientId.isEmpty) {
      throw const AuthFailure(
        "Google sign-in isn't set up on iPhone yet. Use Apple or email "
        'for now.',
      );
    }

    // Native flow (account picker sheet) rather than a browser redirect — it
    // is the flow users expect on mobile and it avoids the deep-link round trip.
    final account = await _googleSignIn.signIn();
    if (account == null) {
      throw const AuthFailure('Google sign-in was cancelled.');
    }
    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null) {
      throw const AuthFailure(
        'Google sign-in returned no ID token. Check that the Android OAuth '
        'client is registered with this build\'s SHA-1 fingerprint.',
      );
    }

    final res = await _client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: auth.accessToken,
    );
    return _require(res.session, res.user, 'signInWithGoogle');
  }

  @override
  Future<AuthSession> signInWithApple() =>
      _guard(_signInWithApple, method: 'Apple');

  Future<AuthSession> _signInWithApple() async {
    // Native Sign in with Apple is only available on Apple platforms. Android
    // and the web need the redirect flow via a Service ID; until that is
    // configured we fail loudly rather than opening a broken redirect.
    final applePlatform =
        _caps.isIOS ||
        (_caps.isNative && _caps.platform == TargetPlatform.macOS);
    if (!applePlatform) {
      throw const AuthFailure(
        'Sign in with Apple is only available on iOS and macOS in this build.',
      );
    }

    final credential = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
    );
    final idToken = credential.identityToken;
    if (idToken == null) {
      throw const AuthFailure('Apple sign-in returned no identity token.');
    }

    final res = await _client.auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
    );

    // Apple only ever sends the display name on the *first* authorization, so
    // capture it now or it is lost forever.
    final given = credential.givenName;
    final family = credential.familyName;
    final full = [given, family].whereType<String>().join(' ').trim();
    if (full.isNotEmpty &&
        (res.user?.userMetadata?['full_name'] as String?) == null) {
      await _client.auth.updateUser(UserAttributes(data: {'full_name': full}));
    }

    return _require(res.session, res.user, 'signInWithApple');
  }

  @override
  Future<void> sendPasswordReset(String email) => _guard(
    () => _client.auth.resetPasswordForEmail(
      email,
      redirectTo: _redirectUrl('/reset-password'),
    ),
  );

  @override
  Future<void> updatePassword(String newPassword) => _guard(
    () => _client.auth.updateUser(UserAttributes(password: newPassword)),
  );

  @override
  Future<void> signOut() async {
    // Clear the Google account too, otherwise the next sign-in silently reuses
    // the cached account and the picker never appears. The web never created
    // one (OAuth redirect), so there is nothing to clear there.
    if (_caps.isNative) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {
        // Not signed in with Google, or Play Services unavailable — irrelevant
        // to signing out of Supabase.
      }
    }
    await _client.auth.signOut();
  }

  @override
  Future<void> deleteAccount() async {
    // `auth.users` is unreachable from the anon/authenticated roles, so the
    // delete runs service-role-side in the `delete-account` Edge Function.
    // Nothing identifying is sent: the function derives the account from the
    // verified JWT, so this request body is empty by design.
    try {
      await _client.functions.invoke('delete-account');
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['error'] is String) {
        throw AuthFailure(details['error'] as String);
      }
      throw AuthFailure(
        'Could not delete the account (${error.status}). Please try again.',
      );
    }

    // Only after the server confirmed. The access token is dead the moment
    // the auth row goes, so this is local cleanup — it must not be able to
    // fail the operation the user already got.
    try {
      await signOut();
    } catch (_) {
      // Already effectively signed out; the caller wipes the device next.
    }
  }

  AuthSession _require(Session? session, User? user, String op) {
    if (session == null) {
      // Happens when email confirmation is required: the user exists but has
      // no session until they click the link.
      if (user != null) throw const EmailConfirmationPending();
      throw AuthFailure('$op returned no session.');
    }
    return mapSession(session);
  }

  /// Supabase [Session] -> the app's existing provider-agnostic [AuthSession].
  ///
  /// Visible for testing: this mapping is the whole compatibility surface
  /// between Supabase and every screen above `AuthRepository`.
  @visibleForTesting
  static AuthSession mapSession(Session session) {
    final user = session.user;
    final meta = user.userMetadata ?? const <String, dynamic>{};
    return AuthSession(
      // NOTE: a Supabase UUID, not a Firebase uid. Existing installs are
      // forced to sign in again once; nothing in Drift stores a user id, so
      // no local data is orphaned by the change.
      uid: user.id,
      email: user.email,
      displayName:
          (meta['full_name'] ?? meta['name'] ?? meta['display_name'])
              as String?,
      photoUrl: (meta['avatar_url'] ?? meta['picture']) as String?,
      provider: switch (user.appMetadata['provider'] as String?) {
        'google' => AuthProvider.google,
        'apple' => AuthProvider.apple,
        _ => AuthProvider.emailPassword,
      },
      idToken: session.accessToken,
      isEmailVerified: user.emailConfirmedAt != null,
    );
  }
}
