import 'package:flutter/material.dart';
import 'package:herculex/core/notifications/in_app_notification_model.dart';
import 'package:herculex/design_system/components/hx_card.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/motion/hx_burst.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A personal record in a design that moves: the raised-arms drawing pops,
/// six dots fly once. It sits where the banner sits and never blocks the
/// workout underneath.
class PrMomentCard extends StatefulWidget {
  const PrMomentCard({super.key, required this.item, required this.onClose});

  final InAppNotificationItem item;
  final VoidCallback onClose;

  static const popWait = Duration(milliseconds: 120);
  static const pop = Duration(milliseconds: 640);
  static const popCurve = Cubic(0.34, 1.56, 0.64, 1);
  static const dotsWait = Duration(milliseconds: 160);
  static const dots = Duration(milliseconds: 620);

  @override
  State<PrMomentCard> createState() => _PrMomentCardState();
}

class _PrMomentCardState extends State<PrMomentCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _pop = AnimationController(
      vsync: this,
      duration: PrMomentCard.popWait + PrMomentCard.pop,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (HxMotion.isReduced(context)) {
      _pop.value = 1;
    } else {
      _pop.forward();
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = HxBlocks.of(
      context.hxLook.design,
      context.hx.brightness,
    ).heroText;
    final item = widget.item;
    final scale = Tween<double>(begin: 0.4, end: 1).animate(
      CurvedAnimation(
        parent: _pop,
        curve: Interval(
          PrMomentCard.popWait.inMicroseconds / _pop.duration!.inMicroseconds,
          1,
          curve: PrMomentCard.popCurve,
        ),
      ),
    );

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          HxSpace.x4,
          HxSpace.x2,
          HxSpace.x4,
          0,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: HxCard(
                fill: context.hxBlock(HxBlock.hero),
                padding: const EdgeInsets.all(HxSpace.x4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 88,
                      height: 88,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const HxBurst(
                            play: true,
                            wait: PrMomentCard.dotsWait,
                            length: PrMomentCard.dots,
                          ),
                          Center(
                            child: ScaleTransition(
                              scale: scale,
                              child: context.hxLook.showsDoodles
                                  ? const HxDoodle(
                                      HxDoodleId.newPr,
                                      size: 76,
                                      onBrightFill: true,
                                    )
                                  : Icon(
                                      Icons.emoji_events_rounded,
                                      size: 48,
                                      color: ink,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: HxSpace.x3),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: ink,
                            ),
                          ),
                          Wrap(
                            spacing: HxSpace.x2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                item.value,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: ink,
                                ),
                              ),
                              if (item.delta case final delta?)
                                Text(
                                  delta,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: ink,
                                  ),
                                ),
                            ],
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: ink,
                                // fixed-colour: white on the dark hero button
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 40),
                              ),
                              onPressed: widget.onClose,
                              child: const Text('Nice'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
