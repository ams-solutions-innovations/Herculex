import 'package:herculex/features/auth/domain/auth_session.dart';

/// The credential provider behind [AuthRepository].
///
/// Extracted when Firebase (a native Kotlin `MethodChannel` impl) was replaced
/// by Supabase so that:
///   * `AuthRepository` depends on a contract rather than a concrete backend,
///   * tests can supply a fake without a live `SupabaseClient`.
///
/// The method set is deliberately identical to what `AuthRepository` already
/// called on the old `NativeAuthService`, so no caller above the repository
/// changed. The one addition is [authStateChanges], which replaces the old
/// one-shot `hydrateFromNative()` pull — the previous design could not observe
/// token refresh, session expiry, or a sign-out triggered elsewhere.
abstract interface class AuthProviderService {
  /// The session restored from persistent storage at startup, if any.
  Future<AuthSession?> getCurrentUser();

  /// Emits on sign-in, sign-out, token refresh and session expiry.
  /// Null means "no authenticated user". An emailed link that could not be
  /// used arrives as an `AuthLinkFailure` error, once.
  Stream<AuthSession?> authStateChanges();

  /// The emailed password-reset link was used; the user must now choose a new
  /// password. Emits once per recovery link that produced a session.
  Stream<void> passwordRecoveries();

  Future<AuthSession> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  });

  Future<AuthSession> loginWithEmail({
    required String email,
    required String password,
  });

  Future<AuthSession> signInWithGoogle();

  Future<AuthSession> signInWithApple();

  Future<void> sendPasswordReset(String email);

  /// Sets a new password for the signed-in user — the second half of the
  /// reset flow, once the emailed link has produced a recovery session.
  Future<void> updatePassword(String newPassword);

  Future<void> signOut();

  /// Permanently deletes the signed-in account and every row the backend
  /// holds for it, then signs out.
  ///
  /// Required by App Store Guideline 5.1.1(v) and GDPR Article 17. Only the
  /// *server* side is this method's business — wiping the device is the
  /// caller's job, because a credential-less build has an account to wipe
  /// locally but none to delete remotely.
  Future<void> deleteAccount();
}
