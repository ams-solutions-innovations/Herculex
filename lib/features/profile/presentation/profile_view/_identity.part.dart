part of '../profile_view.dart';

class _AvatarHeader extends StatelessWidget {
  final Profile? profile;
  final String? avatarId;
  final VoidCallback onEdit;
  final VoidCallback onPickAvatar;

  const _AvatarHeader({
    required this.profile,
    required this.avatarId,
    required this.onEdit,
    required this.onPickAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = profile?.name?.trim() ?? '';
    final avatar = GreekAvatars.findById(avatarId ?? profile?.avatarId);
    final accent = avatar?.accentColor ?? context.hx.primary;

    return Stack(
      children: [
        SizedBox(
          width: double.infinity,
          child: _header(context, theme, name, avatar, accent),
        ),
        const Positioned(top: 0, right: 0, child: _SettingsGear()),
      ],
    );
  }

  Widget _header(
    BuildContext context,
    ThemeData theme,
    String name,
    GreekAvatar? avatar,
    Color accent,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        GestureDetector(
          onTap: onPickAvatar,
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              GreekAvatarBadge(
                avatarId: avatar?.id,
                name: name,
                size: 108,
                showGlow: true,
                borderWidth: 2.5,
              ),
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 2.2,
                  ),
                ),
                child: Icon(
                  avatar != null ? Icons.auto_awesome_rounded : Icons.edit,
                  size: 15,
                  color: avatar != null
                      // fixed-colour: glyph on the avatar colour
                      ? Colors.black
                      : context.hxSwap(Colors.black, (hx) => hx.onPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: onEdit,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  name.isEmpty ? 'My Profile' : name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displayMedium,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.edit_outlined,
                size: 18,
                color: context.hx.onSurfaceVariant,
              ),
            ],
          ),
        ),
        if (avatar != null) ...[
          const SizedBox(height: 6),
          GestureDetector(
            onTap: onPickAvatar,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: accent.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    size: 14,
                    color: context.hxInk(accent),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${avatar.name} · ${avatar.title}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.hxInk(accent),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 6),
          GestureDetector(
            onTap: onPickAvatar,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: context.hx.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: context.hx.primary.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 14,
                    color: context.hx.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Choose Greek god / titan',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.hx.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          profile != null ? profile!.activityLevel.label : 'Set your stats',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: context.hx.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _IdentityResult {
  final String name;
  final String? avatarId;
  const _IdentityResult({required this.name, required this.avatarId});
}

/// Name & Greek avatar editor reached by tapping the name or edit button.
class _IdentitySheet extends StatefulWidget {
  final String initialName;
  final String? initialAvatarId;
  const _IdentitySheet({required this.initialName, this.initialAvatarId});

  @override
  State<_IdentitySheet> createState() => _IdentitySheetState();
}

class _IdentitySheetState extends State<_IdentitySheet> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialName,
  );
  late String? _avatarId = widget.initialAvatarId;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _openAvatarPicker() async {
    final res = await GreekAvatarPickerSheet.show(
      context,
      currentAvatarId: _avatarId,
      userName: _ctrl.text,
    );
    if (res == null || !mounted) return;
    setState(() => _avatarId = res.avatarId);
  }

  void _submit() {
    Navigator.of(
      context,
    ).pop(_IdentityResult(name: _ctrl.text.trim(), avatarId: _avatarId));
  }

  @override
  Widget build(BuildContext context) {
    final avatar = GreekAvatars.findById(_avatarId);
    final theme = Theme.of(context);

    return HxSheet(
      scrollable: false,
      title: 'Edit profile',
      padding: EdgeInsets.fromLTRB(
        HxSpace.x5,
        0,
        HxSpace.x5,
        HxSpace.x5 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: GestureDetector(
              onTap: _openAvatarPicker,
              child: Column(
                children: [
                  GreekAvatarBadge(
                    avatarId: _avatarId,
                    name: _ctrl.text,
                    size: 76,
                    showGlow: true,
                    borderWidth: 2,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    avatar != null
                        ? '${avatar.name} · Change avatar'
                        : 'Choose profile picture (Greek gods & titans)',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.hxInk(
                        avatar?.accentColor ?? context.hx.primary,
                      ),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Name',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              filled: true,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submit,
            style: FilledButton.styleFrom(
              backgroundColor: context.hx.primary,
              foregroundColor: context.hxSwap(
                Colors.white,
                (hx) => hx.onPrimary,
              ),
              minimumSize: const Size.fromHeight(50),
              shape: const StadiumBorder(),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ── BMI chip ──────────────────────────────────────────────────────────────────

class _BmiChip extends StatelessWidget {
  final double weightKg;
  final double heightCm;
  const _BmiChip({required this.weightKg, required this.heightCm});

  @override
  Widget build(BuildContext context) {
    final h = heightCm / 100;
    final bmi = weightKg / (h * h);
    if (heightCm < 100) {
      final warn = context.hxSwap(Colors.orange.shade600, (hx) => hx.warning);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: warn.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: warn.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.monitor_heart_rounded, size: 16, color: warn),
            const SizedBox(width: 8),
            Text(
              'BMI · check your height',
              style: TextStyle(
                color: warn,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }
    final (label, color) = switch (bmi) {
      < 18.5 => (
        'Underweight',
        context.hxSwap(Colors.blue.shade400, (hx) => hx.domainRecovery),
      ),
      < 25.0 => (
        'Healthy weight',
        context.hxSwap(Colors.green.shade600, (hx) => hx.success),
      ),
      < 30.0 => (
        'Overweight',
        context.hxSwap(Colors.orange.shade600, (hx) => hx.warning),
      ),
      _ => ('Obese', context.hxSwap(Colors.red.shade600, (hx) => hx.danger)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.monitor_heart_rounded, size: 16, color: color),
          const SizedBox(width: 8),
          Text(
            'BMI ${bmi.toStringAsFixed(1)} · $label',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Save button ───────────────────────────────────────────────────────────────

class _SaveButton extends StatelessWidget {
  final bool saving;
  final VoidCallback onTap;
  const _SaveButton({required this.saving, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: saving ? null : onTap,
      style: FilledButton.styleFrom(
        backgroundColor: context.hx.primary,
        foregroundColor: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
        minimumSize: const Size.fromHeight(52),
        shape: const StadiumBorder(),
      ),
      child: saving
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: context.hxSwap(Colors.white, (hx) => hx.onPrimary),
              ),
            )
          : const Text(
              'Save Profile',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
    );
  }
}

// ── Section header ────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: context.hx.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ── Dropdown button (Mobile) ──────────────────────────────────────────────────

class _SexDropdown extends StatelessWidget {
  final BiologicalSex? selected;
  final ValueChanged<BiologicalSex> onChanged;
  const _SexDropdown({required this.selected, required this.onChanged});

  static IconData _icon(BiologicalSex sex) => switch (sex) {
    BiologicalSex.male => Icons.male_rounded,
    BiologicalSex.female => Icons.female_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final current = selected;

    Future<void> pick() async {
      final picked = await showHxPicker<BiologicalSex?>(
        context,
        title: 'Biological sex',
        selected: current,
        options: [
          for (final sex in BiologicalSex.values)
            HxPickerOption<BiologicalSex?>(
              value: sex,
              label: sex.label,
              icon: _icon(sex),
            ),
        ],
      );
      if (picked != null) onChanged(picked);
    }

    return Material(
      color: hx.surfaceContainer,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: pick,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              Icon(
                current == null ? Icons.person_outline_rounded : _icon(current),
                color: hx.primary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Biological sex',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              Text(
                current?.label ?? 'Select',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: hx.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.expand_more_rounded, color: hx.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Pill toggle button ────────────────────────────────────────────────────────

/// Biological sex as a row that opens a menu, styled like the activity-level
/// row, with a male / female icon on each option.
class _SexSelectorPills extends StatelessWidget {
  final BiologicalSex? selected;
  final ValueChanged<BiologicalSex?> onChanged;
  const _SexSelectorPills({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final theme = Theme.of(context);

    final options = [
      (sex: BiologicalSex.male, label: 'Male', icon: Icons.male_rounded),
      (sex: BiologicalSex.female, label: 'Female', icon: Icons.female_rounded),
      (
        sex: null as BiologicalSex?,
        label: 'Other',
        icon: Icons.diversity_3_rounded,
      ),
    ];

    return Row(
      children: [
        for (int i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Material(
              color: options[i].sex == selected
                  ? hx.primary.withValues(alpha: 0.12)
                  : hx.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: () {
                  Haptics.selection();
                  onChanged(options[i].sex);
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: options[i].sex == selected
                          ? hx.primary
                          : hx.outlineVariant.withValues(alpha: 0.35),
                      width: options[i].sex == selected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        options[i].icon,
                        size: 18,
                        color: options[i].sex == selected
                            ? hx.primary
                            : hx.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        options[i].label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: options[i].sex == selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: options[i].sex == selected
                              ? hx.primary
                              : hx.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ── Stat text field (Mobile) ──────────────────────────────────────────────────

class _StatField extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;

  static const keyboardType = TextInputType.numberWithOptions(decimal: true);

  const _StatField({
    required this.label,
    required this.hint,
    required this.controller,
    this.onChanged,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.hx.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          keyboardType: keyboardType,
          inputFormatters: const [DecimalInputFormatter()],
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: context.hx.outline, fontSize: 13),
            filled: true,
            fillColor: context.hx.surfaceContainer,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: context.hx.primary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

// ── 2x2 Body Stat Card (Desktop) ──────────────────────────────────────────────

class _BodyStatCard extends StatelessWidget {
  final String label;
  final String unit;
  final IconData icon;
  final Color? accentColor;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;

  static const keyboardType = TextInputType.numberWithOptions(decimal: true);

  const _BodyStatCard({
    required this.label,
    required this.unit,
    required this.icon,
    this.accentColor,
    required this.controller,
    this.onChanged,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final accent = accentColor ?? hx.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: hx.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: context.hxInk(accent)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: hx.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  unit,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: hx.outline,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            keyboardType: keyboardType,
            inputFormatters: const [DecimalInputFormatter()],
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 22,
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              hintText: '—',
              hintStyle: TextStyle(
                color: hx.outline.withValues(alpha: 0.6),
                fontSize: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Desktop Identity Card ─────────────────────────────────────────────────────

class _DesktopIdentityCard extends StatelessWidget {
  final Profile? profile;
  final String? avatarId;
  final VoidCallback onEdit;
  final VoidCallback onPickAvatar;

  const _DesktopIdentityCard({
    required this.profile,
    required this.avatarId,
    required this.onEdit,
    required this.onPickAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final name = profile?.name?.trim() ?? '';
    final avatar = GreekAvatars.findById(avatarId ?? profile?.avatarId);
    final accent = avatar?.accentColor ?? hx.primary;

    return HxCard(
      padding: const EdgeInsets.all(24),
      accent: accent,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          SizedBox(
            width: double.infinity,
            child: _content(context, theme, hx, name, avatar, accent),
          ),
          const Positioned(top: -12, right: -12, child: _SettingsGear()),
        ],
      ),
    );
  }

  Widget _content(
    BuildContext context,
    ThemeData theme,
    HxColors hx,
    String name,
    GreekAvatar? avatar,
    Color accent,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        GestureDetector(
          onTap: onPickAvatar,
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              GreekAvatarBadge(
                avatarId: avatar?.id,
                name: name,
                size: 104,
                showGlow: true,
                borderWidth: 2.5,
              ),
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 2.2,
                  ),
                ),
                child: Icon(
                  avatar != null ? Icons.auto_awesome_rounded : Icons.edit,
                  size: 15,
                  color: avatar != null
                      // fixed-colour: glyph on the avatar colour
                      ? Colors.black
                      : context.hxSwap(Colors.black, (hx) => hx.onPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                name.isEmpty ? 'My Profile' : name,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: Icon(
                Icons.edit_outlined,
                size: 18,
                color: hx.onSurfaceVariant,
              ),
              onPressed: onEdit,
              tooltip: 'Edit name & avatar',
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (avatar != null)
          GestureDetector(
            onTap: onPickAvatar,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: accent.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    size: 14,
                    color: context.hxInk(accent),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${avatar.name} · ${avatar.title}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.hxInk(accent),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          GestureDetector(
            onTap: onPickAvatar,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: hx.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: hx.primary.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 14, color: hx.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Choose Greek god / titan',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: hx.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          profile != null ? profile!.activityLevel.label : 'Set your stats',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: hx.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onEdit,
          icon: const Icon(Icons.badge_outlined, size: 16),
          label: const Text('Edit Identity'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(40),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }
}

/// The way into Settings: everything that is not the profile lives there.
class _SettingsGear extends StatelessWidget {
  const _SettingsGear();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Settings',
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: Icon(Icons.settings_rounded, color: context.hx.onSurfaceVariant),
      onPressed: () => context.push(AppRoutes.settings),
    );
  }
}
