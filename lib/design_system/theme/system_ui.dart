import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Status and navigation bar icons that stay legible on a page of this
/// [brightness]: dark icons on a light page, light icons on a dark one.
SystemUiOverlayStyle overlayStyleForBrightness(Brightness brightness) {
  final icons = brightness == Brightness.dark
      ? Brightness.light
      : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: brightness,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
  );
}

/// The app-wide default, for screens that declare nothing themselves. Without
/// it a screen with no app bar keeps whatever the previous screen set.
///
/// A screen that is dark in every theme (the scanners) overrides it on its
/// own app bar.
class ThemedSystemBars extends StatelessWidget {
  const ThemedSystemBars({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: overlayStyleForBrightness(Theme.of(context).brightness),
    child: child,
  );
}
