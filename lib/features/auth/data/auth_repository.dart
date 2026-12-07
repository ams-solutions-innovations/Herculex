import 'dart:async';

import 'package:herculex/features/auth/data/local_auth_repository.dart';
import 'package:herculex/features/auth/domain/auth_outcomes.dart';
import 'package:herculex/features/auth/domain/auth_provider_service.dart';
import 'package:herculex/features/auth/domain/auth_session.dart';

/// Facade over the credential provider ([AuthProviderService]) and the local
/// session cache ([LocalAuthRepository]).
///
/// Every public method signature here is unchanged from the Firebase era, so
/// no screen above this class was touched by the Supabase cutover.
class AuthRepository {
  AuthRepository({
    required LocalAuthRepository localRepository,
    required AuthProviderService authService,
  }) : _localRepository = localRepository,
       _authService = authService {
    // Replaces the old one-shot `hydrateFromNative()` pull. Subscribing means
    // token refresh, session expiry and sign-outs triggered elsewhere all keep
    // the local cache honest — none of which the imperative version noticed.
    _sub = _authService.authStateChanges().listen((session) async {
      if (session == null) {
        await _localRepository.clear();
      } else {
        await _localRepository.save(session);
      }
    }, onError: _onAuthError);
    _recoverySub = _authService.passwordRecoveries().listen(
      (_) => _onRecovery(),
    );
  }

  final LocalAuthRepository _localRepository;
  final AuthProviderService _authService;
  StreamSubscription<AuthSession?>? _sub;
  final _linkFailures = StreamController<AuthLinkFailure>.broadcast();
  AuthLinkFailure? _unseenLinkFailure;
  StreamSubscription<void>? _recoverySub;
  final _recoveries = StreamController<void>.broadcast();
  bool _unseenRecovery = false;

  void _onRecovery() {
    if (_recoveries.hasListener) {
      _recoveries.add(null);
    } else {
      _unseenRecovery = true;
    }
  }

  /// Password-reset links that signed the user in. Delivered like
  /// [linkFailures]: one that arrived before anything listened (the link that
  /// launched the app) goes to the first listener.
  Stream<void> passwordRecoveries() => Stream.multi((listener) {
    final unseen = _unseenRecovery;
    _unseenRecovery = false;
    if (unseen) listener.add(null);
    final sub = _recoveries.stream.listen(listener.add, onDone: listener.close);
    listener.onCancel = sub.cancel;
  });

  void _onAuthError(Object error, StackTrace stackTrace) {
    if (error is! AuthLinkFailure) {
      // Everything else still reaches the global error handler.
      Zone.current.handleUncaughtError(error, stackTrace);
    } else if (_linkFailures.hasListener) {
      _linkFailures.add(error);
    } else {
      _unseenLinkFailure = error;
    }
  }

  /// Emailed links that could not be used. Kept apart from [watch]: the
  /// session stream drives routing, and a bad link changes nothing there. One
  /// that failed before anything listened (the link that launched the app) is
  /// delivered to the first listener.
  Stream<AuthLinkFailure> linkFailures() => Stream.multi((listener) {
    final unseen = _unseenLinkFailure;
    _unseenLinkFailure = null;
    if (unseen != null) listener.add(unseen);
    final sub = _linkFailures.stream.listen(
      listener.add,
      onDone: listener.close,
    );
    listener.onCancel = sub.cancel;
  });

  AuthSession? get currentSession => _localRepository.currentSession;

  Stream<AuthSession?> watch() => _localRepository.watch();

  /// The current access token, read straight from the auth client.
  ///
  /// Previously this read a separately-stored copy of the Firebase ID token,
  /// which `MainActivity.toAuthSessionMap()` always mapped to null — so it
  /// returned null unconditionally. Sourcing it from the live session removes
  /// both the duplicate storage and the bug.
  Future<String?> getIdToken() async =>
      (await _authService.getCurrentUser())?.idToken;

  /// Initial synchronous reconciliation at startup, so the router does not
  /// flash the onboarding screen before [authStateChanges] delivers.
  Future<void> hydrate() async {
    final session = await _authService.getCurrentUser();
    if (session == null) {
      await _localRepository.clear();
    } else {
      await _localRepository.save(session);
    }
  }

  Future<AuthSession> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final session = await _authService.registerWithEmail(
      email: email,
      password: password,
      displayName: displayName,
    );
    await _localRepository.save(session);
    return session;
  }

  Future<AuthSession> loginWithEmail({
    required String email,
    required String password,
  }) async {
    final session = await _authService.loginWithEmail(
      email: email,
      password: password,
    );
    await _localRepository.save(session);
    return session;
  }

  Future<AuthSession> signInWithGoogle() async {
    final session = await _authService.signInWithGoogle();
    await _localRepository.save(session);
    return session;
  }

  Future<AuthSession> signInWithApple() async {
    final session = await _authService.signInWithApple();
    await _localRepository.save(session);
    return session;
  }

  Future<void> sendPasswordReset(String email) {
    return _authService.sendPasswordReset(email);
  }

  Future<void> updatePassword(String newPassword) {
    return _authService.updatePassword(newPassword);
  }

  Future<void> signOut() async {
    await _authService.signOut();
    await _localRepository.clear();
  }

  /// Deletes the remote account, then drops the cached session.
  ///
  /// This is the *server* half only. Wiping the device is deliberately not
  /// done here — see [AccountDeletionService], which owns the whole
  /// operation; this class has no business knowing about Drift or
  /// preferences.
  Future<void> deleteAccount() async {
    await _authService.deleteAccount();
    await _localRepository.clear();
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
    _recoverySub?.cancel();
    _recoverySub = null;
    _linkFailures.close();
    _recoveries.close();
  }
}
