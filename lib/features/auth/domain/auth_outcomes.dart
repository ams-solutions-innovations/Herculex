/// A sign-in step failed in a way the user can act on.
///
/// [message] is shown verbatim, so it is always a complete sentence. The
/// provider-specific exception types (Supabase's `AuthException`, Apple's
/// authorization errors) never reach the UI: their `toString()` is a debug
/// dump such as `AuthException(message: …, statusCode: …)`.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Sign-up succeeded, but the account has no session until the user taps
/// the link in the confirmation email.
///
/// Not a failure: callers keep the form on screen and show this as a notice.
/// The session arrives later through `authStateChanges` when the emailed link
/// opens the app.
class EmailConfirmationPending implements Exception {
  const EmailConfirmationPending();

  @override
  String toString() =>
      'Check your inbox and tap the link to confirm your email.';
}
