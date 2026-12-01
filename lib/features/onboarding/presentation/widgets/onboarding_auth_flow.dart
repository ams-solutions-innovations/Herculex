import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/utils/auth_validator.dart';
import 'package:herculex/features/auth/domain/auth_outcomes.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_email_page.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_slide_switcher.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_welcome_page.dart';

/// The way into an account: the welcome page (Apple, Google, email) and the
/// email form in its sign-up and sign-in modes, sliding between them.
///
/// First-run onboarding and the account sign-in page both use it. They
/// differ only around it: what a session leads to, whether the person may
/// carry on without an account, and whether there is a page to go back to.
class OnboardingAuthFlow extends ConsumerStatefulWidget {
  const OnboardingAuthFlow({
    super.key,
    required this.onSignedIn,
    this.onContinueWithoutAccount,
    this.onExit,
  });

  /// Called once sign-in or sign-up has produced a session.
  final VoidCallback onSignedIn;

  /// Null hides "Continue without an account".
  final VoidCallback? onContinueWithoutAccount;

  /// Back from the welcome page. Null shows no back button there.
  final VoidCallback? onExit;

  @override
  ConsumerState<OnboardingAuthFlow> createState() => _OnboardingAuthFlowState();
}

enum _AuthStage { welcome, email }

class _OnboardingAuthFlowState extends ConsumerState<OnboardingAuthFlow> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _rateLimiter = AuthRateLimiter();

  _AuthStage _stage = _AuthStage.welcome;
  bool _register = true;
  bool _busy = false;

  /// Which way the last page change went; the slide follows it.
  SlideDirection _direction = SlideDirection.forward;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  /// Moves to [stage] (and, for the email form, [register] mode), sliding
  /// the new page in from the side [direction] names.
  void _go(_AuthStage stage, SlideDirection direction, {bool? register}) =>
      setState(() {
        _direction = direction;
        _stage = stage;
        if (register != null) _register = register;
      });

  String _cleanError(Object error) =>
      '$error'.replaceAll('Exception: ', '').replaceAll('AuthException: ', '');

  Future<void> _runAuth(
    Future<void> Function() action,
    String successMessage,
  ) async {
    setState(() => _busy = true);
    try {
      await action();
      _rateLimiter.recordSuccess();
      if (!mounted) return;
      _showMessage(successMessage);
      widget.onSignedIn();
    } on EmailConfirmationPending catch (pending) {
      // Not a failure: the account exists and the session follows once the
      // emailed link is tapped, so stay on the form and say where to look.
      // Neither a success nor a failure for the rate limiter: counting it as
      // a success would let a throwaway sign-up clear the failure lockout.
      AppNotice.showWith(
        ref,
        '$pending',
        title: 'Confirm your email',
        kind: AppNoticeKind.info,
      );
    } on AccountAlreadyExists catch (exists) {
      // The address is right, only the mode was wrong: flip to sign-in with
      // what was typed still in place. Not a failed attempt either.
      if (!mounted) return;
      _go(_AuthStage.email, SlideDirection.forward, register: false);
      AppNotice.showWith(
        ref,
        '$exists',
        title: 'Account found',
        kind: AppNoticeKind.info,
      );
    } catch (error) {
      _rateLimiter.recordFailure();
      _showError(_cleanError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitEmailAuth() async {
    final register = _register;
    final (allowed, secondsRemaining) = _rateLimiter.canAttempt();
    if (!allowed) {
      _showError(
        'Too many failed attempts. Please wait $secondsRemaining seconds.',
      );
      return;
    }

    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    final emailError = AuthValidator.validateEmail(email);
    if (emailError != null) {
      _showError(emailError);
      return;
    }
    final passwordError = AuthValidator.validatePassword(
      password,
      isRegistration: register,
    );
    if (passwordError != null) {
      _showError(passwordError);
      return;
    }

    final repo = ref.read(authRepositoryProvider);
    await _runAuth(
      () => register
          ? repo.registerWithEmail(email: email, password: password)
          : repo.loginWithEmail(email: email, password: password),
      register ? 'Account created successfully.' : 'Signed in successfully.',
    );
  }

  Future<void> _sendPasswordReset() async {
    final (allowed, secondsRemaining) = _rateLimiter.canAttempt();
    if (!allowed) {
      _showError('Too many attempts. Please wait $secondsRemaining seconds.');
      return;
    }
    final email = _emailCtrl.text.trim();
    final emailError = AuthValidator.validateEmail(email);
    if (emailError != null) {
      _showError(emailError);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(email);
      _showMessage('Password reset email sent.');
    } catch (error) {
      _showError(_cleanError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apple() => _runAuth(
    ref.read(authRepositoryProvider).signInWithApple,
    'Signed in with Apple.',
  );

  Future<void> _google() => _runAuth(
    ref.read(authRepositoryProvider).signInWithGoogle,
    'Signed in with Google.',
  );

  void _showMessage(String message) => AppNotice.of(context).show(message);

  void _showError(String message) {
    AppNotice.showWith(
      ref,
      message.trim().isEmpty ? 'Check your connection and retry' : message,
      title: "Couldn't sign in",
      kind: AppNoticeKind.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingSlideSwitcher(
      direction: _direction,
      child: KeyedSubtree(
        key: ValueKey(
          _stage == _AuthStage.email ? 'email-$_register' : 'welcome',
        ),
        child: switch (_stage) {
          _AuthStage.welcome => OnboardingWelcomePage(
            busy: _busy,
            onBack: widget.onExit,
            onApple: _apple,
            onGoogle: _google,
            onEmail: () =>
                _go(_AuthStage.email, SlideDirection.forward, register: true),
            onSignIn: () =>
                _go(_AuthStage.email, SlideDirection.forward, register: false),
            onContinueWithoutAccount: widget.onContinueWithoutAccount,
          ),
          _AuthStage.email => OnboardingEmailPage(
            register: _register,
            busy: _busy,
            emailCtrl: _emailCtrl,
            passwordCtrl: _passwordCtrl,
            onBack: () => _go(_AuthStage.welcome, SlideDirection.back),
            onSubmit: _submitEmailAuth,
            // Sign-in sits "after" sign-up: switching to it moves forward.
            onToggleMode: () => _go(
              _AuthStage.email,
              _register ? SlideDirection.forward : SlideDirection.back,
              register: !_register,
            ),
            onForgotPassword: _sendPasswordReset,
            onApple: _apple,
            onGoogle: _google,
          ),
        },
      ),
    );
  }
}
