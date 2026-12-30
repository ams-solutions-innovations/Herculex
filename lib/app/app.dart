import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/app_access.dart';
import 'package:herculex/app/app_theme_key.dart';
import 'package:herculex/app/night_fade.dart';
import 'package:herculex/app/night_switch.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/app/router/router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/app/widget_theme_sync.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/notifications/in_app_notification_overlay.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/core/utils/clock.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/design_system/components/hx_layout_scope.dart';
import 'package:herculex/design_system/components/keyboard_dismisser.dart';
import 'package:herculex/design_system/components/orphaned_keyboard_guard.dart';
import 'package:herculex/design_system/motion/hx_motion_scope.dart';
import 'package:herculex/design_system/theme/app_theme.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/theme/system_ui.dart';
import 'package:herculex/design_system/theme/theme_provider.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/analytics_providers.dart';
import 'package:herculex/features/auth/application/account_session_coordinator.dart';
import 'package:herculex/features/auth/application/account_session_providers.dart';
import 'package:herculex/features/auth/presentation/widgets/auth_link_failure_listener.dart';
import 'package:herculex/features/auth/presentation/widgets/auth_password_recovery_listener.dart';
import 'package:herculex/features/buddy/application/buddy_providers.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/data/coach_story_taps.dart';
import 'package:herculex/features/coach/domain/coach_story_notification.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/data/fasting_schedule_action_queue.dart';
import 'package:herculex/features/fasting/domain/fasting_plan.dart';
import 'package:herculex/features/fasting/domain/fasting_schedule_occurrence.dart';
import 'package:herculex/features/gamification/application/gamification_providers.dart';
import 'package:herculex/features/gyms/presentation/gym_picker_sheet.dart';
import 'package:herculex/features/health/application/health_auto_sync.dart';
import 'package:herculex/features/labs/application/labs_providers.dart';
import 'package:herculex/features/measurements/presentation/quick_log_weight.dart';
import 'package:herculex/features/notifications/application/notification_settings_provider.dart';
import 'package:herculex/features/notifications/data/notification_sync_service.dart';
import 'package:herculex/features/nutrition/application/minimum_reached_providers.dart';
import 'package:herculex/features/nutrition/application/nutrition_providers.dart';
import 'package:herculex/features/nutrition/application/tdee_recalibration_controller.dart';
import 'package:herculex/features/nutrition/domain/meal.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/rambler_food_dialog.dart';
import 'package:herculex/features/nutrition/presentation/sheets/food_picker_sheet.dart';
import 'package:herculex/features/nutrition/presentation/widgets/quick_scan_food.dart';
import 'package:herculex/features/settings/application/night_mode_providers.dart';
import 'package:herculex/features/settings/presentation/widgets/clock_format_scope.dart';
import 'package:herculex/features/shell/desktop_app_shell.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/shell/rail_tools.dart';
import 'package:herculex/features/shell/router_location_builder.dart';
import 'package:herculex/features/sleep/application/sleep_providers.dart';
import 'package:herculex/features/sleep/application/wake_alarm_providers.dart';
import 'package:herculex/features/sleep/data/sleep_check_in_taps.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in.dart';
import 'package:herculex/features/sleep/domain/sleep_check_in_notification.dart';
import 'package:herculex/features/sleep/domain/sleep_outlook_notification_payload.dart';
import 'package:herculex/features/sleep/presentation/sheets/sleep_check_in_sheet.dart';
import 'package:herculex/features/supplements/application/supplement_providers.dart';
import 'package:herculex/features/supplements/data/pending_supplement_action_queue.dart';
import 'package:herculex/features/supplements/data/supplement_repository.dart';
import 'package:herculex/features/supplements/domain/supplement.dart';
import 'package:herculex/features/supplements/domain/supplement_notification_payload.dart';
import 'package:herculex/features/watch/application/watch_layout_provider.dart';
import 'package:herculex/features/weekly_report/application/weekly_report_deep_link.dart';
import 'package:herculex/features/weekly_report/application/weekly_report_resume.dart';
import 'package:herculex/features/weekly_report/data/weekly_report_action_queue.dart';
import 'package:herculex/features/workouts/application/circuits_providers.dart';
import 'package:herculex/features/workouts/application/rest_timer_auto_start.dart';
import 'package:herculex/features/workouts/application/rest_timer_wear_bridge.dart';
import 'package:herculex/features/workouts/application/workout_bubble_controller.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/data/workout_notification_action_queue.dart';
import 'package:herculex/features/workouts/data/workout_quick_action_settings.dart';
import 'package:herculex/features/workouts/domain/ongoing_workout_surface_snapshot.dart';
import 'package:herculex/features/workouts/domain/workout_notification_command.dart';
import 'package:herculex/features/workouts/presentation/dialogs/watch_discard_question_dialog.dart';
import 'package:herculex/features/workouts/presentation/sheets/exercise_picker_sheet.dart';
import 'package:herculex/services/ai/pending_ai_scan_service.dart';
import 'package:herculex/services/platform/active_workout_surface_sync_policy.dart';
import 'package:herculex/services/platform/image_pick_guard.dart';
import 'package:herculex/services/platform/widget_dashboard_sync.dart';
import 'package:herculex/services/platform/workout_bubble_service.dart';
import 'package:herculex/services/platform/workout_notification_service.dart';
import 'package:image_picker/image_picker.dart';

class HerculexApp extends ConsumerStatefulWidget {
  const HerculexApp({super.key});

  @override
  ConsumerState<HerculexApp> createState() => _HerculexAppState();
}

class _HerculexAppState extends ConsumerState<HerculexApp> {
  late final PlatformCapabilities _caps = ref.read(
    platformCapabilitiesProvider,
  );
  late final AppLifecycleListener _lifecycleListener;
  Timer? _workoutActionDrainTimer;
  bool _isDrainingWorkoutActions = false;
  Timer? _notificationSyncDebounce;
  Timer? _fastingScheduleCheckTimer;

  /// Workout Bubble visibility inputs. The bubble is only ever shown while the
  /// app is in the background, so its state has to be tracked here rather than
  /// derived on demand — provider changes can move the bubble too (a workout
  /// ending on the watch, the setting being switched off).
  bool _appBackgrounded = false;
  bool _bubblePermissionGranted = false;

