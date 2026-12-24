import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// A figure that shows it is alive once per pose: a new pose cross-fades in,
/// grows the last bit, breathes twice and then holds still. With Calm motion or
/// reduced motion it only fades.
class HxLivingDoodle extends StatefulWidget {
  const HxLivingDoodle(
    this.id, {
    super.key,
    required this.size,
    this.semanticLabel,
    this.onBrightFill = false,
  });

  final HxDoodleId id;
  final double size;
  final String? semanticLabel;

  /// See [HxDoodle.onBrightFill].
  final bool onBrightFill;

  @override
  State<HxLivingDoodle> createState() => _HxLivingDoodleState();
}

class _HxLivingDoodleState extends State<HxLivingDoodle>
    with SingleTickerProviderStateMixin {
  static const _fadeMs = 500;
  static const _growMs = 600;
  static const _breathWaitMs = 450;
  static const _breathMs = 2400;
  static const _lifeMs = _breathWaitMs + _breathMs * 2;
  static const _stillFade = Duration(milliseconds: 200);

  late final AnimationController _life;

  /// The pose being faded away, if any.
  HxDoodleId? _from;
  bool? _still;

  @override
  void initState() {
    super.initState();
    _life = AnimationController(
      vsync: this,
      // The fade keeps its length when the system turns animations off.
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = HxMotion.isReduced(context);
    final before = _still;
    _still = still;
    if (before == null) {
      _arrive();
    } else if (before != still) {
      _life.value = 1;
    }
  }

  @override
  void didUpdateWidget(HxLivingDoodle old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    _from = old.id;
    _arrive();
  }

  void _arrive() {
    _life.duration = _still!
        ? _stillFade
        : const Duration(milliseconds: _lifeMs);
    _life.forward(from: 0);
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Widget _figure(HxDoodleId id, {String? label}) => HxDoodle(
    id,
    size: widget.size,
    semanticLabel: label,
    onBrightFill: widget.onBrightFill,
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _life,
    builder: (context, _) {
      final still = _still!;
      final ms = _life.value * _lifeMs;
      final fade = still ? _life.value : math.min(ms / _fadeMs, 1.0);
      final scale = still
          ? 1.0
          : .92 +
                .08 * Curves.easeOutCubic.transform(math.min(ms / _growMs, 1));
      // Two half waves, up and back down.
      final breathing = !still && ms > _breathWaitMs && ms < _lifeMs;
      final breath = breathing
          ? math.sin(math.pi * (((ms - _breathWaitMs) / _breathMs) % 1))
          : 0.0;
      final from = _from;

      return Transform(
        key: const ValueKey('hx-living-breath'),
        alignment: Alignment.bottomCenter,
        transform: Matrix4.identity()
          ..translateByDouble(0, -3 * breath, 0, 1)
          ..scaleByDouble(1, 1 + .025 * breath, 1, 1),
        child: Transform.scale(
          key: const ValueKey('hx-living-scale'),
          scale: scale,
          child: Stack(
            children: [
              if (from != null && fade < 1)
                Opacity(opacity: 1 - fade, child: _figure(from)),
              Opacity(
                opacity: fade,
                child: _figure(widget.id, label: widget.semanticLabel),
              ),
            ],
          ),
        ),
      );
    },
  );
}
