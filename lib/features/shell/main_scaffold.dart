import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/components/hx_nav_bar.dart';
import 'package:herculex/design_system/components/keyboard_obstruction_scope.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/application/dashboard_providers.dart';
import 'package:herculex/features/dashboard/presentation/dashboard_view.dart';
import 'package:herculex/features/measurements/presentation/body_fat_ai_dialog.dart';
import 'package:herculex/features/nutrition/domain/meal.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/rambler_food_dialog.dart';
import 'package:herculex/features/nutrition/presentation/dialogs/label_capture_dialog.dart';
import 'package:herculex/features/nutrition/presentation/views/nutrition_view.dart';
import 'package:herculex/features/physique/application/physique_capture_providers.dart';
import 'package:herculex/features/physique/application/physique_providers.dart';
import 'package:herculex/features/physique/data/physique_legacy_migrator.dart';
import 'package:herculex/features/profile/presentation/profile_view.dart';
import 'package:herculex/features/shell/main_tab.dart';
import 'package:herculex/features/shell/quick_add_menu.dart';
import 'package:herculex/features/shell/sleep_tab_view.dart';
import 'package:herculex/features/workouts/application/rest_timer_controller.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/presentation/dialogs/exercise_ai_scan_dialog.dart';
import 'package:herculex/features/workouts/presentation/views/workouts_view.dart';
import 'package:herculex/features/workouts/presentation/widgets/live_workout_banner.dart';
import 'package:herculex/services/ai/pending_ai_scan_service.dart';
import 'package:herculex/services/platform/app_shortcuts_service.dart';
import 'package:image_picker/image_picker.dart';

export 'package:herculex/features/shell/main_tab.dart';

/// The five-tab home shell. Bottom-nav index drives which feature view
/// shows; the nav bar's central "+" opens the quick-add menu instead of
/// selecting a tab. Programs lives inside the Workouts tab as a top segment
/// (see workouts_view.dart) rather than as another destination — contextual
/// navigation belongs at the top of a section, not in a second bottom bar.
class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

final mainTabIndexProvider = StateProvider<int>((ref) => 0);

/// Bumped when the user taps the tab they are already on. A tab that scrolls
/// with its own controller listens and goes back to its top.
final mainTabReselectProvider = StateProvider<int>((ref) => 0);

