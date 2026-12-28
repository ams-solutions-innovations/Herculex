import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/auth_validator.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/onboarding/application/permission_providers.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_auth_flow.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_intro_page.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_permission_step.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_scaffold.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_slide_switcher.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_steps.dart';
import 'package:herculex/features/onboarding/presentation/widgets/onboarding_summary_step.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/services/platform/app_permissions.dart';

/// Where the person is in the flow: sign in, the four-page intro, then the
/// numbered setup steps.
enum _Stage { auth, intro, steps }

/// The numbered setup steps. [permissions] is one screen per permission group
/// on this platform. Steps from the design that need their own services
/// (strength check, avatar, look, cycle) are not part of this build yet; the
/// progress bar counts only what is shown.
enum _Step { goal, details, activity, permissions, summary }

class OnboardingView extends ConsumerStatefulWidget {
  const OnboardingView({super.key});

  @override
  ConsumerState<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends ConsumerState<OnboardingView> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();

  _Stage _stage = _Stage.auth;
  int _introIndex = 0;
  _Step _step = _Step.goal;
  bool _stageChosen = false;

  late final List<AppPermission> _permissions = ref
      .read(appPermissionsProvider)
      .onboardingPermissions;
  int _permissionIndex = 0;
  final _granted = <AppPermission, bool>{};
  bool _requesting = false;

