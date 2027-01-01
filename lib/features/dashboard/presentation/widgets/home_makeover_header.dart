import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/coach/application/coach_providers.dart';
import 'package:herculex/features/coach/domain/coach_item.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_look.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_records_shown.dart';
import 'package:herculex/features/coach/presentation/widgets/coach_why.dart';
import 'package:herculex/features/dashboard/application/home_greeting_providers.dart';
import 'package:herculex/features/dashboard/application/home_today_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_focus_card.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_greeting_card.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_today_tiles.dart';
import 'package:herculex/features/shell/main_scaffold.dart';

/// The page a target opens, or null when it is a main tab instead.
String? homeGreetingRoute(HomeGreetingTarget target) => switch (target) {
  HomeGreetingTarget.recovery => AppRoutes.recovery,
  HomeGreetingTarget.sleep => AppRoutes.sleep,
  HomeGreetingTarget.steps => AppRoutes.steps,
  HomeGreetingTarget.workouts || HomeGreetingTarget.nutrition => null,
};

/// The main tab a target switches to, or null when it opens a page.
MainTab? homeGreetingTab(HomeGreetingTarget target) => switch (target) {
  HomeGreetingTarget.workouts => MainTab.train,
  HomeGreetingTarget.nutrition => MainTab.food,
  _ => null,
};

void goToHomeTarget(BuildContext context, HomeGreetingTarget target) {
  final route = homeGreetingRoute(target);
  if (route != null) {
    context.push(route);
    return;
  }
  final tab = homeGreetingTab(target);
  if (tab != null) {
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(mainTabIndexProvider.notifier).state = tab.index;
  }
}

/// One priority followed by the daily metrics on Simplified Home.
class HomeMakeoverHeader extends ConsumerWidget {
  const HomeMakeoverHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void go(HomeGreetingTarget t) => goToHomeTarget(context, t);
    final day = ref.watch(coachDayProvider).valueOrNull;
    final item = day?.homeFocus;
    final workout = ref.watch(homePendingWorkoutProvider);

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        children: [
          if (workout != null &&
              (workout.isInProgress ||
                  item == null ||
                  item.action == null ||
                  item.done))
            HomeFocusCard(
              label: workout.isInProgress
                  ? 'Workout in progress'
                  : "Today's workout",
              title: workout.title,
              description: [
                if (workout.schedule.startTimeMinutes case final minutes?)
                  formatMinuteOfDay(context, minutes),
                if (workout.exerciseCount > 0)
                  '${workout.exerciseCount} ${workout.exerciseCount == 1 ? 'exercise' : 'exercises'}',
              ].join(' · '),
              accent: context.hx.domainTraining,
              icon: Icons.fitness_center_rounded,
              doodle: HxDoodleId.squatDay,
              actions: FilledButton.icon(
                onPressed: () => context.push(
                  AppPaths.plannedWorkoutPreview(workout.schedule.id),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Open workout'),
              ),
            )
          else if (item != null)
            CoachRecordsShown(
              homeFocus: true,
              child: _CoachFocus(
                item: item,
                hasStory:
                    day?.subject?.hasStory == true &&
                    day?.subject?.domain == item.domain,
              ),
            )
          else
            HomeGreetingCard(
              greeting: ref.watch(homeGreetingProvider),
              onAction: go,
              showGreeting: false,
            ),
          const SizedBox(height: 16),
          HomeTodayTiles(tiles: ref.watch(homeTilesProvider), onTap: go),
        ],
      ),
    );
  }
}

class _CoachFocus extends StatelessWidget {
  const _CoachFocus({required this.item, required this.hasStory});

  final CoachItem item;
  final bool hasStory;

  @override
  Widget build(BuildContext context) {
    final (label, accent) = coachLook(context, item);
    final (icon, doodle) = switch (item.domain) {
      CoachDomain.sleep => (Icons.bedtime_outlined, HxDoodleId.moon),
      CoachDomain.food => (Icons.restaurant_outlined, HxDoodleId.meals),
      CoachDomain.training => (
        Icons.fitness_center_rounded,
        HxDoodleId.squatDay,
      ),
      CoachDomain.body => (Icons.monitor_weight_outlined, HxDoodleId.steps),
      CoachDomain.labs => (Icons.science_outlined, HxDoodleId.notebook),
    };
    void openStory() => context.push(AppRoutes.insightsStory);

    return HomeFocusCard(
      label: label,
      title: item.headline,
      description: item.body,
      accent: accent,
      icon: icon,
      doodle: doodle,
      actions: item.action != null && !item.done
          ? CoachCardFoot(
              key: ValueKey(item.id),
              item: item,
              detailColor: context.hxLook.outlinedCards
                  ? context.hx.onSurface
                  // fixed-colour: text on the focus card's dark ground
                  : Colors.white,
              onWhy: hasStory ? openStory : null,
            )
          : FilledButton.icon(
              onPressed: hasStory
                  ? openStory
                  : () => context.push(AppRoutes.insights),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text(hasStory ? "Read today's story" : 'Open Insights'),
            ),
    );
  }
}
