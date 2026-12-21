import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/features/dashboard/application/home_greeting_providers.dart';
import 'package:herculex/features/dashboard/application/home_today_providers.dart';
import 'package:herculex/features/dashboard/domain/home_greeting.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_greeting_card.dart';
import 'package:herculex/features/dashboard/presentation/widgets/home_today_tiles.dart';
import 'package:herculex/features/shell/main_scaffold.dart';
import 'package:herculex/features/shell/main_tab.dart';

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

/// What Sage Home opens with: the morning card, then the four Today tiles.
class HomeMakeoverHeader extends ConsumerWidget {
  const HomeMakeoverHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void go(HomeGreetingTarget t) => goToHomeTarget(context, t);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        children: [
          HomeGreetingCard(
            greeting: ref.watch(homeGreetingProvider),
            onAction: go,
          ),
          const SizedBox(height: 16),
          HomeTodayTiles(tiles: ref.watch(homeTilesProvider), onTap: go),
        ],
      ),
    );
  }
}