  /// Which way the last page change went; the slide follows it.
  SlideDirection _direction = SlideDirection.forward;
  FitnessGoal? _goal;
  ActivityLevel? _activity;
  BiologicalSex? _sex;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _weightCtrl.dispose();
    _heightCtrl.dispose();
    _targetCtrl.dispose();
    super.dispose();
  }

  // ── Navigation ──────────────────────────────────────────────────────────

  bool get _signedIn => ref.read(authSessionProvider).asData?.value != null;

  /// Already signed in (returning to finish setup): nothing to ask on the
  /// welcome page, so the flow opens on the intro.
  void _resolveInitialStage(bool signedIn) {
    // Signed out: the next session starts the flow afresh.
    if (!signedIn && _stage == _Stage.auth) _stageChosen = false;
    if (_stageChosen) return;
    // Whichever sign-in page is showing: after "Create account" the user
    // waits on the email form, and the session arrives when the emailed
    // confirmation link reopens the app.
    if (signedIn && _stage == _Stage.auth) {
      _direction = SlideDirection.forward;
      _stage = _Stage.intro;
      _stageChosen = true;
    }
  }

  void _enterIntro() => setState(() {
    _direction = SlideDirection.forward;
    _stage = _Stage.intro;
    _introIndex = 0;
    _stageChosen = true;
  });

  /// The way out of a wrong, brand-new account: an empty phone offers no
  /// other sign-out before setup is done. Nothing is asked when the right
  /// account then signs in, as there is no data to lose.
  Future<void> _useOtherAccount() async {
    await ref.read(authRepositoryProvider).signOut();
    if (!mounted) return;
    setState(() {
      _direction = SlideDirection.back;
      _stage = _Stage.auth;
    });
  }

  void _enterSteps() => setState(() {
    _direction = SlideDirection.forward;
    _stage = _Stage.steps;
    _step = _Step.goal;
    _stageChosen = true;
  });

  void _introNext() {
    if (_introIndex < introPillars.length - 1) {
      setState(() => _introIndex++);
    } else {
      _enterSteps();
    }
  }

  void _introBack() {
    if (_introIndex > 0) {
      setState(() => _introIndex--);
    } else if (!_signedIn) {
      setState(() {
        _direction = SlideDirection.back;
        _stage = _Stage.auth;
      });
    }
  }

  void _stepNext() {
    if (_step == _Step.details) {
      final name = _nameCtrl.text.trim();
      if (name.isNotEmpty) {
        final error = AuthValidator.validateUsername(name);
        if (error != null) {
          _showError(error);
          return;
        }
      }
    }
    switch (_step) {
      case _Step.goal:
        setState(() => _step = _Step.details);
      case _Step.details:
        setState(() => _step = _Step.activity);
      case _Step.activity:
        _showPermission(0);
      case _Step.permissions:
        _showPermission(_permissionIndex + 1);
      case _Step.summary:
        _complete();
    }
  }

  void _stepBack() {
    switch (_step) {
      case _Step.goal:
        setState(() {
          _direction = SlideDirection.back;
          _stage = _Stage.intro;
          _introIndex = introPillars.length - 1;
        });
      case _Step.details:
        setState(() => _step = _Step.goal);
      case _Step.activity:
        setState(() => _step = _Step.details);
      case _Step.permissions:
        _showPermission(_permissionIndex - 1);
      case _Step.summary:
        // On iPhone the permission screens only lead forward.
        _showPermission(_oneWayOn ? -1 : _permissions.length - 1);
    }
  }

  bool get _canAdvance => switch (_step) {
    _Step.goal => _goal != null,
    _Step.activity => _activity != null,
    _ => true,
  };

  /// Position among the numbered steps, counting each permission screen.
  int get _position => switch (_step) {
    _Step.goal || _Step.details || _Step.activity => _step.index,
    _Step.permissions => _Step.permissions.index + _permissionIndex,
    _Step.summary => _Step.permissions.index + _permissions.length,
  };

  int get _positions => _Step.values.length - 1 + _permissions.length;

  // ── Permissions ─────────────────────────────────────────────────────────

  /// App Review 5.1.1(iv): on iPhone the screen in front of a system prompt
  /// has one button, "Continue", and it leads to the prompt. No "Not now", no
  /// Skip, no Back; the prompt itself is where the person says no. Android
  /// keeps "Not now", which must then ask for nothing.
  bool get _oneWayOn => ref.read(platformCapabilitiesProvider).isIOS;

  /// Shows permission screen [index]; off either end it leaves for the step
  /// on that side, which also covers a platform with nothing to ask.
  void _showPermission(int index) {
    if (index < 0 || index >= _permissions.length) {
      setState(() => _step = index < 0 ? _Step.activity : _Step.summary);
      return;
    }
    setState(() {
      _step = _Step.permissions;
      _permissionIndex = index;
    });
    _readGrant(_permissions[index]);
  }

  Future<void> _readGrant(AppPermission permission) async {
    final granted = await ref
        .read(appPermissionsProvider)
        .isGranted(permission);
    if (!mounted) return;
    setState(() => _granted[permission] = granted);
  }

  OnboardingPermissionCopy _copyFor(AppPermission permission) =>
      OnboardingPermissionCopy.of(
        permission,
        ref.read(platformCapabilitiesProvider),
      );

  /// Asks the system, then moves on whatever the answer: onboarding never
  /// stops on a "no". A refusal says where it can be undone, without a
  /// button that would push the person to reverse it there and then.
  Future<void> _askPermission() async {
    if (_requesting) return;
    final index = _permissionIndex;
    final permission = _permissions[index];
    final permissions = ref.read(appPermissionsProvider);
    final copy = _copyFor(permission);
    final notices = AppNotice.of(context);

    setState(() => _requesting = true);
    final granted = await permissions.request(permission);
    if (!granted) {
      notices.show(copy.refused, title: 'Skipped', kind: AppNoticeKind.info);
    }
    if (!mounted) return;
    setState(() => _requesting = false);
    // The person may have gone back while the system prompt was up.
    if (_step == _Step.permissions && _permissionIndex == index) _stepNext();
  }

  // ── Profile ─────────────────────────────────────────────────────────────

  double? _kg(TextEditingController c) {
    final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
    if (v == null) return null;
    return ref.read(weightFormatProvider).toKg(v);
  }

  double? _cm(TextEditingController c) {
    final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
    if (v == null) return null;
    return ref.read(unitsProvider) == MeasurementUnit.metric
        ? v
        : Units.inchToCm(v);
  }

  /// The profile the answers add up to, with the skip defaults applied
  /// (Auto-calibrator, Maintenance, Male for the BMR offset).
  Profile _draftProfile() {
    final name = _nameCtrl.text.trim();
    return Profile(
      name: name.isEmpty ? null : name,
      goal: _goal ?? FitnessGoal.maintenance,
      activityLevel: _activity ?? ActivityLevel.autocalibrator,
      ageYears: int.tryParse(_ageCtrl.text.trim()),
      weightKg: _kg(_weightCtrl),
      targetWeightKg: _kg(_targetCtrl),
      heightCm: _cm(_heightCtrl),
      sex: _sex ?? BiologicalSex.male,
      preferredUnit: ref.read(unitsProvider),
    );
  }

  Future<void> _complete({String? then}) async {
    await ref.read(localProfileRepositoryProvider).save(_draftProfile());
    if (!mounted) return;
    context.go(AppRoutes.app);
    if (then != null) context.push(then);
  }

  /// Re-expresses typed measurements in the other system so flipping the
  /// toggle does not leave "70" meaning pounds.
  Future<void> _setImperial(bool imperial) async {
    final units = ref.read(unitsProvider.notifier);
    final from = ref.read(unitsProvider);
    final to = imperial ? MeasurementUnit.imperial : MeasurementUnit.metric;
    if (from == to) return;

    String convert(String raw, double Function(double) f) {
      final v = double.tryParse(raw.trim().replaceAll(',', '.'));
      if (v == null) return raw;
      final out = f(v);
      return out == out.roundToDouble()
          ? out.round().toString()
          : out.toStringAsFixed(1);
    }

    final toImperial = imperial;
    _weightCtrl.text = convert(
      _weightCtrl.text,
      toImperial ? Units.kgToLb : Units.lbToKg,
    );
    _targetCtrl.text = convert(
      _targetCtrl.text,
      toImperial ? Units.kgToLb : Units.lbToKg,
    );
    _heightCtrl.text = convert(
      _heightCtrl.text,
      toImperial ? Units.cmToInch : Units.inchToCm,
    );
    await units.set(to);
  }

  // ── Messages ────────────────────────────────────────────────────────────

  void _showError(String message) {
    AppNotice.showWith(
      ref,
      message.trim().isEmpty ? 'Check your connection and retry' : message,
      title: "Couldn't sign in",
      kind: AppNoticeKind.error,
    );
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(authSessionProvider).asData?.value != null;
    _resolveInitialStage(signedIn);

    return OnboardingSlideSwitcher(
      direction: _direction,
      child: KeyedSubtree(
        key: ValueKey(_stage.name),
        child: _buildStage(signedIn),
      ),
    );
  }

  Widget _buildStage(bool signedIn) {
    return switch (_stage) {
      _Stage.auth => OnboardingAuthFlow(
        onSignedIn: _enterIntro,
        onContinueWithoutAccount:
            ref.read(platformCapabilitiesProvider).isWeb ||
                ref.read(signInRequiredProvider)
            ? null
            : _enterIntro,
      ),
      _Stage.intro => OnboardingIntroPage(
        index: _introIndex,
        onNext: _introNext,
        onSkipIntro: _enterSteps,
        onBack: _introIndex == 0 && signedIn ? null : _introBack,
        onUseOtherAccount: _introIndex == 0 && signedIn
            ? _useOtherAccount
            : null,
      ),
      _Stage.steps => _buildStep(),
    };
  }

  Widget _buildStep() {
    // Rebuild when the unit system flips so labels and hints follow.
    final imperial = ref.watch(unitsProvider) == MeasurementUnit.imperial;
    final isSummary = _step == _Step.summary;
    final permission = _step == _Step.permissions
        ? _permissions[_permissionIndex]
        : null;
    final alreadyGranted = _granted[permission] ?? false;
    final asking = permission != null && !alreadyGranted;
    final oneWayOn = permission != null && _oneWayOn;

    final body = switch (_step) {
      _Step.goal => OnboardingGoalStep(
        goal: _goal,
        onChanged: (g) => setState(() => _goal = g),
      ),
      _Step.details => OnboardingDetailsStep(
        nameCtrl: _nameCtrl,
        ageCtrl: _ageCtrl,
        weightCtrl: _weightCtrl,
        heightCtrl: _heightCtrl,
        targetCtrl: _targetCtrl,
        sex: _sex,
        onSexChanged: (s) => setState(() => _sex = s),
        imperial: imperial,
        onImperialChanged: _setImperial,
      ),
      _Step.activity => OnboardingActivityStep(
        activity: _activity,
        onChanged: (a) => setState(() => _activity = a),
      ),
      _Step.permissions => OnboardingPermissionStep(
        copy: _copyFor(permission!),
        alreadyGranted: alreadyGranted,
      ),
      _Step.summary => OnboardingSummaryStep(
        profile: _draftProfile(),
        onPickProgram: _complete,
        onSetPhysique: () => _complete(then: AppRoutes.dreamPhysique),
        onImportHevy: () => _complete(then: AppRoutes.workoutImport),
      ),
    };

    return OnboardingScaffold(
      onBack: oneWayOn ? null : _stepBack,
      onSkip: isSummary || permission != null ? null : _stepNext,
      progressStep: _position,
      progressTotal: _positions,
      topPadding: 28,
      ctaLabel: switch (_step) {
        _Step.summary => 'Start training',
        _Step.permissions => 'Continue',
        _ => 'Next',
      },
      onCta: asking
          ? (_requesting ? null : _askPermission)
          : (_canAdvance ? _stepNext : null),
      footer: asking && !oneWayOn
          ? TextButton(
              onPressed: _requesting ? null : _stepNext,
              child: Text(
                'Not now',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: context.hx.onSurfaceVariant,
                ),
              ),
            )
          : null,
      child: body,
    );
  }
}
