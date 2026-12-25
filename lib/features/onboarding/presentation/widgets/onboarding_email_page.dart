import 'package:flutter/material.dart';
import 'package:herculex/core/utils/auth_validator.dart';
import 'package:herculex/design_system/components/premium_button.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/legal/presentation/legal_consent_note.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_controls.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_scaffold.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_welcome_page.dart';

/// Room below the email field's caret that focusing it scrolls into view:
/// enough for the password field and the line under it, so the password
/// can't hide below the keyboard while the email is typed.
const _revealPasswordBelow = EdgeInsets.fromLTRB(20, 20, 20, 150);

/// Email + password sign-up ([register]) or sign-in. The fields lead, since
/// choosing email is what brought the user here, with the button right under
/// them; Apple and Google follow. Everything scrolls as one page: a pinned
/// button bar used to cut the form off in a hard line above it.
class OnboardingEmailPage extends StatefulWidget {
  const OnboardingEmailPage({
    super.key,
    required this.register,
    required this.busy,
    required this.emailCtrl,
    required this.passwordCtrl,
    required this.onBack,
    required this.onSubmit,
    required this.onToggleMode,
    required this.onForgotPassword,
    required this.onApple,
    required this.onGoogle,
  });

  final bool register;
  final bool busy;
  final TextEditingController emailCtrl;
  final TextEditingController passwordCtrl;
  final VoidCallback onBack;
  final VoidCallback onSubmit;
  final VoidCallback onToggleMode;
  final VoidCallback onForgotPassword;
  final VoidCallback onApple;
  final VoidCallback onGoogle;

  @override
  State<OnboardingEmailPage> createState() => _OnboardingEmailPageState();
}

class _OnboardingEmailPageState extends State<OnboardingEmailPage> {
  final _passwordFocus = FocusNode();
  bool _obscure = true;

  @override
  void dispose() {
    _passwordFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final text = Theme.of(context).textTheme;
    final register = widget.register;
    return OnboardingScaffold(
      topPadding: 8,
      onBack: widget.onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ModeBadge(register: register),
          const SizedBox(height: 14),
          OnboardingHeading(
            title: register ? 'Create your account' : 'Welcome back',
            subtitle: register
                ? 'Your profile, programs and logs stay with you across '
                      'devices and your watch.'
                : 'Sign in to pick up where you left off.',
          ),
          const SizedBox(height: 20),
          OnboardingField(
            label: 'Email',
            hint: 'you@example.com',
            controller: widget.emailCtrl,
            keyboardType: TextInputType.emailAddress,
            maxLength: AuthValidator.maxEmailLength,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _passwordFocus.requestFocus(),
            scrollPadding: _revealPasswordBelow,
          ),
          const SizedBox(height: 16),
          OnboardingField(
            label: 'Password',
            hint: register ? 'Create a password' : 'Your password',
            controller: widget.passwordCtrl,
            focusNode: _passwordFocus,
            keyboardType: TextInputType.visiblePassword,
            obscureText: _obscure,
            maxLength: AuthValidator.maxPasswordLength,
            autofillHints: [
              register ? AutofillHints.newPassword : AutofillHints.password,
            ],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!widget.busy) widget.onSubmit();
            },
            suffix: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: hx.onSurfaceVariant,
                size: 20,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
          if (register)
            _PasswordRule(controller: widget.passwordCtrl)
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: widget.busy ? null : widget.onForgotPassword,
                child: Text(
                  'Forgot password?',
                  style: TextStyle(
                    color: hx.primaryText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Opacity(
            opacity: widget.busy ? 0.45 : 1,
            child: PremiumButton(
              expand: true,
              text: widget.busy
                  ? 'Please wait...'
                  : (register ? 'Create account' : 'Sign in'),
              onTap: widget.busy ? () {} : widget.onSubmit,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: Divider(color: hx.outlineVariant)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'or',
                  style: text.bodySmall?.copyWith(color: hx.onSurfaceVariant),
                ),
              ),
              Expanded(child: Divider(color: hx.outlineVariant)),
            ],
          ),
          const SizedBox(height: 14),
          OnboardingSocialButtons(
            onApple: widget.onApple,
            onGoogle: widget.onGoogle,
            busy: widget.busy,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                TextButton(
                  onPressed: widget.busy ? null : widget.onToggleMode,
                  child: Text.rich(
                    TextSpan(
                      text: register
                          ? 'Already have an account? '
                          : 'New to Herculex? ',
                      style: text.bodyMedium?.copyWith(
                        color: hx.onSurfaceVariant,
                      ),
                      children: [
                        TextSpan(
                          text: register ? 'Sign in' : 'Create an account',
                          style: TextStyle(
                            color: hx.primaryText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const LegalConsentNote(),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// Which form this is, at a glance: creating an account and signing in each
/// have their own icon, colour and label, so the two never look alike.
class _ModeBadge extends StatelessWidget {
  const _ModeBadge({required this.register});

  final bool register;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    // The brand colour for something new; the warm accent for coming back.
    final color = register ? hx.primary : hx.quickAdd;
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          alignment: Alignment.center,
          child: Icon(
            register ? Icons.person_add_alt_1_rounded : Icons.login_rounded,
            color: color,
            size: 26,
          ),
        ),
        const SizedBox(width: 14),
        Text(
          register ? 'New account' : 'Returning member',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: context.hxTextOn(color),
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }
}

/// The sign-up password requirement, ticked off live as it is met. Sign-in
/// doesn't show it: an existing password is whatever it already is.
class _PasswordRule extends StatelessWidget {
  const _PasswordRule({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final text = Theme.of(context).textTheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final met = value.text.length >= AuthValidator.minPasswordLength;
        final color = met ? hx.success : hx.onSurfaceVariant;
        return Padding(
          padding: const EdgeInsets.only(top: 10, left: 2),
          child: Row(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  met ? Icons.check_circle_rounded : Icons.circle_outlined,
                  key: ValueKey(met),
                  size: 16,
                  color: color,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'At least ${AuthValidator.minPasswordLength} characters',
                style: text.bodySmall?.copyWith(color: color),
              ),
            ],
          ),
        );
      },
    );
  }
}
