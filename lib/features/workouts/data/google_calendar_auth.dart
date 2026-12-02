import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/env.dart';
import 'package:herculex/features/workouts/data/google_calendar_backend.dart';

/// [GoogleCalendarAuth] through the Google account on the phone.
class GoogleSignInCalendarAuth implements GoogleCalendarAuth {
  GoogleSignInCalendarAuth({
    GoogleSignIn Function()? newClient,
    DateTime Function()? now,
    this.isConfigured = true,
  }) : _newClient = newClient ?? _defaultClient,
       _now = now ?? DateTime.now;

  final GoogleSignIn Function() _newClient;
  final DateTime Function() _now;

  /// False when this build cannot run Google sign-in on this platform. The
  /// plugin is then never touched: on iOS, GoogleSignIn without an iOS
  /// client id raises an Objective-C exception that aborts the whole app,
  /// and no Dart `catch` can stop it.
  final bool isConfigured;

  /// Whether Google sign-in can run here. The web client id is needed
  /// everywhere; an iPhone also needs the iOS one (and its reversed id as a
  /// URL scheme in Info.plist). Same rule as the account sign-in in
  /// `SupabaseAuthService`.
  static bool isConfiguredFor(
    PlatformCapabilities caps, {
    String webClientId = Env.googleWebClientId,
    String iosClientId = Env.googleIosClientId,
  }) => webClientId.isNotEmpty && (!caps.isIOS || iosClientId.isNotEmpty);

  /// A sync makes one request per changed event; asking the plugin for a
  /// token each time is three platform calls apiece. Google's tokens live an
  /// hour, so one is reused for a while — a rejected one is dropped at once.
  static const _reuseFor = Duration(minutes: 10);
  String? _token;
  DateTime? _tokenAt;

  /// A fresh client for every call. On Android the plugin keeps a single
  /// native configuration, and tokens only ever cover the scopes it was
  /// configured with — the account sign-in's client (no calendar scopes)
  /// may have replaced ours since the last call.
  static GoogleSignIn _defaultClient() => GoogleSignIn(
    scopes: GoogleCalendarBackend.scopes,
    serverClientId: Env.googleWebClientId.isEmpty
        ? null
        : Env.googleWebClientId,
    clientId: Env.googleIosClientId.isEmpty ? null : Env.googleIosClientId,
  );

  /// The account behind the last token, for display.
  String? get email => _email;
  String? _email;

  @override
  Future<String?> accessToken({bool interactive = false}) async {
    if (!isConfigured) return null;
    final cached = _token;
    final at = _tokenAt;
    if (!interactive &&
        cached != null &&
        at != null &&
        _now().difference(at) < _reuseFor) {
      return cached;
    }
    try {
      final client = _newClient();
      var account = await client.signInSilently(suppressErrors: true);
      if (account == null) {
        if (!interactive) return null;
        account = await client.signIn();
        if (account == null) return null; // Picker dismissed.
      }
      // iOS restores the account without the new scopes; Android answers
      // straight away when they are granted already.
      if (interactive &&
          !await client.requestScopes(GoogleCalendarBackend.scopes)) {
        return null;
      }
      _email = account.email;
      final token = (await account.authentication).accessToken;
      _token = token;
      _tokenAt = token == null ? null : _now();
      return token;
    } catch (e) {
      // Play Services missing, the network down, consent withdrawn: all
      // mean "not connected right now", which the caller reports.
      debugPrint('GoogleSignInCalendarAuth: $e');
      if (interactive) rethrow;
      return null;
    }
  }

  @override
  Future<void> invalidate(String token) async {
    if (_token == token) _token = _tokenAt = null;
    if (!isConfigured) return;
    try {
      final account = await _newClient().signInSilently(suppressErrors: true);
      await account?.clearAuthCache();
    } catch (_) {}
  }

  /// Withdraws Herculex's Google grant, so the consent screen shows again
  /// next time. The app's own sign-in is unaffected: Supabase keeps its
  /// session independently of Google.
  Future<void> disconnect() async {
    _token = _tokenAt = null;
    if (!isConfigured) return;
    try {
      await _newClient().disconnect();
    } catch (_) {}
  }
}
