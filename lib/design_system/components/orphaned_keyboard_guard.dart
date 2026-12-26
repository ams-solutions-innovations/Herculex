import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Whether a text field has the focus, so an open keyboard belongs to it.
bool isTextFieldFocused() =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>() !=
    null;

/// Closes a keyboard no text field owns. Clearing the client first keeps iOS
/// from opening it again; with no keyboard up this does nothing.
void releaseOrphanedKeyboard() {
  if (isTextFieldFocused()) return;
  for (final method in ['TextInput.clearClient', 'TextInput.hide']) {
    unawaited(SystemChannels.textInput.invokeMethod<void>(method));
  }
}

/// On iOS 26 a quick switch to another app and back brings the keyboard back
/// while no field has the focus, and nothing in the app can close it
/// (flutter/flutter#189051). This closes it on the way out and on the return.
///
/// Can go once the app builds with a Flutter that has flutter/flutter#191781.
class OrphanedKeyboardGuard extends StatefulWidget {
  const OrphanedKeyboardGuard({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  State<OrphanedKeyboardGuard> createState() => _OrphanedKeyboardGuardState();
}

class _OrphanedKeyboardGuardState extends State<OrphanedKeyboardGuard>
    with WidgetsBindingObserver {
  /// iOS may bring the keyboard back a moment after the app has resumed.
  static const _afterResume = Duration(seconds: 2);

  Timer? _resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _resumed?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.enabled) return;
    _resumed?.cancel();
    if (state == AppLifecycleState.resumed) {
      _resumed = Timer(_afterResume, () {});
    }
    releaseOrphanedKeyboard();
  }

  @override
  void didChangeMetrics() {
    if (!(_resumed?.isActive ?? false)) return;
    if (View.of(context).viewInsets.bottom > 0) releaseOrphanedKeyboard();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
