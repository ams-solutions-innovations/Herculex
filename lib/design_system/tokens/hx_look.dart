import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/hx_design.dart';
import 'package:herculex/design_system/tokens/hx_geometry.dart';

/// The non-colour differences between designs: fonts, card radius and
/// whether surfaces are frosted glass. Components read `context.hxLook`;
/// they never check [HxDesign] directly.
@immutable
class HxLook extends ThemeExtension<HxLook> {
  const HxLook({
    required this.design,
    required this.fontDisplay,
    required this.fontBody,
    required this.cardRadius,
    required this.useGlass,
    required this.showsDoodles,
    required this.calmHome,
    required this.tintedCards,
    required this.insightNotes,
    required this.livingMotion,
    required this.foldsProfile,
    required this.opensDetails,
    this.outlinedCards = false,
    this.darkNav = false,
    this.frostedCards = false,
  });

  final HxDesign design;
  final String fontDisplay;
  final String fontBody;
  final double cardRadius;
  final bool useGlass;

  /// Whether the hand-drawn figures (`HxDoodle`) replace plain icons.
  final bool showsDoodles;

  /// Whether Home opens with the morning card and Today tiles.
  final bool calmHome;

  /// Whether cards take an area colour (`context.hxBlock`).
  final bool tintedCards;

  /// Whether Insights shows patterns with a confidence level, and nothing is
  /// claimed on under two weeks of data.
  final bool insightNotes;

  /// Whether the design moves: cards grow from their tile, numbers roll, and
  /// there is a Calm motion switch to stop it.
  final bool livingMotion;

  /// Whether the profile's rarely changed answers (sex, activity level) sit
  /// inside Body Stats and close with it.
  final bool foldsProfile;

  /// Whether Insights and Labs show what they know without a tap: details
  /// open, sentences whole, results of every category up front.
  final bool opensDetails;

  /// Whether cards are drawn with a line round them instead of a shadow.
  final bool outlinedCards;

  /// Whether the nav bar is solid ink by day.
  final bool darkNav;

  /// Whether cards are see-through glass with a light rim, lying on the
  /// gradient ground. No live blur: [useGlass] stays false, so everything
  /// else lays out as in the other Simplified designs.
  final bool frostedCards;

  static const HxLook standard = HxLook(
    design: HxDesign.standard,
    fontDisplay: 'SpaceGrotesk',
    fontBody: 'Manrope',
    cardRadius: HxRadius.xl,
    useGlass: true,
    showsDoodles: false,
    calmHome: false,
    tintedCards: false,
    insightNotes: false,
    livingMotion: false,
    foldsProfile: false,
    opensDetails: false,
  );

  static const HxLook sage = HxLook(
    design: HxDesign.sage,
    fontDisplay: 'Outfit',
    fontBody: 'Inter',
    cardRadius: 26,
    useGlass: false,
    showsDoodles: true,
    calmHome: true,
    tintedCards: true,
    insightNotes: true,
    livingMotion: true,
    foldsProfile: true,
    opensDetails: true,
  );

  static const HxLook _sagePlain = HxLook(
    design: HxDesign.sage,
    fontDisplay: 'Outfit',
    fontBody: 'Inter',
    cardRadius: 26,
    useGlass: false,
    showsDoodles: false,
    calmHome: true,
    tintedCards: true,
    insightNotes: true,
    livingMotion: true,
    foldsProfile: true,
    opensDetails: true,
  );

  static const HxLook ink = HxLook(
    design: HxDesign.ink,
    fontDisplay: 'PlusJakartaSans',
    fontBody: 'PlusJakartaSans',
    cardRadius: 24,
    useGlass: false,
    showsDoodles: false,
    calmHome: true,
    tintedCards: true,
    insightNotes: true,
    livingMotion: true,
    foldsProfile: true,
    opensDetails: true,
    outlinedCards: true,
    darkNav: true,
  );

  static const HxLook frost = HxLook(
    design: HxDesign.frost,
    fontDisplay: 'Figtree',
    fontBody: 'Figtree',
    cardRadius: 28,
    useGlass: false,
    showsDoodles: false,
    calmHome: true,
    tintedCards: true,
    insightNotes: true,
    livingMotion: true,
    foldsProfile: true,
    opensDetails: true,
    darkNav: true,
    frostedCards: true,
  );

  /// [drawings] is the Drawings switch. It can only take figures away.
  static HxLook of(HxDesign design, {bool drawings = true}) => switch (design) {
    HxDesign.standard => standard,
    HxDesign.sage => drawings ? sage : _sagePlain,
    HxDesign.ink => ink,
    HxDesign.frost => frost,
  };

  /// A look is a fixed set per design, so there is nothing to override.
  @override
  HxLook copyWith() => this;

  @override
  HxLook lerp(covariant ThemeExtension<HxLook>? other, double t) {
    if (other is! HxLook) return this;
    return t < 0.5 ? this : other;
  }
}

extension HxLookContext on BuildContext {
  HxLook get hxLook => Theme.of(this).extension<HxLook>() ?? HxLook.standard;
}
