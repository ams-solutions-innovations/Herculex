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

/// Sign-up was tried for an address that already has a confirmed account.
///
/// Supabase answers such a sign-up as if it had worked but sends no email,
/// so treating it as [EmailConfirmationPending] points the user at an inbox
/// that stays empty. Callers switch to sign-in instead.
class AccountAlreadyExists implements Exception {
  const AccountAlreadyExists();

  @override
  String toString() =>
      'You already have an account with this email. Sign in instead.';
}

/// An emailed link that could not be turned into a session: expired, already
/// used, or opened on a device that did not ask for it.
///
/// Not thrown by any call. It arrives on `authStateChanges` as the app is
/// opened by the link. The address is usually confirmed server-side by then,
/// so signing in with email and password works.
class AuthLinkFailure implements Exception {
  AuthLinkFailure();

  @override
  String toString() =>
      'That link has expired or was opened on another device. Sign in with '
      'your email and password.';
}