  /// Bumped on every [_syncBubble] call. Syncs overlap — a set edit, the
  /// target listener and the stats listener all fire for one write — and each
  /// awaits a query, so an older one can finish last and push stale values.
  /// Only the newest call is allowed to reach the native side.
  int _bubbleSyncGeneration = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      ref.read(authRepositoryProvider).hydrate();
    });
    if (_caps.requiresInitialSync) {
      // A fresh browser database is empty until the first pull lands;
      // repairing "drifted" schedules before then would rewrite rows that are
      // still on their way down.
      ref.listenManual<AsyncValue<bool>>(initialSyncReadyProvider, (_, next) {
        if ((next.valueOrNull ?? false) && !_schedulesRepaired) {
          _schedulesRepaired = true;
          unawaited(_repairDriftedSchedules());
        }
      }, fireImmediately: true);
    } else {
      Future<void>.microtask(_repairDriftedSchedules);
    }

    _lifecycleListener = AppLifecycleListener(
      // No onInactive: it fires on any focus loss while the app is still on
      // screen (notification shade, a system dialog, a permission prompt) and
      // would raise the bubble on top of the app. Only a hidden app counts.
      onHide: _onBackground,
      onPause: _onBackground,
      onResume: _onForeground,
      onShow: _onForeground,
    );

    if (_caps.isNative) {
      _installNativeBridges();
    }
  }

  bool _schedulesRepaired = false;

  Future<void> _repairDriftedSchedules() async {
    try {
      await ref
          .read(scheduledWorkoutServiceProvider)
          .autoRepairDriftedSchedules();
    } catch (_) {}
  }

  /// Everything that talks to a native plugin or method channel: the ongoing
  /// workout notification, the Workout Bubble, notification-tap queues,
  /// home-screen widgets, fasting auto-start and Gym Buddy resume. None of it
  /// exists on the web.
  void _installNativeBridges() {
    // Signed out (or not yet told whose the data is) means no access on the
    // home and lock screens either.
    ref.listenManual<AccountPhase>(accountPhaseProvider, (_, phase) {
      if (!ref.read(signInRequiredProvider)) return;
      applyAccessToWidgets(phase);
      applyAccessToWatch(
        phase,
        fastingRevision: () =>
            ref.read(wearSyncRevisionAllocatorProvider).next(),
        feed: () {
          ref.invalidate(wearSyncControllerProvider);
          ref.invalidate(wearWorkoutSyncControllerProvider);
        },
      );
      if (_locked) _stopPendingWorkoutActionDrain();
      _syncNotification();
    }, fireImmediately: true);
    WorkoutNotificationService.onNotificationTap = () {
      ref.read(mainTabIndexProvider.notifier).state = MainTab.train.index;
    };
    WorkoutNotificationService.onNotificationAction =
        (actionId, sessionId, setId) async => _applyWorkoutNotificationAction(
          actionId,
          sessionId: sessionId,
          targetSetId: setId,
        );
    WorkoutNotificationService.instance.init();
    // Popup controls carry action IDs or value edits back to the app.
    WorkoutBubbleService.onAction = (actionId, sessionId, setId, value) async {
      await _applyWorkoutBubbleAction(
        actionId,
        sessionId: sessionId,
        targetSetId: setId,
        value: value,
      );
      await _syncBubble();
    };
    WorkoutBubbleService.instance.init();
    Future<void>.microtask(_refreshBubblePermission);
    Future<void>.microtask(_drainPendingWorkoutNotificationActions);
    Future<void>.microtask(_drainPendingFastingScheduleActions);
    Future<void>.microtask(_drainPendingWeeklyReportOpen);
    Future<void>.microtask(_drainPendingSupplementActions);
    Future<void>.microtask(_drainOpenedAlarm);
    Future<void>.microtask(() async {
      // The plugin does not fire the tap callback for the launching tap.
      final plugin = ref.read(localNotificationsPluginProvider);
      try {
        final launchDetails = await plugin.getNotificationAppLaunchDetails();
        if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
          final payload = launchDetails.notificationResponse?.payload;
          if (WeeklyReportDeepLink.launchedByWeeklyReport(launchDetails)) {
            await _openWeeklyReport();
          } else if (isSleepOutlookPayload(payload)) {
            await _openSleepOutlook();
          } else if (isSleepWindDownPayload(payload)) {
            await _openSleepWindDown();
          } else if (sleepCheckInDateFromPayload(payload) case final night?) {
            await _openSleepCheckIn(night);
          } else if (coachStoryDateFromPayload(payload) != null) {
            await _openCoachStory();
          } else if (isSupplementPayload(payload)) {
            final suppId = supplementIdFromPayload(payload);
            if (suppId != null) {
              await _handleSupplementTap(suppId);
            }
          }
        }
      } catch (_) {}
    });
    Future<void>.microtask(_checkAndAutoStartFastingSchedules);
    _startFastingScheduleCheck();
    // An Android reboot clears exact alarms, and edits made offline before
    // the app last closed still need to reach the notification plugin —
    // full rehydrate on every launch, same reasoning as workout actions.
    Future<void>.microtask(_rehydrateFastingSchedules);
    // Same reasoning again: buddySessionControllerProvider comes back with
    // its default not-sharing state on every cold start, even when
    // buddy_sessions_local still has a live row and the shared exercise
    // list is sitting durably in the event log. Without this, a killed and
    // reopened app silently drops out of an active Gym Buddy session.
    Future<void>.microtask(
      () => ref.read(buddySessionControllerProvider.notifier).resumeIfActive(),
    );
    Future<void>.microtask(() {
      ref.read(notificationSyncServiceProvider).syncAll();
    });

    // Listen for the scanner deep-link from the Scanner home-screen widget.
    // When the user taps the widget, Android sends 'openScanner' via
    // the widget MethodChannel. We push the barcode scanner route.
    const widgetChannel = MethodChannel('com.ams.herculex/widget');

    Future<BuildContext?> waitForNavContext() async {
      if (ref.read(profileProvider).isLoading) {
        try {
          await ref.read(profileProvider.future);
        } catch (_) {}
        // Allow GoRouter's refreshListenable redirect from /splash -> /app to
        // settle before callers open modal sheets on rootNavigatorKey.
        await WidgetsBinding.instance.endOfFrame;
      }
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        return ctx;
      }
      final completer = Completer<BuildContext?>();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        completer.complete(rootNavigatorKey.currentContext);
      });
      return completer.future;
    }

    Future<void> handleWidgetCall(MethodCall call) async {
      // Widgets reach the app without the router.
      if (!await _appAccess()) return;
      if (call.method == 'openActiveWorkout' && mounted) {
        final args = (call.arguments as Map?)?.cast<String, dynamic>();
        final action = args?['action'] as String?;
        ref.read(mainTabIndexProvider.notifier).state = MainTab.train.index;
        ref.read(routerProvider).go(AppRoutes.app);

        if (action == 'add_exercise') {
          final navContext = await waitForNavContext();
          final activeSession = ref.read(activeSessionProvider).valueOrNull;
          if (activeSession != null &&
              navContext != null &&
              navContext.mounted) {
            final results = await ExercisePickerSheet.show(navContext);
            if (results == null || results.isEmpty || !navContext.mounted) {
              return;
            }
            final repo = ref.read(workoutsRepositoryProvider);
            final circuitIds = <int>{};
            for (final result in results) {
              if (!navContext.mounted) {
                return;
              }
              if (result.circuitId != null) {
                if (!circuitIds.contains(result.circuitId!)) {
                  circuitIds.add(result.circuitId!);
                  await ref
                      .read(circuitsRepositoryProvider)
                      .addCircuitToSession(
                        sessionId: activeSession.id,
                        circuitId: result.circuitId!,
                      );
                }
                continue;
              }
              final picked = result.exercise;
              final variant = result.equipmentVariant ?? picked.modality;
              await repo.addExerciseToSession(
                sessionId: activeSession.id,
                exerciseId: picked.id,
                equipmentVariant: variant,
              );
            }
          }
        }
        return;
      }
      if (call.method == 'widgetCommand' && mounted) {
        final args = (call.arguments as Map?)?.cast<String, dynamic>();
        await _handleWidgetCommand(
          args?['command'] as String?,
          args?['arg'] as String?,
          waitForNavContext: waitForNavContext,
        );
        return;
      }
      if (call.method == 'openRoute' && mounted) {
        // Home-screen widgets that open a screen (CNS, Recovery, Fasting).
        final args = call.arguments;
        final route = switch (args) {
          Map() => args['route'] as String?,
          String() => args,
          _ => null,
        };
        if (route == null) {
          return;
        }
        final router = ref.read(routerProvider);
        router.go(AppRoutes.app);
        router.push(route);
        return;
      }
      if (call.method == 'openNutrition' && mounted) {
        ref.read(mainTabIndexProvider.notifier).state = MainTab.food.index;
        ref.read(routerProvider).go(AppRoutes.app);
        return;
      }
      if (call.method == 'addWater') {
        // Quick Actions widget's "+250 ml" button.
        await ref
            .read(nutritionRepositoryProvider)
            .addWaterMl(ref.read(clockProvider).now(), 250);
        return;
      }
      if (call.method == 'openFoodSearch' && mounted) {
        ref.read(mainTabIndexProvider.notifier).state = MainTab.food.index;
        ref.read(routerProvider).go(AppRoutes.app);
        final navContext = await waitForNavContext();
        if (navContext != null && navContext.mounted) {
          final now = ref.read(clockProvider).now();
          final date = DateTime(now.year, now.month, now.day);
          // No meal context from a widget tap: pick by time of day, not a
          // fixed 'lunch' that filed breakfast and dinner under it.
          await FoodPickerSheet.show(
            navContext,
            date: date,
            mealKey: Meal.forTimeOfDay(now).name,
          );
        }
        return;
      }
      if (call.method == 'openScanner' && mounted) {
        ref.read(mainTabIndexProvider.notifier).state = MainTab.food.index;
        ref.read(routerProvider).go(AppRoutes.app);
        final navContext = await waitForNavContext();
        if (navContext != null && navContext.mounted) {
          await scanAndLogFood(navContext, ref);
        }
        return;
      }
      if (call.method == 'openCameraFoodLog' && mounted) {
        // The Today's Calories widget's "Photo" button: go straight to the
        // camera, same as tapping "Take a photo of food" inside
        // FoodPickerSheet, instead of landing on the Nutrition tab and making
        // the user find the camera action themselves.
        ref.read(mainTabIndexProvider.notifier).state = MainTab.food.index;
        ref.read(routerProvider).go(AppRoutes.app);
        final now = ref.read(clockProvider).now();
        final mealKey = Meal.forTimeOfDay(now).name; // As openFoodSearch.
        final date = DateTime(now.year, now.month, now.day);
        final notices = AppNotice.of(context);
        await ref
            .read(pendingAiScanServiceProvider)
            .setPendingContext(
              PendingAiScanContext(
                type: AiScanContextType.food,
                mealKey: mealKey,
                dateIso: date.toIso8601String(),
              ),
            );
        final picked = await pickOrExplain(
          notices,
          () => ImagePicker().pickImage(
            source: ImageSource.camera,
            maxWidth: 1024,
            maxHeight: 1024,
            imageQuality: 85,
          ),
        );
        await ref.read(pendingAiScanServiceProvider).clearPendingContext();
        final navContext = await waitForNavContext();
        if (picked != null && navContext != null && navContext.mounted) {
          await RamblerFoodDialog.show(
            navContext,
            initialPhotos: [File(picked.path)],
            initialMealKey: mealKey,
            date: date,
          );
        }
      }
    }

    widgetChannel.setMethodCallHandler(handleWidgetCall);
    // A widget tap that cold-started the app was parked natively because this
    // handler did not exist yet. Collect it once the first frame is up.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final pending = await widgetChannel.invokeMapMethod<String, dynamic>(
        'takePendingAction',
      );
      final method = pending?['method'] as String?;
      if (method != null && mounted) {
        await handleWidgetCall(MethodCall(method, pending?['args']));
      }
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _stopPendingWorkoutActionDrain();
    _stopFastingScheduleCheck();
    _notificationSyncDebounce?.cancel();
    if (_caps.isNative) {
      WorkoutNotificationService.instance.cancel();
      WorkoutBubbleService.instance.hide();
    }
    super.dispose();
  }

  /// Signed out of a build that asks for a sign-in, or signed in and not yet
  /// told whose the phone's data is: none of it may show outside the app.
  bool get _locked {
    final phase = ref.read(accountPhaseProvider);
    return ref.read(signInRequiredProvider) &&
        (phase == AccountPhase.signedOut || phase == AccountPhase.choosingData);
  }

  /// Whether something that came from outside the app may act on it. Waits
  /// out a cold start, and then a frame, so the router has left /splash before
  /// a caller opens a sheet.
  Future<bool> _appAccess() async {
    if (!mounted) return false;
    final container = ProviderScope.containerOf(context, listen: false);
    final mustWait = !appAccessSettled(container);
    final open = await waitForAppAccess(container);
    if (mustWait) await WidgetsBinding.instance.endOfFrame;
    return open && mounted;
  }

  void _onBackground() {
    _appBackgrounded = true;
    if (!_caps.isNative) {
      return;
    }
    _stopFastingScheduleCheck();
    _syncNotification();
    unawaited(_syncBubble());
  }

  void _onForeground() {
    ref.invalidate(localDayProvider);
    _appBackgrounded = false;
    // Browser tabs too: coming back to a tab is when it has missed edits made
    // on another device.
    unawaited(ref.read(syncServiceProvider).syncOnResume());
    if (!_caps.isNative) {
      return;
    }
    unawaited(_drainBackgroundWrites());
    _startFastingScheduleCheck();
    _syncNotification();
    // Re-read on every resume: the user can revoke "Display over other apps"
    // from system settings at any time, and coming back is the only moment we
    // reliably get to notice.
    unawaited(_refreshBubblePermission());
  }

  /// The notification isolate saves straight to disk, behind this isolate's
  /// cached preferences: they are read again before anything drains a queue or
  /// shows a rating.
  Future<void> _drainBackgroundWrites() async {
    await ref.read(sleepCheckInRepositoryProvider).reloadFromDisk();
    if (!mounted) return;
    _drainPendingWorkoutNotificationActions();
    _drainPendingFastingScheduleActions();
    unawaited(_drainPendingWeeklyReportOpen());
    unawaited(_drainPendingSupplementActions());
    unawaited(_drainOpenedAlarm());
    unawaited(_checkAndAutoStartFastingSchedules());
  }

  /// Reconciles the bubble with the current session, setting and permission,
  /// and refreshes what its popup displays. Idempotent — the native side
  /// re-renders an already-visible bubble rather than rebuilding it, so this is
  /// also the update path after every set edit.
  ///
  /// [snapshot] lets a caller that already built one hand it over, so a set
  /// edit costs a single target query rather than one per surface.
  Future<void> _syncBubble({OngoingWorkoutSurfaceSnapshot? snapshot}) async {
    if (!WorkoutBubbleService.instance.isSupported) {
      return;
    }
    final generation = ++_bubbleSyncGeneration;
    if (_locked) {
      await WorkoutBubbleService.instance.hide();
      return;
    }
    final sessionAsync = ref.read(activeSessionProvider);
    final visible = shouldShowWorkoutBubble(
      activeSession: sessionAsync,
      enabled: ref.read(workoutBubbleEnabledProvider),
      appBackgrounded: _appBackgrounded,
      permissionGranted: _bubblePermissionGranted,
    );
    // `valueOrNull`, not `asData`: an errored provider that retains a previous
    // session is `hasValue`, which the policy above accepts, but `asData` is
    // null for it.
    final session = sessionAsync.valueOrNull;
    if (!visible || session == null) {
      await WorkoutBubbleService.instance.hide();
      return;
    }

    final resolved = snapshot ?? await _surfaceSnapshotFor(session);
    if (!mounted || generation != _bubbleSyncGeneration) {
      return;
    }
    // An awaited query above can outlive the session it was started for.
    if (ref.read(activeSessionProvider).valueOrNull?.id != session.id) {
      return;
    }
    // ...and so can the app coming back to the foreground: the visibility
    // check at the top ran before that await.
    if (!_appBackgrounded) {
      await WorkoutBubbleService.instance.hide();
      return;
    }

    final stats =
        ref.read(activeSessionStatsProvider(session.id)).valueOrNull ??
        const LiveWorkoutStats();
    final weightFormat = ref.read(weightFormatProvider);
    final tonnageText = weightFormat.formatTonnage(stats.totalTonnageKg);
    final setsText = stats.totalSets == 0
        ? '0'
        : (stats.completedSets == stats.totalSets
              ? '${stats.totalSets}'
              : '${stats.completedSets} / ${stats.totalSets}');

    await WorkoutBubbleService.instance.show(
      sessionId: session.id,
      startedAtEpochMs: session.startedAt.millisecondsSinceEpoch,
      exerciseName: resolved.exerciseName,
      subtitle: resolved.subtitle,
      setNumber: resolved.setNumberShort,
      isWarmup: resolved.isWarmup,
      weight: resolved.weightKg != null
          ? weightFormat.formatValue(resolved.weightKg!)
          : '-',
      reps: resolved.reps != null ? '${resolved.reps}' : '-',
      rpe: resolved.rpeLabel ?? 'RPE',
      totalSetsText: setsText,
      tonnageText: tonnageText,
      lastSetText: resolved.lastSetSummary,
      targetSetId: resolved.targetSetId,
      actions: [
        for (final action in resolved.actions)
          <String, Object?>{
            'id': action.id,
            'label': action.label,
            // Which control is the primary one is a workout-domain call, so
            // it is decided here rather than by the native renderer matching
            // on an action ID it would have to keep in sync.
            'primary': action.id == WorkoutNotificationActionIds.completeSet,
          },
      ],
    );
  }

  Future<void> _refreshBubblePermission() async {
    if (!WorkoutBubbleService.instance.isSupported) {
      return;
    }
    final granted = await WorkoutBubbleService.instance.hasPermission();
    if (!mounted) {
      return;
    }
    _bubblePermissionGranted = granted;
    await _syncBubble();
  }

  /// Several independent providers (session exercises, and one per exercise's
  /// sets) can each fire a listener for the same underlying database write —
  /// e.g. completing a set touches both the sets table and, via cascading
  /// recalculation, the exercise row. Debouncing collapses those near-
  /// simultaneous triggers into a single native `update()` call instead of
  /// reposting the notification once per listener.
  void _syncNotification() {
    if (!_caps.hasLocalNotifications) {
      return;
    }
    _notificationSyncDebounce?.cancel();
    _notificationSyncDebounce = Timer(
      const Duration(milliseconds: 200),
      _syncNotificationNow,
    );
  }

  /// Reads the supplement list and fires a notification for any supplement
  /// that has [SupplementSchedule.postWorkout] set.
  void _firePostWorkoutSupplementReminder() {
    if (!_caps.hasLocalNotifications) {
      return;
    }
    try {
      final notifSettings = ref.read(notificationSettingsProvider);
      if (!notifSettings.postWorkoutSupplementEnabled) {
        return;
      }

      final prefs = ref.read(sharedPreferencesProvider);
      final repo = SupplementRepository(prefs);
      final takenToday = repo.loadTakenToday();
      final postWorkout = repo
          .loadSupplements()
          .where(
            (s) =>
                s.schedule == SupplementSchedule.postWorkout &&
                !takenToday.contains(s.id),
          )
          .map((s) => s.name)
          .toList();
      if (postWorkout.isNotEmpty) {
        WorkoutNotificationService.instance.showSupplementReminder(postWorkout);
      }
    } catch (_) {
      // Silently ignore — supplement reminder is non-critical.
    }
  }

  void _syncNotificationNow() {
    if (_locked) {
      WorkoutNotificationService.instance.cancel();
      unawaited(_syncBubble());
      return;
    }
    final sessionAsync = ref.read(activeSessionProvider);
    if (!sessionAsync.hasValue) {
      return;
    }
    final session = sessionAsync.asData?.value;
    final notifSettings = ref.read(notificationSettingsProvider);
    if (shouldClearOngoingWorkoutSurface(sessionAsync) ||
        !notifSettings.activeWorkoutBannerEnabled) {
      if (shouldClearOngoingWorkoutSurface(sessionAsync) &&
          ref.read(activeWorkoutFocusedExerciseIdProvider) != null) {
        ref.read(activeWorkoutFocusedExerciseIdProvider.notifier).state = null;
      }
      _stopPendingWorkoutActionDrain();
      WorkoutNotificationService.instance.cancel();
      // The bubble has its own setting and must not inherit the banner's;
      // on the live path below `_syncWorkoutNotificationFor` reconciles it
      // with the snapshot it already built.
      unawaited(_syncBubble());
      return;
    }
    if (session == null) {
      return;
    }
    _startPendingWorkoutActionDrain();
    unawaited(_syncWorkoutNotificationFor(session));
  }

  /// The display model shared by every ongoing-workout surface — the tray
  /// notification and the Workout Bubble's popup both render exactly this, so
  /// they can never disagree about which set the user is on.
  Future<OngoingWorkoutSurfaceSnapshot> _surfaceSnapshotFor(
    WorkoutSessionData session,
  ) async {
    final repo = ref.read(workoutsRepositoryProvider);
    final focusedId = ref.read(activeWorkoutFocusedExerciseIdProvider);
    final target = await repo.activeNotificationTargetForSession(
      session.id,
      focusedWorkoutExerciseId: focusedId,
    );
    final weightFormat = ref.read(weightFormatProvider);
    return buildOngoingWorkoutSurfaceSnapshot(
      target: target,
      formatWeight: weightFormat.format,
      loadStepKg: ref.read(quickLoadStepProvider),
    );
  }

  Future<void> _syncWorkoutNotificationFor(WorkoutSessionData session) async {
    final snapshot = await _surfaceSnapshotFor(session);
    if (!mounted) {
      return;
    }
    final activeSession = ref.read(activeSessionProvider).asData?.value;
    if (activeSession?.id != session.id) {
      return;
    }

    // Reuses the snapshot rather than letting the bubble query for its own.
    unawaited(_syncBubble(snapshot: snapshot));
    unawaited(
      WorkoutNotificationService.instance.showOrUpdate(
        sessionId: session.id,
        startedAt: session.startedAt,
        exerciseName: snapshot.exerciseName,
        workoutName: session.name,
        currentSet: snapshot.currentSet,
        totalSets: snapshot.totalSets,
        weightLabel: snapshot.weightLabel,
        loadStepLabel: snapshot.loadStepLabel,
        actions: snapshot.actions,
        targetSetId: snapshot.targetSetId,
        reps: snapshot.reps,
        setLabel: snapshot.setLabel,
      ),
    );
  }

  Future<bool> _applyWorkoutBubbleAction(
    String actionId, {
    int? sessionId,
    int? targetSetId,
    String? value,
  }) async {
    if (!ref.read(appUnlockedProvider)) return false;
    final session = ref.read(activeSessionProvider).asData?.value;
    if (session == null) {
      return false;
    }
    if (sessionId != null && sessionId != session.id) {
      return true;
    }

    final repo = ref.read(workoutsRepositoryProvider);
    final target = await repo.activeNotificationTargetForSession(session.id);
    if (target == null) {
      return false;
    }
    final targetSet = target.set;
    // Value edits go to the set the popup was showing, not whatever the
    // target has become since — a "Done" a moment earlier moves the target
    // on before the popup re-renders. Toggles need the current row, so a
    // stale toggle is dropped instead; the resync then shows the real state.
    final editSetId = targetSetId ?? targetSet.id;
    final isStale = targetSetId != null && targetSetId != targetSet.id;

    if (actionId == 'edit_weight' && value != null) {
      final weightFormat = ref.read(weightFormatProvider);
      final parsed = double.tryParse(value.replaceAll(',', '.'));
      if (parsed != null && parsed >= 0) {
        final kg = weightFormat.toKg(parsed);
        await repo.updateSet(setId: editSetId, weightKg: kg);
        await _syncWorkoutNotificationFor(session);
        return true;
      }
    } else if (actionId == 'edit_reps' && value != null) {
      final parsed = int.tryParse(value);
      if (parsed != null && parsed >= 0) {
        await repo.updateSet(setId: editSetId, reps: parsed);
        await _syncWorkoutNotificationFor(session);
        return true;
      }
    } else if (actionId == 'edit_rpe' && value != null) {
      final parsed = double.tryParse(value.replaceAll(',', '.'));
      if (parsed != null && parsed >= 0) {
        final rpeX10 = (parsed * 10).round();
        await repo.updateSet(setId: editSetId, rpeX10: rpeX10);
        await _syncWorkoutNotificationFor(session);
        return true;
      }
    } else if (actionId == 'toggle_warmup') {
      // Tapping the bubble's set number flips the target set between a
      // warmup and a working set — the same switch the set-type menu makes.
      if (!isStale && targetSet.id > 0) {
        await repo.updateSet(
          setId: targetSet.id,
          isWarmup: !targetSet.isWarmup,
        );
        await _syncWorkoutNotificationFor(session);
      }
      return true;
    } else if (actionId == 'complete_set') {
      if (isStale) {
        return true;
      }
      final newCompleted = !targetSet.isCompleted;
      await repo.updateSet(setId: targetSet.id, isCompleted: newCompleted);
      await _syncWorkoutNotificationFor(session);
      return true;
    }

    return _applyWorkoutNotificationAction(
      actionId,
      sessionId: sessionId,
      targetSetId: targetSetId,
    );
  }

  Future<bool> _applyWorkoutNotificationAction(
    String actionId, {
    int? sessionId,
    int? targetSetId,
  }) async {
    if (!ref.read(appUnlockedProvider)) return false;
    final session = ref.read(activeSessionProvider).asData?.value;
    if (session == null) {
      return false;
    }
    if (sessionId != null && sessionId != session.id) {
      return true;
    }

    final repo = ref.read(workoutsRepositoryProvider);
    final target = await repo.activeNotificationTargetForSession(session.id);
    if (target == null) {
      return false;
    }
    if (targetSetId != null && target.set.id != targetSetId) {
      return true;
    }

    final targetSet = target.set;
    final patch = workoutNotificationPatchForAction(
      actionId: actionId,
      set: targetSet,
      weightStepKg: ref.read(quickLoadStepProvider),
    );
    if (patch == null) {
      return true;
    }

    await repo.updateSet(
      setId: targetSet.id,
      reps: patch.reps,
      weightKg: patch.weightKg,
      isCompleted: patch.isCompleted,
    );

    if (patch.isCompleted == true) {
      unawaited(
        ref.read(gamificationServiceProvider).onSetCompletedById(targetSet.id),
      );
    }

    await _syncWorkoutNotificationFor(session);
    return true;
  }

  Future<void> _drainPendingWorkoutNotificationActions() async {
    if (_isDrainingWorkoutActions) {
      return;
    }
    _isDrainingWorkoutActions = true;
    try {
      // Signed out, the actions stay queued.
      if (!await _appAccess()) return;
      final prefs = ref.read(sharedPreferencesProvider);
      final activeSessionId = ref.read(activeSessionProvider).asData?.value?.id;
      final fallbackDrain =
          PendingWorkoutNotificationActionQueue.drainForSession(
            prefs,
            activeSessionId,
          );
      final pending = [...fallbackDrain.actions];
      if (pending.isEmpty && fallbackDrain.remaining.isEmpty) {
        return;
      }

      final remaining = [...fallbackDrain.remaining];
      for (final action in pending) {
        final applied = await _applyWorkoutNotificationAction(
          action.actionId,
          sessionId: action.sessionId ?? activeSessionId,
          targetSetId: action.setId,
        );
        if (!applied) {
          remaining.add(
            PendingWorkoutNotificationAction(
              actionId: action.actionId,
              sessionId: activeSessionId,
              setId: action.setId,
            ),
          );
        }
      }
      await PendingWorkoutNotificationActionQueue.replace(prefs, remaining);
    } finally {
      _isDrainingWorkoutActions = false;
    }
  }

  /// Starts the fast a schedule reminds about, when it's set to autoStart —
  /// skipping if a fast is already running rather than ending it out from
  /// under the user. Shared by both the live tap handler and the
  /// background-tap drain below, since a background tap has no UI to
  /// navigate from anyway.
  Future<void> _startFastFromScheduleIfNeeded(int scheduleId) async {
    final repo = ref.read(fastingRepositoryProvider);
    final schedule = await repo.schedule(scheduleId);
    if (schedule == null || !schedule.autoStart) {
      return;
    }
    final active = await repo.activeSession();
    if (active != null) {
      return;
    }
    final targetSeconds = resolveScheduleTargetSeconds(
      schedule.planName,
      schedule.customTargetSeconds,
    );
    await repo.startSession(targetSeconds);

    final notifEnabled = ref
        .read(notificationSettingsProvider)
        .fastingGoalReachedEnabled;
    final plan = resolveSchedulePlan(schedule.planName);
    final planLabel = plan == FastingPlan.custom
        ? '${targetSeconds ~/ 3600}h'
        : plan.nameString;
    await ref
        .read(fastingNotificationSchedulerProvider)
        .scheduleFastingGoal(
          DateTime.now().add(Duration(seconds: targetSeconds)),
          planName: planLabel,
          enabled: notifEnabled,
        );
  }

  Future<void> _checkAndAutoStartFastingSchedules() async {
    try {
      final repo = ref.read(fastingRepositoryProvider);
      final scheduler = ref.read(fastingScheduleServiceProvider);
      final notifScheduler = ref.read(fastingNotificationSchedulerProvider);
      final notifEnabled = ref
          .read(notificationSettingsProvider)
          .fastingGoalReachedEnabled;
      await scheduler.checkAndAutoStartSchedules(
        repository: repo,
        notificationScheduler: notifScheduler,
        goalNotificationEnabled: notifEnabled,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Fasting auto-start check error: $e');
      }
    }
  }

  void _startFastingScheduleCheck() {
    if (_fastingScheduleCheckTimer?.isActive ?? false) {
      return;
    }
    _fastingScheduleCheckTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_checkAndAutoStartFastingSchedules()),
    );
  }

  void _stopFastingScheduleCheck() {
    _fastingScheduleCheckTimer?.cancel();
    _fastingScheduleCheckTimer = null;
  }

  /// Taps on home-screen widget buttons that act rather than just navigate
  /// (see `HxWidgetProvider.command` on the Android side).
  Future<void> _handleWidgetCommand(
    String? command,
    String? arg, {
    Future<BuildContext?> Function()? waitForNavContext,
  }) async {
    final router = ref.read(routerProvider);
    void showTab(MainTab tab) {
      ref.read(mainTabIndexProvider.notifier).state = tab.index;
      router.go(AppRoutes.app);
    }

    switch (command) {
      case 'openTab':
        showTab(MainTab.fromWidgetArg(arg));
      case 'resumeWorkout':
        showTab(MainTab.train);
      case 'startPlan':
        // Wait until the router has finished cold-start /splash redirection
        // before switching tabs or presenting the gym picker, otherwise a
        // mid-redirect sheet can leave the navigator on a blank screen.
        final navContext =
            await (waitForNavContext?.call() ??
                Future.value(rootNavigatorKey.currentContext));
        if (!mounted) {
          return;
        }
        showTab(MainTab.train);
        await WidgetsBinding.instance.endOfFrame;
        final workout = await ref.read(todaysScheduledWorkoutProvider.future);
        if (workout == null || workout.isStarted || !mounted) {
          return;
        }
        final sheetContext = (navContext != null && navContext.mounted)
            ? navContext
            : rootNavigatorKey.currentContext;
        if (sheetContext == null || !sheetContext.mounted) {
          return;
        }
        final gym = await GymPickerSheet.resolve(sheetContext, ref);
        if (gym.cancelled || !mounted) {
          return;
        }
        try {
          await ref
              .read(scheduledWorkoutServiceProvider)
              .startScheduledWorkout(workout, gymId: gym.gymId);
        } on StateError {
          return;
        }
        ref.invalidate(todaysScheduledWorkoutProvider);
        ref.invalidate(nextScheduledWorkoutProvider);
      case 'logWeight':
        showTab(MainTab.home);
        final navContext =
            await (waitForNavContext?.call() ??
                Future.value(rootNavigatorKey.currentContext));
        if (navContext != null && navContext.mounted) {
          await quickLogWeight(navContext, ref);
        }
      case 'logMiniWorkout':
        showTab(MainTab.home);
        final id = int.tryParse(arg ?? '');
        final today = await ref.read(microWorkoutsTodayProvider.future);
        final item = today.where((m) => m.microWorkout.id == id).firstOrNull;
        if (item == null || item.doneForToday) {
          return;
        }
        await ref
            .read(microWorkoutsRepositoryProvider)
            .logCompletion(item.microWorkout);
    }
  }

  Future<void> _handleFastingScheduleTap(int scheduleId) async {
    if (!await _appAccess()) return;
    await _startFastFromScheduleIfNeeded(scheduleId);
    if (!mounted) {
      return;
    }
    final router = ref.read(routerProvider);
    router.go(AppRoutes.app);
    router.push(AppRoutes.fasting);
  }

  Future<void> _drainPendingFastingScheduleActions() async {
    if (!await _appAccess()) return;
    final prefs = ref.read(sharedPreferencesProvider);
    final ids = PendingFastingScheduleActionQueue.read(prefs);
    if (ids.isEmpty) {
      return;
    }
    await PendingFastingScheduleActionQueue.replace(prefs, const []);
    for (final id in ids) {
      await _startFastFromScheduleIfNeeded(id);
    }
  }

  /// Navigation only (RPT-03): the week is resolved now, not from the payload,
  /// and the report is generated by the view's controller once it opens.
  Future<void> _openWeeklyReport() async {
    if (!await _appAccess()) return;
    final week = WeeklyReportDeepLink.weekForTap(
      now: ref.read(clockProvider).now(),
      timeHHMM: ref.read(notificationSettingsProvider).weeklyReportTimeHHMM,
    );
    final router = ref.read(routerProvider);
    router.go(AppRoutes.app);
    router.push(AppPaths.weeklyReport(week.isoYear, week.isoWeek));
  }

  /// Navigation only: the sleep page reads the outlook itself.
  Future<void> _openSleepOutlook() async {
    if (!await _appAccess()) return;
    final router = ref.read(routerProvider);
    router.go(AppRoutes.app);
    unawaited(router.push(AppRoutes.sleep));
  }

  /// Navigation only: the wind-down screen shows and saves nothing. Sleep is
  /// put underneath it, so "I'm done" lands there.
  Future<void> _openSleepWindDown() async {
    if (!await _appAccess()) return;
    ref.read(mainTabIndexProvider.notifier).state = MainTab.sleep.index;
    final router = ref.read(routerProvider);
    router.go(AppRoutes.app);
    unawaited(router.push(AppRoutes.sleepWindDown));
  }

  /// Opens the morning check-in over the sleep tab.
  Future<void> _openSleepCheckIn(String night) async {
    if (!await _appAccess()) return;
    ref.read(mainTabIndexProvider.notifier).state = MainTab.sleep.index;
    ref.read(routerProvider).go(AppRoutes.app);
    await WidgetsBinding.instance.endOfFrame;
    final context = rootNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    final repo = ref.read(sleepCheckInRepositoryProvider);
    final rated = repo.forDate(night) != null;
    await SleepCheckInSheet.show(context, night: night);
    // The morning has one ping: once the night is rated, the story follows.
    final nowRated = ref.read(sleepCheckInRepositoryProvider).forDate(night);
    if (!rated &&
        nowRated != null &&
        ref.read(notificationSettingsProvider).coachStoryEnabled) {
      await _openCoachStory();
    }
  }

  /// Opens today's story over the home screen: the four cards when the day's
  /// subject has them, otherwise Insights.
  Future<void> _openCoachStory() async {
    if (!await _appAccess()) return;
    final router = ref.read(routerProvider);
    router.go(AppRoutes.app);
    var path = AppRoutes.insights;
    try {
      path = await ref.read(coachStoryRouteProvider.future);
    } on Exception catch (e) {
      if (kDebugMode) debugPrint('Coach story route fell back: $e');
    }
    unawaited(router.push(path));
  }

  /// An answer from the notification that reached the running app.
  Future<void> _answerSleepCheckIn(String night, SleepMood mood) async {
    if (!await _appAccess()) return;
    await ref
        .read(sleepCheckInRepositoryProvider)
        .saveMood(night, mood, ref.read(clockProvider).now());
  }

  Future<void> _drainPendingWeeklyReportOpen() async {
    if (!await _appAccess()) return;
    final prefs = ref.read(sharedPreferencesProvider);
    if (await PendingWeeklyReportOpenQueue.take(prefs)) {
      await _openWeeklyReport();
    }
  }

  /// Stopping the wake-up alarm (or its Open button) leaves the check-in for
  /// that morning with the native side; this opens it.
  Future<void> _drainOpenedAlarm() async {
    final payload = await ref.read(alarmServiceProvider).takeOpenedPayload();
    if (!mounted) return;
    if (sleepCheckInDateFromPayload(payload) case final night?) {
      await _openSleepCheckIn(night);
    }
  }

  Future<void> _drainPendingSupplementActions() async {
    if (!await _appAccess()) return;
    final prefs = ref.read(sharedPreferencesProvider);
    final ids = PendingSupplementActionQueue.read(prefs);
    if (ids.isEmpty) {
      return;
    }
    await PendingSupplementActionQueue.replace(prefs, const []);
    final repo = ref.read(supplementRepositoryProvider);
    for (final id in ids) {
      await repo.markTaken(id, true);
    }
  }

  Future<void> _handleSupplementAction(
    String supplementId,
    String actionId,
  ) async {
    if (!await _appAccess()) {
      // "Done" is kept for the next signed-in launch; a snooze is not.
      if (mounted && actionId == SupplementNotificationActionIds.done) {
        await PendingSupplementActionQueue.enqueue(
          ref.read(sharedPreferencesProvider),
          supplementId,
        );
      }
      return;
    }
    if (actionId == SupplementNotificationActionIds.done) {
      await ref
          .read(supplementRepositoryProvider)
          .markTaken(supplementId, true);
      return;
    }
    if (actionId == SupplementNotificationActionIds.snooze30 ||
        actionId == SupplementNotificationActionIds.snooze60) {
      final minutes = actionId == SupplementNotificationActionIds.snooze30
          ? 30
          : 60;
      final supplements =
          ref.read(supplementsProvider).asData?.value ??
          ref.read(supplementRepositoryProvider).loadSupplements();
      await ref
          .read(supplementNotificationSchedulerProvider)
          .snoozeById(
            supplementId,
            supplements,
            duration: Duration(minutes: minutes),
          );
      return;
    }
  }

  Future<void> _handleSupplementTap(String supplementId) async {
    if (!await _appAccess()) return;
    ref.read(mainTabIndexProvider.notifier).state = MainTab.food.index;
    ref.read(routerProvider).go(AppRoutes.app);
  }

  Future<void> _rehydrateFastingSchedules() async {
    final repo = ref.read(fastingRepositoryProvider);
    final scheduler = ref.read(fastingScheduleServiceProvider);
    final schedules = await repo.watchSchedules().first;
    await scheduler.rescheduleAll(schedules);
  }

  void _startPendingWorkoutActionDrain() {
    if (_workoutActionDrainTimer?.isActive ?? false) {
      return;
    }
    _workoutActionDrainTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_drainPendingWorkoutNotificationActions()),
    );
  }

  void _stopPendingWorkoutActionDrain() {
    _workoutActionDrainTimer?.cancel();
    _workoutActionDrainTimer = null;
  }

  @override
  Widget build(BuildContext context) {
    // Rest after every completed set, wherever it was completed.
    ref.watch(restTimerAutoStartProvider);
    // Top pill when today's intake first reaches the minimum kcal / protein.
    ref.watch(minimumReachedControllerProvider);
    // Adaptive TDEE: recalibrates on app open, on resume and on ActivityLevel
    // change. On the web, only once the first pull has brought the intake and
    // weigh-in history it measures from.
    if (!_caps.requiresInitialSync ||
        (ref.watch(initialSyncReadyProvider).valueOrNull ?? false)) {
      ref.watch(tdeeRecalibrationControllerProvider);
    }
    // Weekly report card: re-read the due week when the app is foregrounded.
    ref.watch(weeklyReportResumeProvider);
    // Health Connect / HealthKit: sync on open, resume and every ~20 min.
    ref.watch(healthAutoSyncProvider);

    // Brings the signed-in account up, and down, in the one safe order: claim
    // the phone (wiping a previous account), then the preferences bridge, then
    // cloud sync. See account_session_coordinator.dart. `select` because the
    // phase is read by the router, not by this build.
    ref.watch(accountSessionProvider.select((_) => null));

    // `_caps` never changes for the life of the app, so these conditional
    // watches are stable across rebuilds.
    if (_caps.isNative) {
      // Initialize wear sync listening.
      ref.watch(wearSyncControllerProvider);
      ref.watch(wearWorkoutSyncControllerProvider);
      // How the member arranged the Apple Watch, and in which colours.
      ref.watch(watchLayoutSyncProvider);
      // Rest countdown + "IT'S GO TIME" on the watch.
      ref.watch(restTimerWearBridgeProvider);
      // Labs stays on the device (GDPR Art. 9); not offered on the web.
      ref.watch(labsLifecycleProvider);
      // Initialize Android home-screen widget sync.
      ref.watch(widgetMacroSyncControllerProvider);
      ref.watch(widgetCnsSyncControllerProvider);
      ref.watch(widgetRecoverySyncControllerProvider);
      ref.watch(widgetFastingSyncControllerProvider);
      ref.watch(widgetThemeSyncControllerProvider);
      ref.watch(widgetDashboardSyncControllerProvider);
      // Initialize local notification syncing across meals, supplements, fasting, daily log.
      ref.watch(notificationSyncServiceProvider);
    }

    final router = ref.watch(routerProvider);
    if (_caps.hasLocalNotifications) {
      WorkoutNotificationService.onNotificationTap = () {
        ref.read(mainTabIndexProvider.notifier).state = MainTab.train.index;
        router.go(AppRoutes.app);
      };
      WorkoutNotificationService.onFastingScheduleTap =
          _handleFastingScheduleTap;
      WorkoutNotificationService.onWeeklyReportTap = _openWeeklyReport;
      WorkoutNotificationService.onSleepOutlookTap = _openSleepOutlook;
      WorkoutNotificationService.onSleepWindDownTap = _openSleepWindDown;
      SleepCheckInTaps.onOpen = _openSleepCheckIn;
      SleepCheckInTaps.onAnswer = _answerSleepCheckIn;
      CoachStoryTaps.onOpen = (_) => _openCoachStory();
      WorkoutNotificationService.onSupplementAction = _handleSupplementAction;
      WorkoutNotificationService.onSupplementTap = _handleSupplementTap;
    }

    // Keep notification in sync when active session changes.
    ref.listen(activeSessionProvider, (previous, next) {
      _syncNotification();
      // A workout can also start or end while the app is backgrounded — most
      // often from the watch — so the bubble follows the session too, not just
      // the lifecycle transitions.
      unawaited(_syncBubble());
      // Fire post-workout supplement reminder when session transitions active→null.
      final hadSession = previous?.asData?.value != null;
      final hasSession = next.asData?.value != null;
      if (hadSession && !hasSession) {
        _firePostWorkoutSupplementReminder();
      }
    });

    ref.listen(unitsProvider, (_, _) => _syncNotification());
    ref.listen(quickLoadStepProvider, (_, _) => _syncNotification());
    ref.listen(notificationSettingsProvider, (_, _) => _syncNotification());
    ref.listen(
      activeWorkoutFocusedExerciseIdProvider,
      (_, _) => _syncNotification(),
    );
    ref.listen(
      workoutBubbleEnabledProvider,
      (_, _) => unawaited(_syncBubble()),
    );

    final activeSession = ref.watch(activeSessionProvider).asData?.value;
    if (activeSession != null) {
      ref.listen(activeWorkoutNotificationTargetProvider(activeSession.id), (
        _,
        next,
      ) {
        if (next.hasValue) {
          _syncNotification();
        }
      });
      // Sets / volume in the bubble come from this stream, which emits after
      // the target query a set edit triggers — without this the popup's
      // totals lag one edit behind.
      ref.listen(activeSessionStatsProvider(activeSession.id), (_, next) {
        if (next.hasValue && _appBackgrounded) {
          unawaited(_syncBubble());
        }
      });
    }

    final themeMode = ref.watch(themeModeProvider);
    final colorTheme = ref.watch(appColorThemeProvider);
    final design = ref.watch(appDesignProvider);
    // Calm motion belongs to the designs that move; Standard never reads it.
    final drawings = ref.watch(showDrawingsProvider);
    final calmMotion =
        ref.watch(calmMotionProvider) && HxLook.of(design).livingMotion;

    // Auto night is the Simplified designs': Standard keeps the saved light/dark choice.
    final autoNight = ref.watch(autoNightProvider) && design.isSimplified;
    final isNight = autoNight && ref.watch(appliedNightProvider);
    final mode = !autoNight
        ? themeMode
        : (isNight ? ThemeMode.dark : ThemeMode.light);

    final effectiveBrightness = resolveBrightness(
      mode: themeMode,
      platform: MediaQuery.platformBrightnessOf(context),
      auto: autoNight,
      isNight: isNight,
      design: design,
    );

    AppColors.brightness = effectiveBrightness;
    AppColors.colorTheme = colorTheme;
    AppColors.design = design;

    final materialApp = MaterialApp.router(
      key: ValueKey(
        appThemeKey(mode, effectiveBrightness, colorTheme, design),
      ), // Rebuild widget tree when theme changes
      title: 'Herculex',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(
        Brightness.light,
        colorTheme,
        design,
        drawings,
      ),
      darkTheme: AppTheme.buildTheme(
        Brightness.dark,
        colorTheme,
        design,
        drawings,
      ),
      themeMode: mode,
      routerConfig: router,
      builder: (context, child) {
        final app = Container(
          decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
          // Pushed screens on a wide browser window show the main navigation
          // rail too; the tab state and router live here, not in the
          // design system.
          child: Consumer(
            // The rail needs to know which of its tools the open screen
            // belongs to, and the navigator below cannot tell it.
            builder: (context, ref, content) => RouterLocationBuilder(
              router: router,
              builder: (context, location) => HxShellNavigationScope(
                enabled: _caps.isWeb,
                currentIndex: ref.watch(mainTabIndexProvider),
                onSelectTab: (i) {
                  ref.read(mainTabIndexProvider.notifier).state = i;
                  router.go(AppRoutes.app);
                },
                tools: railTools,
                currentTool: railToolIndexFor(location),
                onSelectTool: (tool) => openRailTool(router, tool),
                leading: Image.asset(
                  'assets/images/app_icon_foreground.png',
                  width: 40,
                  color: context.hx.primary,
                  semanticLabel: 'Herculex',
                ),
                child: DesktopAppShell(
                  location: location,
                  currentIndex: ref.watch(mainTabIndexProvider),
                  onSelectTab: (i) {
                    ref.read(mainTabIndexProvider.notifier).state = i;
                    router.go(AppRoutes.app);
                  },
                  tools: railTools,
                  currentTool: railToolIndexFor(location),
                  onSelectTool: (tool) => openRailTool(router, tool),
                  leading: Image.asset(
                    'assets/images/app_icon_foreground.png',
                    width: 40,
                    color: context.hx.primary,
                    semanticLabel: 'Herculex',
                  ),
                  child: content!,
                ),
              ),
            ),
            child: InAppNotificationHost(
              child: AuthLinkFailureListener(
                child: AuthPasswordRecoveryListener(
                  child: OrphanedKeyboardGuard(
                    enabled: _caps.isIOS,
                    child: KeyboardDismisser(
                      // iOS number pads have no return key.
                      showDoneBar: _caps.isIOS,
                      child: ClockFormatScope(
                        child: WatchDiscardQuestionHost(
                          navigatorKey: rootNavigatorKey,
                          child: child ?? const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        return ThemedSystemBars(
          child: HxMotionScope(calm: calmMotion, child: app),
        );
      },
    );
    return NightFade(auto: autoNight, calm: calmMotion, child: materialApp);
  }
}
