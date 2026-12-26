import 'package:flutter/material.dart';

import 'package:herculex/design_system/components/orphaned_keyboard_guard.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// Gives every on-screen keyboard a way out.
///
/// A tap on empty space closes it. iOS number pads have no return key, so with
/// [showDoneBar] a bar with a Done button also sits on the keyboard, and the
/// app below is told the keyboard is [barHeight] taller so that sheets, buttons
/// and scrolled fields stay above it.
///
/// Wraps the navigator once, in `MaterialApp.builder`.
class KeyboardDismisser extends StatelessWidget {
  const KeyboardDismisser({
    super.key,
    required this.showDoneBar,
    required this.child,
  });

  static const double barHeight = 44;
  static const Key barKey = ValueKey('keyboard_done_bar');

  final bool showDoneBar;
  final Widget child;

  static void _closeKeyboard() {
    // Only a text field. Unfocusing anything else (a route's scope, a button
    // reached with a hardware keyboard) moves focus where nobody asked.
    if (isTextFieldFocused()) {
      FocusManager.instance.primaryFocus?.unfocus();
    } else {
      releaseOrphanedKeyboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final barShown = showDoneBar && keyboard > 0;

    // The app is always the first child of the same Stack, so showing the bar
    // never remounts it: focus and typed text survive.
    return Stack(
      children: [
        Positioned.fill(
          child: MediaQuery(
            data: media.copyWith(
              viewInsets: media.viewInsets.copyWith(
                bottom: keyboard + (barShown ? barHeight : 0),
              ),
            ),
            // Translucent, and an ancestor of everything: any button or field
            // under the finger wins the tap over this.
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closeKeyboard,
              excludeFromSemantics: true,
              child: child,
            ),
          ),
        ),
        if (barShown)
          Positioned(
            key: barKey,
            left: 0,
            right: 0,
            bottom: keyboard,
            height: barHeight,
            child: const _DoneBar(onDone: _closeKeyboard),
          ),
      ],
    );
  }
}

class _DoneBar extends StatelessWidget {
  const _DoneBar({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    return Material(
      color: hx.surfaceContainer,
      shape: Border(
        top: BorderSide(color: hx.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: onDone,
          style: TextButton.styleFrom(
            foregroundColor: hx.primary,
            minimumSize: const Size(64, KeyboardDismisser.barHeight),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text(
            'Done',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
