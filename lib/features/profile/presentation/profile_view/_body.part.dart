part of '../profile_view.dart';

class ProfileView extends ConsumerWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final theme = Theme.of(context);

    return HxRailFrame(
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        // Edge to edge at the bottom: the list scrolls on under the home
        // indicator. A bottom SafeArea left a strip there that cut every
        // card off in a hard line; the list pads for the inset instead.
        body: SafeArea(
          bottom: false,
          // Ghost mode: no form. Saving one would overwrite the profile the
          // account already has in the cloud.
          child: GhostModeGuard(
            child: profileAsync.when(
              data: (profile) => _ProfileBody(profile: profile),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: HxLoadError(e)),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileBody extends ConsumerStatefulWidget {
  final Profile? profile;
  const _ProfileBody({required this.profile});

  @override
  ConsumerState<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends ConsumerState<_ProfileBody> {
  late FitnessGoal _goal;
  late ActivityLevel _activityLevel;
  late BiologicalSex? _sex;
  String? _avatarId;

  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _targetWeightCtrl = TextEditingController();
  final _targetFocus = FocusNode();

  /// The target field was edited and not yet handed to the roadmap. With a
  /// roadmap running that happens when the field loses focus (or on save),
  /// not on every pause in typing: each commit re-plans the running phase.
  bool _targetDirty = false;
  final _heightCtrl = TextEditingController();
  final _inseamCtrl = TextEditingController();
  final _armSpanCtrl = TextEditingController();
  final _torsoCtrl = TextEditingController();
  final _waistCtrl = TextEditingController();

  bool _bodyStatsOpen = true;
  bool _showMore = false;

  Timer? _autoSaveTimer;
  bool _saving = false;

  /// Snapshotted here rather than read in [dispose].
  ///
  /// `ref.read` from `State.dispose` throws once the element is unmounted
  /// (`riverpod_lint`'s `avoid_ref_inside_state_dispose`), and this screen's
  /// dispose runs on a normal back-navigation pop — so the final draft flush
  /// could take the teardown down with it.
  late final LocalProfileRepository _profileRepository;
  late final MeasurementsRepository _measurementsRepository;
  late final GoalTargetController _targetController;

  /// Kept current by [build]; [dispose] cannot read providers.
  late WeightFormat _weightFormat;
  late HeightFormat _heightFormat;
  late MeasurementUnit _preferredUnit;
  late bool _targetFromRoadmap;

  @override
  void initState() {
    super.initState();
    _profileRepository = ref.read(localProfileRepositoryProvider);
    final layout = ref.read(profileLayoutPrefsProvider);
    _bodyStatsOpen = layout.bodyStatsOpen;
    _showMore = layout.bodyStatsShowMore;
    _measurementsRepository = ref.read(measurementsRepositoryProvider);
    _targetController = ref.read(goalTargetControllerProvider);
    _weightFormat = ref.read(weightFormatProvider);
    _heightFormat = ref.read(heightFormatProvider);
    _preferredUnit = ref.read(unitsProvider);
    final goalTarget = ref.read(goalTargetProvider);
    _targetFromRoadmap = goalTarget.fromRoadmap;
    final p = widget.profile;
    _goal = p?.goal ?? FitnessGoal.maintenance;
    _activityLevel = p?.activityLevel ?? ActivityLevel.lightlyActive;
    _sex = p?.sex;
    _avatarId = p?.avatarId;
    _nameCtrl.text = p?.name ?? '';
    _ageCtrl.text = p?.ageYears?.toString() ?? '';
    // Body stats are stored in metric; the fields show the user's own system.
    final weightFmt = _weightFormat;
    final heightFmt = _heightFormat;
    _weightCtrl.text = p?.weightKg == null
        ? ''
        : weightFmt.formatValue(p!.weightKg!);
    final targetKg = goalTarget.targetKg;
    _targetWeightCtrl.text = targetKg == null
        ? ''
        : weightFmt.formatValue(targetKg);
    _targetFocus.addListener(() {
      if (!_targetFocus.hasFocus) _commitTarget();
    });
    _heightCtrl.text = p?.heightCm == null
        ? ''
        : heightFmt.formatValue(p!.heightCm!);
    _inseamCtrl.text = p?.inseamCm == null
        ? ''
        : heightFmt.formatValue(p!.inseamCm!);
    _armSpanCtrl.text = p?.armSpanCm == null
        ? ''
        : heightFmt.formatValue(p!.armSpanCm!);
    _torsoCtrl.text = p?.torsoCm == null
        ? ''
        : heightFmt.formatValue(p!.torsoCm!);
  }

  @override
  void didUpdateWidget(_ProfileBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    _followWeight(oldWidget.profile?.weightKg);
    if (oldWidget.profile != widget.profile && _autoSaveTimer == null) {
      final p = widget.profile;
      _goal = p?.goal ?? FitnessGoal.maintenance;
      _activityLevel = p?.activityLevel ?? ActivityLevel.lightlyActive;
      _sex = p?.sex;
      _avatarId = p?.avatarId;
      if (_nameCtrl.text != (p?.name ?? '')) {
        _nameCtrl.text = p?.name ?? '';
      }
      if (_ageCtrl.text != (p?.ageYears?.toString() ?? '')) {
        _ageCtrl.text = p?.ageYears?.toString() ?? '';
      }
      final weightFmt = ref.read(weightFormatProvider);
      final heightFmt = ref.read(heightFormatProvider);
      final targetKg = ref.read(goalTargetProvider).targetKg;
      final targetStr = targetKg == null ? '' : weightFmt.formatValue(targetKg);
      final heightStr = p?.heightCm == null
          ? ''
          : heightFmt.formatValue(p!.heightCm!);
      final inseamStr = p?.inseamCm == null
          ? ''
          : heightFmt.formatValue(p!.inseamCm!);
      final armSpanStr = p?.armSpanCm == null
          ? ''
          : heightFmt.formatValue(p!.armSpanCm!);
      final torsoStr = p?.torsoCm == null
          ? ''
          : heightFmt.formatValue(p!.torsoCm!);
      if (_targetWeightCtrl.text != targetStr) {
        _targetWeightCtrl.text = targetStr;
      }
      if (_heightCtrl.text != heightStr) _heightCtrl.text = heightStr;
      if (_inseamCtrl.text != inseamStr) _inseamCtrl.text = inseamStr;
      if (_armSpanCtrl.text != armSpanStr) _armSpanCtrl.text = armSpanStr;
      if (_torsoCtrl.text != torsoStr) _torsoCtrl.text = torsoStr;
    }
  }

  /// Takes a weigh-in logged anywhere else into the field, or the next save
  /// would write the old weight back over it. A field holding something typed
  /// and not yet saved is left alone.
  void _followWeight(double? before) {
    final after = widget.profile?.weightKg;
    if (before == after) return;
    final format = ref.read(weightFormatProvider);
    String shown(double? kg) => kg == null ? '' : format.formatValue(kg);
    final typed = parseDecimal(_weightCtrl.text.trim());
    if (shown(typed == null ? null : format.toKg(typed)) != shown(before)) {
      return;
    }
    _weightCtrl.text = shown(after);
  }

  void _onFieldChanged([String? _]) {
    setState(() {});
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 600), () async {
      if (!mounted) return;
      final draft = _draft();
      await ref.read(localProfileRepositoryProvider).save(draft);
      // Without a roadmap the typed weight is the target, so it is stored
      // as the member types. With one, it waits for the field to lose focus.
      if (!ref.read(goalTargetProvider).fromRoadmap) await _commitTarget();
      await _saveWaist();
      if (!mounted) return;
      AppNotice.showWith(
        ref,
        'Profile saved',
        title: 'Stats and targets are up to date',
      );
    });
  }

  void _onTargetChanged([String? _]) {
    _targetDirty = true;
    _onFieldChanged();
  }

  /// The typed target in kilograms; null when the field is empty or unusable.
  double? _typedTargetKg() {
    final typed = parseDecimal(_targetWeightCtrl.text.trim());
    if (typed == null || typed <= 0) return null;
    return _weightFormat.toKg(typed);
  }

  /// Hands the typed target to the roadmap (or stores it, without one), then
  /// shows whatever the app now uses as the target.
  Future<void> _commitTarget() async {
    if (!_targetDirty || !mounted) return;
    _targetDirty = false;
    if (_targetWeightCtrl.text.trim().isEmpty) {
      await _targetController.clearManual();
    } else {
      final kg = _typedTargetKg();
      if (kg == null) return;
      await saveGoalTarget(context, ref, kg);
    }
    _showAppTarget();
  }

  /// Puts the number the app actually uses back into the target field, unless
  /// the member is in the middle of editing it.
  void _showAppTarget() {
    if (!mounted || _targetDirty || _targetFocus.hasFocus) return;
    final kg = ref.read(goalTargetProvider).targetKg;
    final text = kg == null
        ? ''
        : ref.read(weightFormatProvider).formatValue(kg);
    if (_targetWeightCtrl.text != text) _targetWeightCtrl.text = text;
  }

  /// Waist lives in the measurement log (shared with the Measurements screen
  /// and the body-fat formula), not on the profile, so it is written there.
  Future<void> _saveWaist() async {
    final display = parseDecimal(_waistCtrl.text.trim());
    if (display == null || display <= 0) return;
    final cm = ref.read(heightFormatProvider).toCm(display);
    final latest = ref.read(_latestMeasurementsProvider).valueOrNull?['waist'];
    if (latest != null && (latest - cm).abs() < 0.05) return;
    await _measurementsRepository.logMeasurement(
      dateIso: DateFormat('yyyy-MM-dd').format(DateTime.now()),
      metric: 'waist',
      value: cm,
    );
  }

  /// Re-renders the body-stat fields when the measurement system flips, so a
  /// stored 82.5 kg becomes 182 lb in place rather than being reinterpreted.
  void _rewriteBodyStatFields() {
    final weightFmt = ref.read(weightFormatProvider);
    final heightFmt = ref.read(heightFormatProvider);
    final kg = widget.profile?.weightKg;
    final targetKg = ref.read(goalTargetProvider).targetKg;
    final cm = widget.profile?.heightCm;
    final inseam = widget.profile?.inseamCm;
    final armSpan = widget.profile?.armSpanCm;
    final torso = widget.profile?.torsoCm;
    _weightCtrl.text = kg == null ? '' : weightFmt.formatValue(kg);
    _targetWeightCtrl.text = targetKg == null
        ? ''
        : weightFmt.formatValue(targetKg);
    _heightCtrl.text = cm == null ? '' : heightFmt.formatValue(cm);
    _inseamCtrl.text = inseam == null ? '' : heightFmt.formatValue(inseam);
    _armSpanCtrl.text = armSpan == null ? '' : heightFmt.formatValue(armSpan);
    _torsoCtrl.text = torso == null ? '' : heightFmt.formatValue(torso);
    final waist = ref.read(_latestMeasurementsProvider).valueOrNull?['waist'];
    _waistCtrl.text = waist == null ? '' : heightFmt.formatValue(waist);
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    // Flush draft to local profile storage before tearing down
    _profileRepository.save(_draft());
    if (_targetDirty) {
      // Leaving the screen with the keyboard up: nothing will blur the field.
      final kg = _typedTargetKg();
      if (kg != null) {
        unawaited(_targetController.setTarget(kg));
      } else if (_targetWeightCtrl.text.trim().isEmpty) {
        unawaited(_targetController.clearManual());
      }
    }
    _targetFocus.dispose();
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _weightCtrl.dispose();
    _targetWeightCtrl.dispose();
    _heightCtrl.dispose();
    _inseamCtrl.dispose();
    _armSpanCtrl.dispose();
    _torsoCtrl.dispose();
    _waistCtrl.dispose();
    super.dispose();
  }

  /// The profile as it would be saved right now, used both by [_save] and by
  /// the live calorie estimate so the two never disagree.
  Profile _draft() {
    final name = _nameCtrl.text.trim();
    final weight = parseDecimal(_weightCtrl.text.trim());
    final targetWeight = parseDecimal(_targetWeightCtrl.text.trim());
    final height = parseDecimal(_heightCtrl.text.trim());
    final inseam = parseDecimal(_inseamCtrl.text.trim());
    final armSpan = parseDecimal(_armSpanCtrl.text.trim());
    final torso = parseDecimal(_torsoCtrl.text.trim());
    return Profile(
      name: name.isEmpty ? null : name,
      avatarId: _avatarId,
      goal: _goal,
      activityLevel: _activityLevel,
      sex: _sex,
      // Owned by the Preferences screen; carried over so a draft save never
      // overwrites what was changed there.
      countBurnedCalories: widget.profile?.countBurnedCalories ?? false,
      herculTone: widget.profile?.herculTone ?? 'normal',
      ageYears: int.tryParse(_ageCtrl.text.trim()),
      // Fields hold display units; storage is always metric.
      weightKg: weight == null ? null : _weightFormat.toKg(weight),
      // With a roadmap running the target belongs to it; the profile keeps the
      // weight the member last typed so it is still there if the goal ends.
      targetWeightKg: _targetFromRoadmap
          ? widget.profile?.targetWeightKg
          : targetWeight == null
          ? null
          : _weightFormat.toKg(targetWeight),
      heightCm: height == null ? null : _heightFormat.toCm(height),
      inseamCm: inseam == null ? null : _heightFormat.toCm(inseam),
      armSpanCm: armSpan == null ? null : _heightFormat.toCm(armSpan),
      torsoCm: torso == null ? null : _heightFormat.toCm(torso),
      preferredUnit: _preferredUnit,
      strengthSurvey: widget.profile?.strengthSurvey,
    );
  }

  Future<void> _save() async {
    _autoSaveTimer?.cancel();
    setState(() => _saving = true);
    final draft = _draft();
    await ref.read(localProfileRepositoryProvider).save(draft);
    await _commitTarget();
    await _saveWaist();
    if (!mounted) return;
    setState(() => _saving = false);
    AppNotice.showWith(
      ref,
      'Profile saved',
      title: 'Stats and targets are up to date',
    );
  }

  /// Opens the Greek mythology avatar picker bottom sheet.
  Future<void> _pickAvatar() async {
    final result = await GreekAvatarPickerSheet.show(
      context,
      currentAvatarId: _avatarId,
      userName: _nameCtrl.text,
    );
    if (result == null || !mounted) return;
    setState(() => _avatarId = result.avatarId);
    final draft = _draft();
    await ref.read(localProfileRepositoryProvider).save(draft);
    if (!mounted) return;
    final avatar = GreekAvatars.findById(result.avatarId);
    AppNotice.showWith(
      ref,
      avatar != null
          ? 'Profile picture: ${avatar.name}'
          : 'Profile picture removed',
      title: avatar != null ? avatar.title : 'Showing initials',
    );
  }

  /// Opens the identity editor — tapping the name or edit button allows
  /// changing both the name and the Greek avatar portrait.
  Future<void> _editIdentity() async {
    final result = await showModalBottomSheet<_IdentityResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _IdentitySheet(
        initialName: _nameCtrl.text,
        initialAvatarId: _avatarId,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _nameCtrl.text = result.name;
      _avatarId = result.avatarId;
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final unit = _preferredUnit = ref.watch(unitsProvider);
    final isMetric = unit == MeasurementUnit.metric;
    // Units are switched on the Appearance screen; re-render the fields here
    // so the stored value is preserved, not reinterpreted.
    ref.listen(unitsProvider, (_, _) => setState(_rewriteBodyStatFields));
    final latest =
        ref.watch(_latestMeasurementsProvider).valueOrNull ?? const {};
    // Fill the waist field once the measurement log has loaded, but never
    // while the user is typing.
    ref.listen(_latestMeasurementsProvider, (_, next) {
      final waist = next.valueOrNull?['waist'];
      if (waist == null || _autoSaveTimer?.isActive == true) return;
      final text = ref.read(heightFormatProvider).formatValue(waist);
      if (_waistCtrl.text != text) _waistCtrl.text = text;
    });

    // The roadmap can move the target while this screen is open (a re-plan, a
    // phase change): follow it, unless the member is editing the field.
    final target = ref.watch(goalTargetProvider);
    _targetFromRoadmap = target.fromRoadmap;
    ref.listen(goalTargetProvider, (prev, next) {
      if (prev?.targetKg != next.targetKg) _showAppTarget();
    });
    _weightFormat = ref.watch(weightFormatProvider);
    _heightFormat = ref.watch(heightFormatProvider);

    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = kIsWeb && screenWidth >= 840;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    if (isDesktop) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: ListView(
            padding: EdgeInsets.fromLTRB(28, 20, 28, 120 + bottomInset),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Left Column (~340px) ──────────────────────────────
                  SizedBox(
                    width: 340,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _DesktopIdentityCard(
                          profile: widget.profile,
                          avatarId: _avatarId,
                          onEdit: _editIdentity,
                          onPickAvatar: _pickAvatar,
                        ),
                        const SizedBox(height: 16),
                        const _ProfileLevelCard(),
                        const SizedBox(height: 12),
                        const _ProfileFunFactCard(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 32),
                  // ── Right Column (flexible, up to 860px) ───────────────
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Body stats
                        _bodyStatsSection(
                          context.hxLook.foldsProfile
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildDesktopBodyStats(isMetric, latest),
                                    const SizedBox(height: 20),
                                    _sexPills(),
                                    const SizedBox(height: 14),
                                    _activitySection(),
                                  ],
                                )
                              : _buildDesktopBodyStats(isMetric, latest),
                        ),
                        const SizedBox(height: 28),

                        if (!context.hxLook.foldsProfile) ...[
                          // Biological Sex
                          _SectionHeader('Biological Sex'),
                          const SizedBox(height: 14),
                          _sexPills(),
                          const SizedBox(height: 28),

                          // Activity Level
                          _SectionHeader('Activity Level'),
                          const SizedBox(height: 14),
                          _activitySection(),
                          const SizedBox(height: 28),
                        ],

                        // Active Target & Goals
                        _SectionHeader('Active Goal & Targets'),
                        const SizedBox(height: 14),
                        const _ProfileActiveTargetSquircleCard(),
                        const SizedBox(height: 14),
                        const DreamPhysiqueSummaryCard(),
                        const _BlockAdjustmentSlot(),
                        const SizedBox(height: 14),
                        const DreamPhysiqueNutritionDirectionCard(),

                        const SizedBox(height: 32),
                        // Save Button
                        _SaveButton(saving: _saving, onTap: _save),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(24, 12, 24, 120 + bottomInset),
      children: [
        // ── Avatar / header ───────────────────────────────────────────────
        _AvatarHeader(
          profile: widget.profile,
          avatarId: _avatarId,
          onEdit: _editIdentity,
          onPickAvatar: _pickAvatar,
        ),
        const SizedBox(height: 32),

        // ── Body stats ────────────────────────────────────────────────────
        _bodyStatsSection(
          context.hxLook.foldsProfile
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildMobileBodyStats(isMetric, latest),
                    const SizedBox(height: 20),
                    _sexDropdown(),
                    const SizedBox(height: 12),
                    _activitySection(),
                  ],
                )
              : _buildMobileBodyStats(isMetric, latest),
        ),
        const SizedBox(height: 28),

        if (!context.hxLook.foldsProfile) ...[
          // ── Biological sex ──────────────────────────────────────────────
          _SectionHeader('Biological Sex'),
          const SizedBox(height: 12),
          _sexDropdown(),
          const SizedBox(height: 28),

          // ── Activity level ──────────────────────────────────────────────
          _SectionHeader('Activity Level'),
          const SizedBox(height: 12),
          _activitySection(),
          const SizedBox(height: 20),
        ],

        // ── Active Target & Dieting Phase (Gradient Squircle) ──
        const _ProfileLevelCard(),
        const SizedBox(height: 12),
        const _ProfileFunFactCard(),
        const _ProfileActiveTargetSquircleCard(),
        const SizedBox(height: 12),
        const DreamPhysiqueSummaryCard(),
        const _BlockAdjustmentSlot(),
        const SizedBox(height: 12),
        const DreamPhysiqueNutritionDirectionCard(),

        const SizedBox(height: 28),

        // ── Save stats button ─────────────────────────────────────────────
        _SaveButton(saving: _saving, onTap: _save),
      ],
    );
  }

  Widget _sexDropdown() => _SexDropdown(
    selected: _sex,
    onChanged: (s) {
      setState(() => _sex = s);
      _onFieldChanged();
    },
  );

  Widget _sexPills() => _SexSelectorPills(
    selected: _sex,
    onChanged: (s) {
      setState(() => _sex = s);
      _onFieldChanged();
    },
  );

  Widget _activitySection() => ActivityLevelSection(
    selected: _activityLevel,
    onChanged: (a) {
      setState(() => _activityLevel = a);
      _onFieldChanged();
    },
  );

  /// Body Stats under a heading that opens and closes it. Both the section
  /// and its "Show more" are remembered across visits.
  Widget _bodyStatsSection(Widget content) {
    return CollapsibleSection(
      title: 'Body Stats',
      open: _bodyStatsOpen,
      onChanged: (open) {
        setState(() => _bodyStatsOpen = open);
        unawaited(ref.read(profileLayoutPrefsProvider).setBodyStatsOpen(open));
      },
      child: content,
    );
  }

  void _toggleShowMore() {
    final next = !_showMore;
    setState(() => _showMore = next);
    unawaited(ref.read(profileLayoutPrefsProvider).setBodyStatsShowMore(next));
  }

  Widget _buildDesktopBodyStats(bool isMetric, Map<String, double> latest) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _BodyStatCard(
                label: 'Age',
                unit: 'yrs',
                icon: Icons.cake_outlined,
                accentColor: context.hx.domainRecovery,
                controller: _ageCtrl,
                onChanged: _onFieldChanged,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _BodyStatCard(
                label: 'Height',
                unit: isMetric ? 'cm' : 'in',
                icon: Icons.straighten_rounded,
                accentColor: context.hx.domainTraining,
                controller: _heightCtrl,
                onChanged: _onFieldChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _BodyStatCard(
                label: 'Current Weight',
                unit: isMetric ? 'kg' : 'lb',
                icon: Icons.scale_rounded,
                accentColor: AppColors.macroKcal,
                controller: _weightCtrl,
                onChanged: _onFieldChanged,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _BodyStatCard(
                label: 'Target Weight',
                unit: isMetric ? 'kg' : 'lb',
                icon: Icons.flag_rounded,
                accentColor: context.hxSwap(
                  const Color(0xFF30D158),
                  (hx) => hx.success,
                ),
                controller: _targetWeightCtrl,
                focusNode: _targetFocus,
                onChanged: _onTargetChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _bodyIndexChips(latest),
        const SizedBox(height: 8),
        Center(
          child: TextButton.icon(
            onPressed: _toggleShowMore,
            icon: Icon(
              _showMore
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
            ),
            label: Text(_showMore ? 'Show less' : 'Show more'),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: _showMore ? 1 : 0,
            child: !_showMore
                ? const SizedBox(width: double.infinity)
                : Column(
                    children: [
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _BodyStatCard(
                              label: 'Inseam',
                              unit: isMetric ? 'cm' : 'in',
                              icon: Icons.accessibility_new_rounded,
                              accentColor: context.hx.primary,
                              controller: _inseamCtrl,
                              onChanged: _onFieldChanged,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _BodyStatCard(
                              label: 'Arm Span',
                              unit: isMetric ? 'cm' : 'in',
                              icon: Icons.swap_horiz_rounded,
                              accentColor: context.hx.primary,
                              controller: _armSpanCtrl,
                              onChanged: _onFieldChanged,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _BodyStatCard(
                              label: 'Torso',
                              unit: isMetric ? 'cm' : 'in',
                              icon: Icons.boy_rounded,
                              accentColor: context.hx.primary,
                              controller: _torsoCtrl,
                              onChanged: _onFieldChanged,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _BodyStatCard(
                              label: 'Waist',
                              unit: isMetric ? 'cm' : 'in',
                              icon: Icons.all_inclusive_rounded,
                              accentColor: context.hx.primary,
                              controller: _waistCtrl,
                              onChanged: _onFieldChanged,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileBodyStats(bool isMetric, Map<String, double> latest) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _StatField(
                label: 'Age',
                hint: 'yrs',
                controller: _ageCtrl,
                onChanged: _onFieldChanged,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatField(
                label: isMetric ? 'Height (cm)' : 'Height (in)',
                hint: isMetric ? 'cm' : 'in',
                controller: _heightCtrl,
                onChanged: _onFieldChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatField(
                label: isMetric ? 'Current Weight (kg)' : 'Current Weight (lb)',
                hint: isMetric ? 'kg' : 'lb',
                controller: _weightCtrl,
                onChanged: _onFieldChanged,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatField(
                label: isMetric ? 'Target Weight (kg)' : 'Target Weight (lb)',
                hint: isMetric ? 'kg' : 'lb',
                controller: _targetWeightCtrl,
                focusNode: _targetFocus,
                onChanged: _onTargetChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _bodyIndexChips(latest),
        const SizedBox(height: 8),
        Center(
          child: TextButton.icon(
            onPressed: _toggleShowMore,
            icon: Icon(
              _showMore
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
            ),
            label: Text(_showMore ? 'Show less' : 'Show more'),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: _showMore ? 1 : 0,
            child: !_showMore
                ? const SizedBox(width: double.infinity)
                : Column(
                    children: [
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: _StatField(
                              label: isMetric ? 'Inseam (cm)' : 'Inseam (in)',
                              hint: isMetric ? 'cm' : 'in',
                              controller: _inseamCtrl,
                              onChanged: _onFieldChanged,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatField(
                              label: isMetric
                                  ? 'Arm Span (cm)'
                                  : 'Arm Span (in)',
                              hint: isMetric ? 'cm' : 'in',
                              controller: _armSpanCtrl,
                              onChanged: _onFieldChanged,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _StatField(
                              label: isMetric ? 'Torso (cm)' : 'Torso (in)',
                              hint: isMetric ? 'cm' : 'in',
                              controller: _torsoCtrl,
                              onChanged: _onFieldChanged,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatField(
                              label: isMetric ? 'Waist (cm)' : 'Waist (in)',
                              hint: isMetric ? 'cm' : 'in',
                              controller: _waistCtrl,
                              onChanged: _onFieldChanged,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  /// Body-fat chip: uses the latest logged measurement (e.g. from AI scan or
  /// manual log) as highest priority. If no log exists, falls back to US Navy
  /// or BMI-based Deurenberg formula.
  Widget _bodyIndexChips(Map<String, double> latest) {
    final draft = _draft();
    final weight = draft.weightKg;
    final height = draft.heightCm;
    final bodyFat = _bodyFatChip(latest);
    // A height under 100 cm is a typo, not a BMI; the chip says so instead of
    // quietly disappearing.
    final hasBmi = weight != null && height != null && height > 0;
    if (bodyFat == null && !hasBmi) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?bodyFat,
        if (bodyFat != null && hasBmi) const SizedBox(height: 8),
        if (hasBmi) _BmiChip(weightKg: weight, heightCm: height),
      ],
    );
  }

  Widget? _bodyFatChip(Map<String, double> latest) {
    final measuredBf = latest['body_fat'];
    final draft = _draft();
    final height = draft.heightCm;
    final weight = draft.weightKg;
    final age = draft.ageYears;
    final isMale = draft.sex != BiologicalSex.female;
    final waistDisplay = parseDecimal(_waistCtrl.text.trim());
    final waistCm = waistDisplay == null
        ? latest['waist']
        : ref.read(heightFormatProvider).toCm(waistDisplay);
    final neckCm = latest['neck'];

    double? bf = (measuredBf != null && measuredBf > 0) ? measuredBf : null;
    bool isEstimate = false;

    if (bf == null && height != null && waistCm != null && neckCm != null) {
      bf = BodyFatAiService.calculateNavyBodyFat(
        heightCm: height,
        waistCm: waistCm,
        neckCm: neckCm,
        hipsCm: latest['hips'],
        isMale: isMale,
      );
      isEstimate = true;
    }
    if (bf == null &&
        height != null &&
        weight != null &&
        age != null &&
        height >= 100) {
      bf = BodyFatAiService.calculateBmiBodyFat(
        weightKg: weight,
        heightCm: height,
        ageYears: age,
        isMale: isMale,
      );
      isEstimate = true;
    }
    if (bf == null) return null;

    final color = context.hx.primary;
    return GestureDetector(
      onTap: () {
        Haptics.selection();
        context.push(AppPaths.measurementDetail('body_fat'));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isEstimate
                  ? Icons.percent_rounded
                  : Icons.pie_chart_outline_rounded,
              size: 16,
              color: color,
            ),
            const SizedBox(width: 8),
            Text(
              isEstimate
                  ? 'Body fat ~${bf.toStringAsFixed(1)}%'
                  : 'Body fat ${bf.toStringAsFixed(1)}%',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Surfaces a block-update suggestion under the Dream Physique card, and
/// takes no space when there is none.
class _BlockAdjustmentSlot extends ConsumerWidget {
  const _BlockAdjustmentSlot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(visibleBlockAdjustmentProvider) == null) {
      return const SizedBox.shrink();
    }
    return const Padding(
      padding: EdgeInsets.only(top: 12),
      child: BlockAdjustmentCard(onlyWhenRecommended: true),
    );
  }
}
