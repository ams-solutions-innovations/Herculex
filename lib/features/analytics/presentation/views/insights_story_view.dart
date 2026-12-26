import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/brief_models.dart';
import 'package:herculex/features/analytics/presentation/widgets/brief_action_button.dart';

/// Today's subject in a few cards: what's going on, why, what it means and
/// what to do.
class InsightsStoryView extends ConsumerStatefulWidget {
  const InsightsStoryView({super.key});

  @override
  ConsumerState<InsightsStoryView> createState() => _InsightsStoryViewState();
}

class _InsightsStoryViewState extends ConsumerState<InsightsStoryView> {
  int _index = 0;

  /// +1 going forward, -1 going back: the card slides that way.
  int _direction = 1;

  void _go(int index, int count) {
    if (index < 0 || index >= count || index == _index) return;
    setState(() {
      _direction = index > _index ? 1 : -1;
      _index = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final brief = ref.watch(dailyBriefProvider).valueOrNull;
    final story = brief?.story ?? const <StoryCard>[];
    if (brief == null || story.isEmpty) {
      final loading = ref.watch(dailyBriefProvider).isLoading;
      return HxScreenShell(
        title: "Today's story",
        children: [
          if (loading)
            const Center(child: CircularProgressIndicator())
          else
            const Text('Nothing to tell today.'),
        ],
      );
    }

    final hx = context.hx;
    final count = story.length;
    final index = _index.clamp(0, count - 1);
    final last = index == count - 1;
    final open = [
      for (final call in brief.calls)
        if (!call.done) call,
    ];
    final still = HxMotion.isReduced(context);

    return HxScreenShell(
      title: "Today's story",
      // The end has one way on. Earlier cards are still a swipe back.
      pinnedBottom: last
          ? SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => context.canPop()
                    ? context.pop()
                    : context.go(AppRoutes.insights),
                child: const Text('Done'),
              ),
            )
          : Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: index == 0 ? null : () => _go(index - 1, count),
                    child: const Text('Back'),
                  ),
                ),
                const SizedBox(width: HxSpace.x3),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _go(index + 1, count),
                    child: const Text('Next'),
                  ),
                ),
              ],
            ),
      children: [
        Semantics(
          label: 'Card ${index + 1} of $count',
          child: Row(
            children: [
              for (var i = 0; i < count; i++) ...[
                if (i > 0) const SizedBox(width: HxSpace.x1),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= index ? hx.primary : hx.outlineVariant,
                      borderRadius: BorderRadius.circular(HxRadius.pill),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: HxSpace.x2),
        Text(
          '${index + 1} / $count',
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: hx.secondary),
        ),
        const SizedBox(height: HxSpace.x3),
        GestureDetector(
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity == 0) return;
            _go(index + (velocity < 0 ? 1 : -1), count);
          },
          child: AnimatedSwitcher(
            duration: still ? Duration.zero : HxMotion.fast,
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(index);
              final from = (incoming ? _direction : -_direction) * 0.15;
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: Offset(from, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: _Card(key: ValueKey(index), card: story[index]),
          ),
        ),
        if (last)
          for (final call in open) ...[
            const SizedBox(height: HxSpace.x3),
            BriefActionButton(action: call.action),
          ],
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.card});

  final StoryCard card;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: hx.secondary);

    return HxCard(
      padding: const EdgeInsets.all(HxSpace.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            card.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          for (final text in card.text) ...[
            const SizedBox(height: HxSpace.x3),
            Text(text, style: theme.textTheme.bodyLarge),
          ],
          for (final row in card.rows) ...[
            const SizedBox(height: HxSpace.x3),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: Text(row.label, style: muted)),
                const SizedBox(width: HxSpace.x3),
                Expanded(
                  flex: 3,
                  child: Text(
                    row.value,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ],
          for (final bar in card.bars) ...[
            const SizedBox(height: HxSpace.x3),
            Row(
              children: [
                Expanded(child: Text(bar.label, style: muted)),
                Text('${bar.percent}%', style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: HxSpace.x1),
            LinearProgressIndicator(
              value: bar.percent / 100,
              color: hx.domainTraining,
              backgroundColor: hx.outlineVariant.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(HxRadius.pill),
              minHeight: 6,
            ),
          ],
          if (card.note case final note?) ...[
            const SizedBox(height: HxSpace.x4),
            Text(
              note,
              style: theme.textTheme.bodySmall?.copyWith(color: hx.secondary),
            ),
          ],
        ],
      ),
    );
  }
}
