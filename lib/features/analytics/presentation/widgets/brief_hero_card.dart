import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';

/// The day's one subject, and the way into its story.
class BriefHeroCard extends StatelessWidget {
  const BriefHeroCard({super.key, required this.subject, required this.cards});

  final BriefSubject subject;

  /// How many story cards there are.
  final int cards;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final (name, color) = switch (subject.kind) {
      SubjectKind.recovery => ('Recovery', hx.domainTraining),
      SubjectKind.sleep => ('Sleep', hx.domainRecovery),
      SubjectKind.protein => ('Food', hx.domainNutrition),
      SubjectKind.win => ('Good news', hx.success),
    };

    return HxCard(
      accent: color,
      padding: const EdgeInsets.all(HxSpace.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "TODAY'S SUBJECT · ${name.toUpperCase()}",
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.hxTextOn(color),
              letterSpacing: 1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: HxSpace.x3),
          Text(
            subject.summary,
            style: theme.textTheme.bodyMedium?.copyWith(color: hx.secondary),
          ),
          const SizedBox(height: HxSpace.x2),
          Text(
            subject.headline,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.15,
            ),
          ),
          const SizedBox(height: HxSpace.x5),
          FilledButton(
            onPressed: () => context.push(AppRoutes.insightsStory),
            child: Text("Read today's story · $cards cards"),
          ),
        ],
      ),
    );
  }
}

/// What a brand-new account sees: what to log, and nothing made up.
class BriefStartCard extends StatelessWidget {
  const BriefStartCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nothing to tell you yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: HxSpace.x2),
          Text(
            'Log a meal, a night of sleep or a workout and this page starts '
            'telling you what to do with it.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: context.hx.secondary,
            ),
          ),
        ],
      ),
    );
  }
}
