part of '../sleep_tracking_view.dart';

/// The name over each part of the page.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: HxSpace.x3),
    child: Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    ),
  );
}

/// Steps through nights; Tonight is the last stop.
class _DateNavigator extends StatelessWidget {
  const _DateNavigator({
    required this.date,
    required this.isToday,
    required this.tonightFirst,
    required this.onPrevious,
    required this.onNext,
    required this.onOpenCalendar,
  });

  final DateTime date;
  final bool isToday;
  final bool tonightFirst;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;

  /// Opens the month calendar.
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    // Inside the sage date block the bar draws no surface of its own.
    final bare = context.hxLook.tintedCards;
    return Container(
      padding: bare
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: bare
          ? null
          : BoxDecoration(
              color: hx.surfaceContainerLowest,
              borderRadius: HxRadius.lgAll,
              border: Border.all(
                color: hx.outlineVariant.withValues(alpha: 0.25),
              ),
            ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            visualDensity: VisualDensity.compact,
            tooltip: tonightFirst ? 'Last night' : 'Previous night',
            onPressed: onPrevious,
          ),
          Expanded(
            child: InkWell(
              key: const ValueKey('sleep-open-calendar'),
              onTap: onOpenCalendar,
              borderRadius: HxRadius.lgAll,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: AnimatedSwitcher(
                        duration: HxMotion.scaled(context, HxMotion.base),
                        child: Text(
                          isToday
                              ? sleepNightHeader(date, tonight: tonightFirst)
                              : DateFormat('EEEE, MMM d').format(date),
                          key: ValueKey((date, isToday, tonightFirst)),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(width: HxSpace.x2),
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 18,
                      color: hx.onSurfaceVariant,
                      semanticLabel: 'Open sleep calendar',
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            visualDensity: VisualDensity.compact,
            tooltip: isToday ? 'Tonight' : 'Next night',
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

/// The date bar and the week on one card.
class _DateBlock extends StatelessWidget {
  const _DateBlock({required this.navigator, required this.week});

  final Widget navigator;
  final Widget week;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Container(
      key: const ValueKey('sleep-date-block'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: hx.isDark ? hx.surfaceVariant : hx.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(context.hxLook.cardRadius),
      ),
      child: Column(
        children: [
          navigator,
          const SizedBox(height: HxSpace.x2),
          week,
        ],
      ),
    );
  }
}

class _HistoryPill extends StatelessWidget {
  const _HistoryPill({required this.date, required this.onToday});

  final DateTime date;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) => Material(
    color: context.hx.surfaceContainerLowest,
    elevation: 6,
    shape: StadiumBorder(side: BorderSide(color: context.hx.outlineVariant)),
    child: Padding(
      padding: const EdgeInsets.only(left: HxSpace.x4, right: HxSpace.x1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              DateFormat('EEE, MMM d, y').format(date),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          const SizedBox(width: HxSpace.x2),
          TextButton.icon(
            onPressed: onToday,
            icon: const Icon(Icons.today_rounded, size: 18),
            label: const Text('Today'),
          ),
        ],
      ),
    ),
  );
}

/// Cross-fade the opening heading and card. The alarm stays in the keyed
/// list below them so swapping sections cannot replace a draft alarm.
class _SectionSwitch extends StatelessWidget {
  const _SectionSwitch({required this.section, required this.child});

  final SleepCardGroup section;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (HxMotion.isReduced(context)) return child;
    return AnimatedSwitcher(
      duration: HxMotion.slow,
      switchInCurve: HxMotion.emphasized,
      switchOutCurve: HxMotion.standard,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        fit: StackFit.passthrough,
        children: [
          for (final outgoing in previous)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(child: ExcludeSemantics(child: outgoing)),
            ),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) {
        final from = child.key == const ValueKey(SleepCardGroup.tonight)
            ? 0.1
            : -0.1;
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
      child: KeyedSubtree(key: ValueKey(section), child: child),
    );
  }
}

/// A card that slides in when the day changes.
class _DaySlide extends StatelessWidget {
  const _DaySlide({
    super.key,
    required this.animation,
    required this.from,
    required this.child,
  });

  /// How far to the side the cards start, as a share of their width.
  static const _reach = 0.35;

  final Animation<double> animation;
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final t = HxMotion.emphasized.transform(animation.value);
      return FractionalTranslation(
        translation: Offset(from * _reach * (1 - t), 0),
        child: Opacity(opacity: t, child: child),
      );
    },
    child: child,
  );
}
