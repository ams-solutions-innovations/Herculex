import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/health/application/health_providers.dart';
import 'package:herculex/features/health/application/health_weight_sync.dart';
import 'package:herculex/features/health/domain/health_read_state.dart';
import 'package:herculex/features/health/presentation/health_platform_detail_view.dart';
import 'package:herculex/features/health/presentation/health_reconnect_card.dart';
import 'package:herculex/features/profile/domain/profile.dart';
import 'package:herculex/features/workouts/application/calendar_providers.dart';

class HealthIntegrationsView extends ConsumerStatefulWidget {
  const HealthIntegrationsView({super.key});

  @override
  ConsumerState<HealthIntegrationsView> createState() =>
      _HealthIntegrationsViewState();
}

class _HealthIntegrationsViewState
    extends ConsumerState<HealthIntegrationsView> {
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _hydratePermissionStatus(),
    );
  }

  /// Reconciles the "connected" toggles with the real OS grant. The status
  /// map is in-memory only, so on every app start it forgets whatever was
  /// actually authorized in Health Connect / HealthKit previously.
  Future<void> _hydratePermissionStatus() async {
    final granted = await ref.read(healthServiceProvider).checkHasPermissions();
    if (!mounted) return;
    final current = ref.read(healthPermissionStatusProvider);
    final updated = {...current};
    final caps = ref.read(platformCapabilitiesProvider);
    if (caps.isAndroid) {
      updated['samsung'] = granted;
      updated['google'] = granted;
    } else if (caps.isIOS) {
      updated['apple'] = granted;
    }
    ref.read(healthPermissionStatusProvider.notifier).state = updated;
    if (granted) {
      _syncAllData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final permissions = ref.watch(healthPermissionStatusProvider);
    final autoAdjust = ref.watch(autoAdjustGymVolumeProvider);
    final samplesAsync = ref.watch(todayHealthSamplesProvider);
    final adjustmentAsync = ref.watch(activityBasedAdjustmentProvider);
    final lastSyncTime = ref.watch(lastHealthSyncTimestampProvider);
    final lastDailyRead = ref.watch(lastDailyHealthReadProvider);

    final profileAsync = ref.watch(profileProvider);
    final profile = profileAsync.valueOrNull;
    final isFemale = profile?.sex == BiologicalSex.female;

    return HxScreenShell(
      title: 'Health & Sync',
      children: [
        const HealthReconnectCard(),
        // ── Activity impact card ───────────────────────────────────────
        adjustmentAsync.when(
          data: (adj) => _buildImpactCard(
            theme,
            adj.message,
            adj.statusLabel,
            adj.volumeFactor < 1.0,
          ),
          loading: () => const Center(child: LinearProgressIndicator()),
          error: (err, stack) => const SizedBox.shrink(),
        ),
        const SizedBox(height: 32),

        // ── Biological sex ────────────────────────────────────────────
        Center(
          child: Text(
            'BIOLOGICAL SEX',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.secondary,
              letterSpacing: 1.0,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildSexSelectorCard(theme, profile),
        const SizedBox(height: 32),

        // ── Integrations header ───────────────────────────────────────
        Stack(
          alignment: Alignment.center,
          children: [
            Text(
              'INTEGRATIONS',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.secondary,
                letterSpacing: 1.0,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: _isSyncing
                  ? const SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : IconButton(
                      icon: Icon(
                        Icons.sync_rounded,
                        size: 20,
                        color: AppColors.primary,
                      ),
                      onPressed: () => _syncAllData(asked: true),
                      tooltip: 'Sync all',
                    ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // ── Platform cards ─────────────────────────────────────────────
        _buildPlatformCard(
          theme: theme,
          platform: HealthPlatform.apple,
          name: 'Apple Health',
          subtitle: 'HealthKit API · iOS / watchOS',
          icon: Icons.health_and_safety_rounded,
          accentColor: context.hxInk(const Color(0xFFFF375F)),
          isConnected: permissions['apple'] ?? false,
          permKey: 'apple',
          lastSync: lastSyncTime,
          route: AppRoutes.healthApple,
        ),
        const SizedBox(height: 12),
        _buildPlatformCard(
          theme: theme,
          platform: HealthPlatform.google,
          name: 'Google Health Connect',
          subtitle: 'Health Connect API · Android',
          icon: Icons.monitor_heart_rounded,
          accentColor: context.hxInk(const Color(0xFF4285F4)),
          isConnected: permissions['google'] ?? false,
          permKey: 'google',
          lastSync: lastSyncTime,
          route: AppRoutes.healthGoogle,
        ),
        const SizedBox(height: 12),
        if (ref.watch(platformCapabilitiesProvider).hasDeviceCalendar)
          _buildCalendarLinkCard(theme),
        const SizedBox(height: 32),

        // ── Cycle sync (females only) ──────────────────────────────────
        if (isFemale) ...[
          Center(
            child: Text(
              'CYCLE SYNC',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.secondary,
                letterSpacing: 1.0,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildCycleSyncSection(theme),
          const SizedBox(height: 32),
        ],

        // ── Auto-adjustments ──────────────────────────────────────────
        Stack(
          alignment: Alignment.center,
          children: [
            Text(
              'AUTO-ADJUSTMENTS',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.secondary,
                letterSpacing: 1.0,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Switch(
                value: autoAdjust,
                activeTrackColor: AppColors.primary,
                activeThumbColor: context.hxSwap(
                  Colors.white,
                  (hx) => hx.onPrimary,
                ),
                trackOutlineColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                onChanged: (val) {
                  ref.read(autoAdjustGymVolumeProvider.notifier).state = val;
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'When enabled, Herculex adjusts daily set recommendations based on sleep depth, resting heart rate, and cardiovascular stress.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(height: 32),

        // ── Today's biometrics ────────────────────────────────────────
        Center(
          child: Text(
            "TODAY'S BIOMETRICS",
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.secondary,
              letterSpacing: 1.0,
            ),
          ),
        ),
        const SizedBox(height: 16),
        samplesAsync.when(
          data: (samples) {
            if (samples.isEmpty && lastDailyRead == null) {
              return _buildEmptyBiometricsCard(theme);
            }
            return _buildBiometricsGrid(theme, samples, lastDailyRead);
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) => Center(child: HxLoadError(err)),
        ),
      ],
    );
  }

  // ─── Platform card ────────────────────────────────────────────────────────

  Widget _buildPlatformCard({
    required ThemeData theme,
    required HealthPlatform platform,
    required String name,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isConnected,
    required String permKey,
    required DateTime? lastSync,
    required String route,
  }) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: InkWell(
        onTap: () => context.push(route),
        borderRadius: BorderRadius.circular(16),
        child: Row(
          children: [
            // Platform icon
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: accentColor, size: 24),
            ),
            const SizedBox(width: 16),
            // Name + status
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: isConnected
                              ? context.hxSwap(Colors.green, (hx) => hx.success)
                              : AppColors.secondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isConnected
                              ? (lastSync != null
                                    ? 'Sync ${_formatTime(lastSync)}'
                                    : 'Connected')
                              : 'Not connected',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.secondary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  // Own line: sharing the status row cut it to "· Health
                  // Connect A…".
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.tertiary,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            // Toggle
            Switch(
              value: isConnected,
              activeTrackColor: accentColor,
              activeThumbColor: context.hxSwap(
                Colors.white,
                (hx) => hx.onPrimary,
              ),
              trackOutlineColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
              onChanged: (val) => _togglePermission(permKey, val),
            ),
            // Chevron
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.secondary,
            ),
          ],
        ),
      ),
    );
  }

  // ─── Calendar sync (set up in Settings → Calendar sync) ─────────────────

  Widget _buildCalendarLinkCard(ThemeData theme) {
    final connection = ref.watch(calendarConnectionProvider);
    final hx = context.hx;
    final status = switch (connection.target) {
      CalendarTarget.google => connection.googleAccount ?? 'Google Calendar',
      CalendarTarget.device => "This phone's calendar",
      CalendarTarget.none => 'Not connected',
    };
    final accent = connection.isConnected ? hx.primary : hx.secondary;

    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: InkWell(
        onTap: () => context.push(AppRoutes.settingsCalendar),
        borderRadius: BorderRadius.circular(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.event_rounded, color: accent, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    connection.target == CalendarTarget.device
                        ? 'Calendar sync'
                        : 'Google Calendar',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: connection.isConnected
                              ? hx.success
                              : hx.secondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: hx.secondary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: hx.secondary),
          ],
        ),
      ),
    );
  }

  // ─── Sex selector ─────────────────────────────────────────────────────────

  Widget _buildSexSelectorCard(ThemeData theme, Profile? profile) {
    final currentSex = profile?.sex;
    return GlassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Select Sex',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Row(
            children: [
              _buildSexPill('Male', BiologicalSex.male, currentSex, profile),
              const SizedBox(width: 8),
              _buildSexPill(
                'Female',
                BiologicalSex.female,
                currentSex,
                profile,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSexPill(
    String label,
    BiologicalSex sex,
    BiologicalSex? selectedSex,
    Profile? profile,
  ) {
    final isSelected = selectedSex == sex;
    return InkWell(
      onTap: () {
        if (profile != null) {
          final updated = profile.copyWith(sex: sex);
          ref.read(localProfileRepositoryProvider).save(updated);
        }
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
                : AppColors.onSurfaceVariant,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ─── Impact card ──────────────────────────────────────────────────────────

  Widget _buildImpactCard(
    ThemeData theme,
    String message,
    String label,
    bool isWarning,
  ) {
    return GlassContainer(
      color: isWarning
          ? theme.colorScheme.secondary.withValues(alpha: 0.1)
          : AppColors.primaryContainer.withValues(alpha: 0.2),
      border: Border.all(
        color: isWarning
            ? theme.colorScheme.secondary
            : AppColors.primaryContainer,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isWarning
                  ? theme.colorScheme.secondary.withValues(alpha: 0.2)
                  : AppColors.primary.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isWarning ? Icons.warning_amber_rounded : Icons.offline_bolt,
              color: isWarning
                  ? theme.colorScheme.secondary
                  : AppColors.primary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isWarning
                        ? theme.colorScheme.secondary
                        : AppColors.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(message, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Cycle sync ───────────────────────────────────────────────────────────

  Widget _buildCycleSyncSection(ThemeData theme) {
    final adjustmentAsync = ref.watch(cycleAdjustmentProvider);
    final syncState = ref.watch(cycleSyncNotifierProvider);

    return GlassContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Current predicted phase',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              adjustmentAsync.when(
                data: (adj) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    adj.phase.id.toUpperCase(),
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                loading: () => const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (_, _) => const Text('-'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          adjustmentAsync.when(
            data: (adj) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  adj.trainingRecommendation,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Impact: ${adj.statusLabel}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: syncState.isSyncingHealth
                      ? null
                      : () async {
                          await ref
                              .read(cycleSyncNotifierProvider.notifier)
                              .syncFromHealthApps();
                        },
                  icon: syncState.isSyncingHealth
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync, size: 16),
                  label: const Text('Sync Flo / Health'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => context.push(AppRoutes.cycle),
                  icon: const Icon(Icons.tune, size: 16),
                  label: const Text('Open Tracker'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: context.hxSwap(
                      Colors.white,
                      (hx) => hx.onPrimary,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Biometrics ───────────────────────────────────────────────────────────

  Widget _buildEmptyBiometricsCard(ThemeData theme) {
    return GlassContainer(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Icon(
            Icons.monitor_heart_outlined,
            size: 36,
            color: AppColors.outline,
          ),
          const SizedBox(height: 12),
          Text(
            'No Synced Data Yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Connect at least one integration above to sync biometric data.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.secondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildBiometricsGrid(
    ThemeData theme,
    List<HealthSampleData> samples,
    DailyHealthRead? lastRead,
  ) {
    double? val(String kind) {
      final read = lastRead?.readForKind(kind);
      if (read != null && !read.isAvailable) return null;
      return samples.where((s) => s.kind == kind).firstOrNull?.value;
    }

    String? status(String kind) {
      final read = lastRead?.readForKind(kind);
      if (read == null || read.isAvailable) return null;
      return _statusText(read.status);
    }

    final steps = val('steps');
    final sleep = val('sleep_hours');
    final kcal = val('active_kcal');
    final hr = val('resting_hr');
    final water = val('water_ml');
    final food = val('food_kcal');

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.3,
      children: [
        _buildMetricCard(
          'ACTIVE STEPS',
          steps == null ? null : '${steps.round()} steps',
          Icons.directions_walk,
          context.hxInk(Colors.orange),
          theme,
          status: status('steps'),
          onTap: () => context.push(AppRoutes.steps),
        ),
        _buildMetricCard(
          'SLEEP DEPTH',
          sleep == null ? null : '${sleep.toStringAsFixed(1)} hrs',
          Icons.bedtime,
          context.hxInk(Colors.indigo),
          theme,
          status: status('sleep_hours'),
          onTap: () => context.push(AppRoutes.sleep),
        ),
        _buildMetricCard(
          'WATER INTAKE',
          water == null ? null : '${water.round()} ml',
          Icons.water_drop,
          context.hxInk(Colors.blue),
          theme,
          status: status('water_ml'),
        ),
        _buildMetricCard(
          'FOOD ENERGY',
          food == null ? null : '${food.round()} kcal',
          Icons.restaurant,
          context.hxInk(Colors.green),
          theme,
          status: status('food_kcal'),
        ),
        _buildMetricCard(
          'ACTIVE KCAL',
          kcal == null ? null : '${kcal.round()} kcal',
          Icons.local_fire_department,
          context.hxInk(Colors.red),
          theme,
          status: status('active_kcal'),
        ),
        _buildMetricCard(
          'RESTING HR',
          hr == null ? null : '${hr.round()} bpm',
          Icons.favorite,
          context.hxInk(Colors.teal),
          theme,
          status: status('resting_hr'),
        ),
      ],
    );
  }

  Widget _buildMetricCard(
    String label,
    String? value,
    IconData icon,
    Color color,
    ThemeData theme, {
    String? status,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: onTap != null
                  ? color.withValues(alpha: 0.4)
                  : AppColors.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: onTap != null ? color : AppColors.secondary,
                          fontSize: 10,
                          letterSpacing: 1.0,
                          fontWeight: onTap != null ? FontWeight.bold : null,
                        ),
                      ),
                      if (onTap != null) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 9,
                          color: color,
                        ),
                      ],
                    ],
                  ),
                  Icon(icon, size: 18, color: color),
                ],
              ),
              Text(
                value ?? status ?? 'No data',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: value == null ? 16 : null,
                  color: value == null ? AppColors.secondary : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusText(HealthReadStatus status) {
    switch (status) {
      case HealthReadStatus.available:
        return 'Available';
      case HealthReadStatus.denied:
        return 'Permission denied';
      case HealthReadStatus.unavailable:
        return 'Unavailable';
      case HealthReadStatus.error:
        return 'Read error';
      case HealthReadStatus.empty:
        return 'No data';
    }
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  void _togglePermission(String key, bool connect) async {
    if (connect) {
      final success = await ref
          .read(healthServiceProvider)
          .requestPermissions(key);
      if (success) {
        final current = ref.read(healthPermissionStatusProvider);
        ref.read(healthPermissionStatusProvider.notifier).state = {
          ...current,
          key: true,
        };
        _syncAllData();
      }
    } else {
      await ref.read(healthServiceProvider).forgetGrant();
      final current = ref.read(healthPermissionStatusProvider);
      ref.read(healthPermissionStatusProvider.notifier).state = {
        ...current,
        key: false,
      };
    }
  }

  /// [asked] is false for the sync that runs when this screen opens.
  Future<void> _syncAllData({bool asked = false}) async {
    setState(() => _isSyncing = true);
    final result = await ref.read(healthServiceProvider).runDailySync();
    ref.read(lastDailyHealthReadProvider.notifier).state = result;
    ref.read(lastHealthSyncTimestampProvider.notifier).state = DateTime.now();
    await ref.read(healthWeightSyncProvider)(asked: asked);
    if (!mounted) return;
    setState(() => _isSyncing = false);
    AppNotice.show(
      context,
      _syncMessage(result),
      kind: result.hasAnyAvailableMetric
          ? AppNoticeKind.success
          : AppNoticeKind.error,
    );
  }

  String _syncMessage(DailyHealthRead result) {
    if (result.hasAnyAvailableMetric) {
      final parts = <String>[];
      if (result.steps.isAvailable && result.steps.value != null) {
        parts.add('${result.steps.value!.round()} steps');
      }
      if (result.activeKcal.isAvailable && result.activeKcal.value != null) {
        parts.add('${result.activeKcal.value!.round()} kcal');
      }
      if (result.sleepHours.isAvailable && result.sleepHours.value != null) {
        parts.add('${result.sleepHours.value!.toStringAsFixed(1)}h sleep');
      }
      if (parts.isNotEmpty) {
        return 'Synced: ${parts.join(', ')}';
      }
      return 'Health data synced.';
    }
    switch (result.overallStatus) {
      case HealthReadStatus.denied:
        return 'Access to health data was denied.';
      case HealthReadStatus.unavailable:
        return 'Health data is not available on this device.';
      case HealthReadStatus.error:
        return 'Failed to read health data.';
      case HealthReadStatus.empty:
        return 'No new health data in Health Connect for today.';
      case HealthReadStatus.available:
        return 'Health data synced.';
    }
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
