part of '../hx_colors.dart';

/// Resolves the palette from the widget tree: `context.hx.domainFasting`.
///
/// Prefer this over `AppColors.*` in all new and migrated code — it respects
/// `Theme` overrides in subtrees, which the global static cannot.
extension HxColorsContext on BuildContext {
  HxColors get hx =>
      Theme.of(this).extension<HxColors>() ??
      HxColors.of(Theme.of(this).brightness);
}
