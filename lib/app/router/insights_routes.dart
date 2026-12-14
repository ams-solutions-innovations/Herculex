import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/rail_tool_page.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/components/hx_rail_frame.dart';
import 'package:herculex/features/analytics/presentation/views/insights_story_view.dart';
import 'package:herculex/features/analytics/presentation/views/insights_trends_view.dart';
import 'package:herculex/features/analytics/presentation/views/insights_view.dart';

/// Insights and the two pages one tap from it.
List<RouteBase> insightsRoutes(PlatformCapabilities caps) => [
  GoRoute(
    path: AppRoutes.insights,
    pageBuilder: (context, state) =>
        railToolPage(caps, state, const InsightsView()),
  ),
  GoRoute(
    path: AppRoutes.insightsStory,
    builder: (_, _) => const HxRailFrame(child: InsightsStoryView()),
  ),
  GoRoute(
    path: AppRoutes.insightsTrends,
    builder: (_, state) => HxRailFrame(
      child: InsightsTrendsView(trendKey: state.uri.queryParameters['trend']),
    ),
  ),
];