class _MainScaffoldState extends ConsumerState<MainScaffold>
    with WidgetsBindingObserver {
  static const _tabs = <Widget>[
    DashboardView(),
    NutritionView(),
    SleepTabView(),
    WorkoutsView(),
    ProfileView(),
  ];

  late final PageController _pageController;

  /// The page view's fractional position, for the nav bar's lens to ride.
  late final ValueNotifier<double> _pagePosition;
  final _quickAddMenuKey = GlobalKey<QuickAddMenuState>();
  bool _quickAddOpen = false;
  bool _migrationNoticeShown = false;

  /// Whether the last build used the wide-window side rail.
  bool _railShown = false;

  /// Widest each tab's content grows beside the rail: the dashboard grid and
  /// the programs overview can use the room; the diary and the profile read
  /// best as a column.
  static const _railTabMaxWidths = <double>[
    HxBreakpoints.wideMax,
    HxBreakpoints.wideMax,
    // The Sleep screen holds itself to a reading column.
    HxBreakpoints.wideMax,
    // The workout tab hosts the programs calendar and its "coming up" panel;
    // history, templates and the live workout hold themselves to a column.
    HxBreakpoints.wideMax,
    // Profile desktop dashboard scales to wideMax for a 2-column layout.
    HxBreakpoints.wideMax,
  ];

  /// Keyboard inset seen by the previous [didChangeMetrics] call.
  double _lastBottomInset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initialTab = ref.read(mainTabIndexProvider);
    _pageController = PageController(initialPage: initialTab);
    _pagePosition = ValueNotifier(initialTab.toDouble());
    _pageController.addListener(_onPageScrolled);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(appShortcutsServiceProvider).initialize(context, ref);
        _checkLostImageData();
      }
    });
  }

  Future<void> _checkLostImageData() async {
    try {
      if (!ref.read(platformCapabilitiesProvider).isAndroid) return;
      final response = await ImagePicker().retrieveLostData();
      if (response.isEmpty || response.file == null) return;
      final file = File(response.file!.path);
      if (!mounted) return;

      final pendingService = ref.read(pendingAiScanServiceProvider);
      final pendingContext = pendingService.getPendingContext();
      await pendingService.clearPendingContext();

      final type =
          pendingContext?.type ??
          switch (MainTab.values[ref.read(mainTabIndexProvider)]) {
            MainTab.train => AiScanContextType.exercise,
            MainTab.you => AiScanContextType.bodyFat,
            MainTab.home ||
            MainTab.food ||
            MainTab.sleep => AiScanContextType.food,
          };

      if (!mounted) return;

      switch (type) {
        case AiScanContextType.food:
          final mealKey = pendingContext?.mealKey ?? 'snack';
          final date = pendingContext?.dateIso != null
              ? DateTime.tryParse(pendingContext!.dateIso!) ?? DateTime.now()
              : DateTime.now();
          final dateOnly = DateTime(date.year, date.month, date.day);
          if (!mounted) return;
          await RamblerFoodDialog.show(
            context,
            initialPhotos: [file],
            initialMealKey: mealKey,
            date: dateOnly,
          );
          break;

        case AiScanContextType.nutritionLabel:
          final mealKey = pendingContext?.mealKey ?? 'snack';
          final date = pendingContext?.dateIso != null
              ? DateTime.tryParse(pendingContext!.dateIso!) ?? DateTime.now()
              : DateTime.now();
          final dateOnly = DateTime(date.year, date.month, date.day);
          if (!mounted) return;
          await LabelCaptureDialog.show(
            context,
            imageFile: file,
            meal: Meal.fromName(mealKey),
            mealKey: mealKey,
            date: dateOnly,
          );
          break;

        case AiScanContextType.exercise:
          if (!mounted) return;
          await ExerciseAiScanDialog.show(
            context,
            initialImage: XFile(file.path),
          );
          break;

        case AiScanContextType.bodyFat:
          if (!mounted) return;
          await BodyFatAiDialog.show(context, initialImage: file);
          break;

        case AiScanContextType.dreamPhysique:
          ref.read(mainTabIndexProvider.notifier).state = MainTab.you.index;
          if (mounted) {
            context.push(AppRoutes.dreamPhysique);
          }
          break;

        case AiScanContextType.workoutPhoto:
          final sessionId = pendingContext?.extra?['sessionId'] as int?;
          if (sessionId != null) {
            await ref
                .read(workoutsRepositoryProvider)
                .updateSessionPhoto(sessionId, file.path);
            ref.invalidate(sessionSummaryProvider(sessionId));
            ref.invalidate(workoutSessionProvider(sessionId));
          }
          break;

        case AiScanContextType.physiqueCheckin:
          final resumed = pendingContext == null
              ? null
              : ResumedCapture.fromPending(pendingContext, file.path);
          if (resumed != null && mounted) {
            ref.read(physiqueResumedCaptureProvider.notifier).state = resumed;
            context.push(
              AppPaths.dreamPhysiqueProgress(goalId: resumed.goalId),
            );
          }
          break;
      }
    } catch (e) {
      debugPrint('Error recovering lost image data: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController
      ..removeListener(_onPageScrolled)
      ..dispose();
    _pagePosition.dispose();
    super.dispose();
  }

  void _onPageScrolled() {
    if (!_pageController.hasClients) return;
    final page = _pageController.page;
    if (page != null) _pagePosition.value = page;
  }

  @override
  void didChangeMetrics() {
    // ActiveWorkoutView sits below Scaffold, which deliberately removes its
    // bottom MediaQuery inset while resizing. Rebuild this shell from the
    // platform view metrics instead so its navigation reliably follows the
    // physical keyboard both opening and closing.
    if (!mounted) return;
    final bottomInset = View.of(context).viewInsets.bottom;
    // Same rule as ActiveWorkoutView: only an inset that drops from >0 to 0
    // is the keyboard closing. A zero inset right after a field is tapped is
    // the keyboard not having opened yet.
    final keyboardJustClosed = _lastBottomInset > 0 && bottomInset == 0;
    _lastBottomInset = bottomInset;
    if (keyboardJustClosed && ref.read(workoutInputFocusedProvider)) {
      ref.read(workoutInputFocusedProvider.notifier).state = false;
      FocusManager.instance.primaryFocus?.unfocus();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appShortcutsControllerProvider);
    ref.listen<AsyncValue<LegacyMigrationResult?>>(
      physiqueLegacyMigrationProvider,
      (prev, next) {
        if (_migrationNoticeShown) return;
        final message = LegacyMigrationNotice.messageFor(next.valueOrNull);
        if (message == null) return;
        _migrationNoticeShown = true;
        AppNotice.show(context, message, kind: AppNoticeKind.info);
      },
    );
    final index = ref.watch(mainTabIndexProvider);
    final hasActiveSession =
        ref.watch(activeSessionProvider).asData?.value != null;
    final dashboardEditMode = ref.watch(dashboardEditModeProvider);
    final onTrain = index == MainTab.train.index;
    final showBanner = hasActiveSession && !onTrain;
    final bannerAtTop = ref.watch(liveWorkoutBannerAtTopProvider);
    // Keep the active-workout controls clear while logging a value with the
    // on-screen keyboard. The workout view handles its own floating actions;
    // this covers the app-wide navigation bar rendered by this shell.
    final workoutInputFocused = ref.watch(workoutInputFocusedProvider);
    final isDynamicRestVisible = ref.watch(
      isDynamicRestTimerOverlayVisibleProvider,
    );
    final hideWorkoutChrome =
        onTrain &&
        hasActiveSession &&
        (View.of(context).viewInsets.bottom > 0 ||
            workoutInputFocused ||
            isDynamicRestVisible);

    ref.listen<int>(mainTabIndexProvider, (prev, next) {
      if (prev != next && ref.read(workoutInputFocusedProvider)) {
        ref.read(workoutInputFocusedProvider.notifier).state = false;
        FocusManager.instance.primaryFocus?.unfocus();
      }
      if (!_pageController.hasClients) return;
      final current = _pageController.page?.round() ?? 0;
      if (current == next) return;
      // Jumping more than 1 tab: use jumpToPage to avoid animating through
      // intermediate pages (which causes visible jitter as intermediate screens
      // render). The nav-bar indicator animates independently via AnimatedPositioned.
      if ((next - current).abs() > 1) {
        _pageController.jumpToPage(next);
      } else {
        _pageController.animateToPage(
          next,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    });

    final caps = ref.watch(platformCapabilitiesProvider);
    final windowWidth = MediaQuery.sizeOf(context).width;
    if (caps.isWeb && windowWidth >= HxBreakpoints.rail) {
      _railShown = true;
      return _buildWithRail(
        context,
        index: index,
        showBanner: showBanner,
        bannerAtTop: bannerAtTop,
      );
    }
    if (_railShown) {
      // The window just narrowed past the rail breakpoint: the PageView is
      // rebuilt at its controller's initial page, not the current tab.
      _railShown = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pageController.hasClients) {
          _pageController.jumpToPage(ref.read(mainTabIndexProvider));
        }
      });
    }

    return Scaffold(
      body: Stack(
        children: [
          PageView(
            controller: _pageController,
            // Editing the dashboard grid needs the horizontal drags for its
            // resize handle and reorder gestures — a swipeable PageView
            // would otherwise win those gestures and change tabs instead.
            physics: dashboardEditMode
                ? const NeverScrollableScrollPhysics()
                : null,
            onPageChanged: (i) =>
                ref.read(mainTabIndexProvider.notifier).state = i,
            children: _tabs,
          ),
          // LiveWorkoutBanner placed independently in the Stack to allow smooth alignment animation
          if (showBanner)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: 0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeInOutCubic,
                alignment: bannerAtTop
                    ? Alignment.topCenter
                    : Alignment.bottomCenter,
                padding: EdgeInsets.only(
                  top: bannerAtTop
                      ? (MediaQuery.paddingOf(context).top + 8.0)
                      : 0.0,
                  bottom: bannerAtTop
                      ? 0.0
                      : (60.0 +
                            (MediaQuery.paddingOf(context).bottom > 0
                                ? MediaQuery.paddingOf(context).bottom + 8.0
                                : 16.0) +
                            8.0),
                ),
                child: LiveWorkoutBanner(
                  onResume: () =>
                      ref.read(mainTabIndexProvider.notifier).state =
                          MainTab.train.index,
                ),
              ),
            ),
          if (_quickAddOpen)
            QuickAddMenu(
              key: _quickAddMenuKey,
              onClose: () => setState(() => _quickAddOpen = false),
              onActionSelected: (action) {
                setState(() => _quickAddOpen = false);
                action(context, ref);
              },
            ),
          KeyboardObstructionScope(
            hidden: hideWorkoutChrome,
            hiddenOffset: 120,
            child: HxNavBar(
              currentIndex: index,
              pagePosition: _pagePosition,
              onTap: _onNavTap,
              quickAddOpen: _quickAddOpen,
              quietQuickAdd:
                  index == MainTab.home.index && context.hxLook.frostedCards,
              onQuickAddTap: _toggleQuickAdd,
            ),
          ),
        ],
      ),
    );
  }

  void _onNavTap(int index) {
    if (index != ref.read(mainTabIndexProvider)) {
      ref.read(mainTabIndexProvider.notifier).state = index;
      return;
    }
    // Tapping the tab you are on goes back to its top. The tabs scroll with
    // the route's primary controller, except the dashboard, which listens to
    // [mainTabReselectProvider].
    final primary = PrimaryScrollController.maybeOf(context);
    if (primary != null && primary.hasClients) {
      unawaited(
        primary.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    ref.read(mainTabReselectProvider.notifier).state++;
  }

  void _toggleQuickAdd() {
    if (_quickAddOpen) {
      // Same reverse animation as tapping the backdrop.
      _quickAddMenuKey.currentState?.close();
    } else {
      setState(() => _quickAddOpen = true);
    }
  }

  /// Wide browser windows: the same five tabs and quick-add plus the rest of
  /// the app as rail tools, with the navigation as a rail down the left
  /// instead of a bar across the bottom, and each tab's content held to a
  /// readable width. Tabs switch in place
  /// (no horizontal swipe, which means nothing with a mouse).
  Widget _buildWithRail(
    BuildContext context, {
    required int index,
    required bool showBanner,
    required bool bannerAtTop,
  }) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          IndexedStack(
            index: index,
            children: [
              for (var i = 0; i < _tabs.length; i++)
                HxContentWidth(maxWidth: _railTabMaxWidths[i], child: _tabs[i]),
            ],
          ),
          if (showBanner)
            Positioned(
              left: 0,
              right: HxSpace.x6,
              top: bannerAtTop ? HxSpace.x4 : null,
              bottom: bannerAtTop ? null : HxSpace.x6,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: HxBreakpoints.readingMax,
                  ),
                  child: LiveWorkoutBanner(
                    onResume: () =>
                        ref.read(mainTabIndexProvider.notifier).state =
                            MainTab.train.index,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
