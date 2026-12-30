import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/night_switch.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Light or dark for the whole app. Auto is the Simplified designs': there the
/// clock decides, otherwise the saved [mode] does, with the phone's own for
/// System.
Brightness resolveBrightness({
  required ThemeMode mode,
  required Brightness platform,
  required bool auto,
  required bool isNight,
  required HxDesign design,
}) {
  if (auto && design.isSimplified) {
    return isNight ? Brightness.dark : Brightness.light;
  }
  return switch (mode) {
    ThemeMode.light => Brightness.light,
    ThemeMode.dark => Brightness.dark,
    ThemeMode.system => platform,
  };
}

/// Shows a change of night made by the clock as a cross-fade: the old screen is
/// kept as a picture over the rebuilt app and faded out. The picture never
/// takes touches.
class NightFade extends ConsumerStatefulWidget {
  const NightFade({
    super.key,
    required this.auto,
    required this.calm,
    required this.child,
  });

  /// Whether Auto night is what decides the look.
  final bool auto;

  /// Calm motion: a short cross-fade, as with the phone's reduced motion.
  final bool calm;
  final Widget child;

  @override
  ConsumerState<NightFade> createState() => _NightFadeState();
}

class _NightFadeState extends ConsumerState<NightFade>
    with SingleTickerProviderStateMixin {
  static const _sunset = Duration(milliseconds: 1800);
  static const _still = Duration(milliseconds: 200);

  final _screen = GlobalKey();
  late final AnimationController _fade;
  ui.Image? _old;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      // The fade keeps its length when the system turns animations off.
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void dispose() {
    _fade.dispose();
    _old?.dispose();
    super.dispose();
  }

  void _keepOldLook() {
    final boundary = _screen.currentContext?.findRenderObject();
    if (!mounted || boundary is! RenderRepaintBoundary) return;
    final image = boundary.toImageSync(
      pixelRatio: View.of(context).devicePixelRatio,
    );
    final still = widget.calm || HxMotion.isReduced(context);
    setState(() {
      _old?.dispose();
      _old = image;
    });
    _fade
      ..duration = still ? _still : _sunset
      ..forward(from: 0).whenComplete(_drop);
    _repaintEverything();
  }

  void _drop() {
    if (!mounted) return;
    setState(() {
      _old?.dispose();
      _old = null;
    });
  }

  /// Some widgets still read their colours from fixed fields and do not hear a
  /// theme change, so every widget below is built and painted again. Their
  /// state stays, typed text included.
  void _repaintEverything() {
    void build(Element element) {
      element.markNeedsBuild();
      element.visitChildren(build);
    }

    void paint(RenderObject object) {
      object.markNeedsPaint();
      object.visitChildren(paint);
    }

    final root = _screen.currentContext;
    if (root is! Element) return;
    root.visitChildren(build);
    root.findRenderObject()?.visitChildren(paint);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.auto) {
      ref.watch(appliedNightProvider.notifier).beforeSwitch = _keepOldLook;
    }
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: _screen, child: widget.child),
        if (_old case final old?)
          IgnorePointer(
            key: const Key('night-fade'),
            child: FadeTransition(
              opacity: ReverseAnimation(_fade),
              child: RawImage(image: old, fit: BoxFit.fill),
            ),
          ),
      ],
    );
  }
}
