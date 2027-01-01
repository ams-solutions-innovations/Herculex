import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/core/platform/platform_capabilities.dart';
import 'package:herculex/design_system/components/hx_back_button.dart';
import 'package:herculex/design_system/components/hx_rail_frame.dart';
import 'package:herculex/design_system/motion/hx_grow_transition.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Page shell for pushed screens.
///
/// The header — a frosted back button, a frosted title pill and optional
/// actions — floats over the content and hides itself as you scroll down,
/// returning the moment you scroll up. That keeps the reading area clear
/// without ever stranding the user without a way back.
///
/// Replaces the hand-rolled headers each screen used to build, none of which
/// agreed on height, alignment or behavior.
class HxScreenShell extends StatefulWidget {
  const HxScreenShell({
    super.key,
    required this.title,
    this.titleIcon,
    this.children,
    this.slivers,
    this.actions = const [],
    this.pinnedBottom,
    this.dockedBottom,
    this.showBack = true,
    this.padding = const EdgeInsets.symmetric(horizontal: HxSpace.x5),
    this.maxContentWidth = HxBreakpoints.readingMax,
  }) : assert(
         children != null || slivers != null,
         'Provide either children or slivers',
       ),
       assert(
         pinnedBottom == null || dockedBottom == null,
         'Provide one bottom action',
       );

  final String title;

  /// Optional icon shown before the title in the header.
  final IconData? titleIcon;

  /// Simple body: a vertical list of widgets.
  final List<Widget>? children;

  /// Advanced body, for pages that need their own slivers.
  final List<Widget>? slivers;

  /// Rendered as frosted circle buttons opposite the title.
  final List<Widget> actions;

  /// Always-visible call to action anchored above the bottom inset — used by
  /// screens whose primary action must never require scrolling.
  final Widget? pinnedBottom;

  /// Always visible, with its own space below the scrollable content.
  final Widget? dockedBottom;

  final bool showBack;
  final EdgeInsets padding;

  /// Widest the content column grows in a wide browser window. Single-column
  /// screens keep the reading width; grids and overviews ask for more.
  final double maxContentWidth;

  @override
  State<HxScreenShell> createState() => _HxScreenShellState();

  /// The icon the header shows when [titleIcon] is not given: a dedicated
  /// one picked from the title's words, or null for none.
  @visibleForTesting
  static IconData? iconForTitle(String title) => _TitleIcons.forTitle(title);
}

