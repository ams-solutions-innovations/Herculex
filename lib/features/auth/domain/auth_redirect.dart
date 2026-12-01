/// Thrown by a sign-in method that hands the browser over to an OAuth
/// provider (Google on the web) instead of completing in place.
///
/// Not a failure: the page is about to navigate away, and the session arrives
/// when the provider redirects back and supabase_flutter exchanges the code.
/// Callers show a "redirecting" state rather than an error.
class AuthRedirectStarted implements Exception {
  const AuthRedirectStarted(this.provider);

  final String provider;

  @override
  String toString() => 'Redirecting to $provider…';
}

/// Which incoming links supabase_flutter may turn into a session.
///
/// Every flow here is PKCE, so a genuine callback carries a one-time `code`
/// (redeemable only with the verifier kept on this device) or an `error`.
/// A link that hands over `access_token`/`refresh_token` directly is never
/// produced by our flows, but supabase's default check would accept it: any
/// web page could then open `io.supabase.herculex://…#access_token=…` and
/// sign the user into an account it controls, and sync would upload their
/// data there.
bool isTrustedAuthCallback(Uri uri) {
  try {
    final fragment = Uri.splitQueryString(uri.fragment);
    bool has(String key) =>
        uri.queryParameters.containsKey(key) || fragment.containsKey(key);
    if (has('access_token') || has('refresh_token')) return false;
    return has('code') ||
        has('error') ||
        has('error_code') ||
        has('error_description');
  } on FormatException {
    return false;
  } on ArgumentError {
    return false;
  }
}