class _HxScreenShellState extends State<HxScreenShell>
    with SingleTickerProviderStateMixin {
  static const double _headerHeight = 56;

  /// Scrolling must travel this far in one direction before the header
  /// reacts, so ballistic jitter and rubber-banding do not flicker it.
  static const double _threshold = 12;

  late final AnimationController _header = AnimationController(
    vsync: this,
    duration: HxMotion.base,
    value: 1,
  );

  double _accumulated = 0;
  bool _visible = true;
  bool _isAtTop = true;

  @override
  void dispose() {
    _header.dispose();
    super.dispose();
  }

  void _setVisible(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    visible ? _header.forward() : _header.reverse();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is! ScrollUpdateNotification) return false;

    final delta = notification.scrollDelta ?? 0;
    if (delta == 0) return false;

    final metrics = notification.metrics;
    final atTop = metrics.pixels <= metrics.minScrollExtent + 8;
    if (atTop != _isAtTop) {
      setState(() {
        _isAtTop = atTop;
      });
    }

    // Near the top the header is always shown, so a page shorter than the
    // viewport can never hide it.
    if (metrics.pixels <= metrics.minScrollExtent + 4) {
      _accumulated = 0;
      _setVisible(true);
      return false;
    }

    if (!_accumulated.isNegative == delta.isNegative) _accumulated = 0;
    _accumulated += delta;

    if (_accumulated > _threshold) {
      _setVisible(false);
    } else if (_accumulated < -_threshold) {
      _setVisible(true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleIcon =
        widget.titleIcon ?? HxScreenShell.iconForTitle(widget.title);
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Wide desktop browser windows: header and content keep to a readable
    // centred column instead of stretching edge to edge. The scrollable area
    // itself stays full width, so the wheel works anywhere on the page.
    final caps = PlatformCapabilities.current();
    final windowWidth = MediaQuery.sizeOf(context).width;
    // Wide web windows keep the main navigation on the left of pushed screens
    // too, so Settings or Dream Physique are not a dead end without a menu.
    final railLayout = HxRailFrame.layoutOf(context);
    final sideInset = caps.isWeb && !caps.isMobileBrowser
        ? math.max(
            0.0,
            (windowWidth - railLayout.inset - widget.maxContentWidth) / 2,
          )
        : 0.0;
    final leftInset = railLayout.inset + sideInset;
    final rightInset = sideInset;
    // Each header action occupies a 48 px button plus its 8 px gap.  The
    // title used to reserve a fixed 56 px on the right, which let it draw
    // underneath the first action whenever a screen had more than one.
    const headerActionSlotWidth = HxSpace.x10 + HxSpace.x4;
    // Keep the title centered against the standard back-button slot even on
    // screens that intentionally hide it.
    const titleLeftInset = headerActionSlotWidth;
    final titleRightInset = widget.actions.isEmpty
        ? headerActionSlotWidth
        : headerActionSlotWidth * widget.actions.length;

    // On a page that is growing out of a card, the blocks come in one after
    // another.
    var children = widget.children;
    if (children != null && HxGrowScope.maybeOf(context) != null) {
      var order = 0;
      children = [
        for (final child in children)
          child is SizedBox
              ? child
              : HxGrowIn(order: math.min(order++, 5), child: child),
      ];
    }
    final slivers =
        widget.slivers ??
        [SliverList(delegate: SliverChildListDelegate(children!))];

    return Scaffold(
      backgroundColor: Colors.transparent,
      bottomNavigationBar: widget.dockedBottom == null
          ? null
          : SafeArea(
              top: false,
              left: false,
              right: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  widget.padding.left + leftInset,
                  HxSpace.x2,
                  widget.padding.right + rightInset,
                  HxSpace.x4,
                ),
                child: widget.dockedBottom,
              ),
            ),
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.only(
                    top: topInset + _headerHeight + HxSpace.x2,
                    left: widget.padding.left + leftInset,
                    right: widget.padding.right + rightInset,
                    bottom:
                        (widget.dockedBottom == null ? bottomInset : 0) +
                        HxSpace.x8 +
                        // A pinned action sits on top of the scroll view.
                        // Reserve its full touch area plus breathing room so
                        // the last card can always scroll above it instead of
                        // being obscured by the CTA.
                        (widget.pinnedBottom == null ? 0 : 112),
                  ),
                  sliver: slivers.length == 1
                      ? slivers.first
                      : SliverMainAxisGroup(slivers: slivers),
                ),
              ],
            ),
          ),

          // Content scrolls on under the status bar; without this its text
          // runs into the clock and the battery.
          if (topInset > 0)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: topInset + HxSpace.x3,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  key: const ValueKey('hx-status-bar-scrim'),
                  opacity: _isAtTop ? 0 : 1,
                  duration: HxMotion.base,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, topInset / (topInset + HxSpace.x3), 1],
                        colors: [
                          context.hx.gradientTop,
                          context.hx.gradientTop.withValues(alpha: 0.92),
                          context.hx.gradientTop.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // Floating header.
          Positioned(
            top: topInset,
            // The header keeps the standard gutter even when the body runs
            // edge to edge (padding: zero), so the back button never moves.
            left: HxSpace.x5 + leftInset,
            right: HxSpace.x5 + rightInset,
            child: AnimatedBuilder(
              animation: _header,
              builder: (context, child) {
                final t = Curves.easeOut.transform(_header.value);
                return IgnorePointer(
                  ignoring: t < 0.05,
                  child: Opacity(opacity: t, child: child),
                );
              },
              child: SizedBox(
                height: _headerHeight,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Centered title: visible ONLY when at the top
                    Positioned.fill(
                      child: AnimatedOpacity(
                        opacity: _isAtTop ? 1.0 : 0.0,
                        duration: HxMotion.base,
                        curve: Curves.easeInOut,
                        child: IgnorePointer(
                          ignoring: !_isAtTop,
                          child: Center(
                            child: Padding(
                              padding: EdgeInsets.only(
                                left: titleLeftInset,
                                right: titleRightInset,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (titleIcon != null) ...[
                                    Icon(
                                      titleIcon,
                                      size: 20,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: HxSpace.x2),
                                  ],
                                  Flexible(
                                    child: _ShellTitle(
                                      text: widget.title,
                                      style:
                                          (theme.textTheme.titleMedium ??
                                                  const TextStyle())
                                              .copyWith(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 18,
                                              ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Back button on the left
                    if (widget.showBack)
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: HxBackButton(),
                      ),
                    // Actions on the right: visible ONLY when at the top
                    if (widget.actions.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: AnimatedOpacity(
                          opacity: _isAtTop ? 1.0 : 0.0,
                          duration: HxMotion.base,
                          curve: Curves.easeInOut,
                          child: IgnorePointer(
                            ignoring: !_isAtTop,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final action in widget.actions) ...[
                                  action,
                                  const SizedBox(width: HxSpace.x2),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          if (widget.pinnedBottom != null)
            Positioned(
              left: widget.padding.left + leftInset,
              right: widget.padding.right + rightInset,
              bottom: bottomInset + HxSpace.x4,
              child: widget.pinnedBottom!,
            ),

          if (railLayout.shown) HxRailFrame.rail(context, railLayout),
        ],
      ),
    );
  }
}

/// Dedicated header icons for screens that pass no [HxScreenShell.titleIcon].
abstract final class _TitleIcons {
  /// A dedicated icon for [title], or null — no icon at all — when nothing
  /// fits. There used to be a generic four-squares fallback, which read as a
  /// placeholder on every screen it landed on.
  static IconData? forTitle(String title) {
    final value = title.trim().toLowerCase();
    if (value.isEmpty) return null;
    // A title that already leads with an emoji (template folders) needs no
    // second symbol.
    final first = value.runes.first;
    final startsWithLetter =
        (first >= 0x30 && first <= 0x39) || (first >= 0x61 && first <= 0x7a);
    if (!startsWithLetter) return null;

    // Matches at the start of a word, so "fast" finds "Fasting" but not
    // "Breakfast", and "cycle" finds "Cycle" but not "Recycle".
    bool has(String word) => RegExp('\\b$word').hasMatch(value);

    if (has('personal record') || has('prs?\\b')) {
      return Icons.emoji_events_outlined;
    }
    if (has('fast')) return Icons.timer_outlined;
    if (has('sleep')) return Icons.bedtime_outlined;
    if (has('step')) return Icons.directions_walk_rounded;
    if (has('cycle')) return Icons.water_drop_outlined;
    if (has('carb')) return Icons.bakery_dining_outlined;
    if (has('supplement')) return Icons.medication_outlined;
    if (has('measurement')) return Icons.straighten_rounded;
    if (has('bodyweight') || has('weight')) {
      return Icons.monitor_weight_outlined;
    }
    if (has('cns')) return Icons.bolt_rounded;
    if (has('volume')) return Icons.bar_chart_rounded;
    if (has('insight') || has('trend') || has('calibration')) {
      return Icons.insights_rounded;
    }
    if (has('week') || has('report')) return Icons.summarize_outlined;
    if (has('level')) return Icons.military_tech_outlined;
    if (has('buddy') || has('friend')) return Icons.group_rounded;
    if (has('gym')) return Icons.location_on_outlined;
    if (has('error')) return Icons.bug_report_outlined;
    if (has('recovery')) return Icons.battery_charging_full_rounded;
    if (has('health') || has('sync')) return Icons.favorite_border_rounded;
    if (has('physique') || has('roadmap')) return Icons.auto_awesome;
    if (has('lab') || has('finding')) return Icons.science_outlined;
    if (has('recipe')) return Icons.menu_book_rounded;
    if (has('meal')) return Icons.restaurant_rounded;
    if (has('nutrient')) return Icons.eco_outlined;
    if (has('calorie') || has('macro')) return Icons.pie_chart_outline_rounded;
    if (has('goal')) return Icons.flag_outlined;
    if (has('target')) return Icons.track_changes_rounded;
    if (has('calendar') || has('schedule')) {
      return Icons.calendar_month_rounded;
    }
    if (has('food') || has('nutrition')) return Icons.restaurant_menu_rounded;
    if (has('rotation')) return Icons.autorenew_rounded;
    if (has('circuit')) return Icons.loop_rounded;
    if (has('template')) return Icons.list_alt_rounded;
    if (has('technique')) return Icons.menu_book_rounded;
    if (has('program') || has('block') || has('plan')) {
      return Icons.event_note_rounded;
    }
    if (has('exercise') || has('workout')) return Icons.fitness_center_rounded;
    if (has('notification')) return Icons.notifications_rounded;
    if (has('account') || has('profile')) return Icons.person_outline_rounded;
    if (has('setting') || has('preference')) return Icons.settings_outlined;
    return null;
  }
}

/// The header title: one line at full size, or — when that would cut a long
/// name such as a program's — two slightly smaller lines.
class _ShellTitle extends StatelessWidget {
  const _ShellTitle({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final fits = !painter.didExceedMaxLines;
        painter.dispose();
        return Text(
          text,
          maxLines: fits ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: fits
              ? style
              : style.copyWith(
                  fontSize: (style.fontSize ?? 18) - 3,
                  height: 1.15,
                ),
        );
      },
    );
  }
}
