/// The app-wide design: today's glass look, or a Simplified style.
///
/// The name is what is stored and synced (`app_design`), so never rename a
/// value. An unknown or missing name means [standard].
enum HxDesign {
  standard('Standard'),
  sage('Simplified · Sage'),
  ink('Simplified · Ink'),
  frost('Simplified · Frost');

  const HxDesign(this.label);
  final String label;

  bool get isSimplified => this != HxDesign.standard;

  static HxDesign fromStored(String? name) {
    for (final d in HxDesign.values) {
      if (d.name == name) return d;
    }
    return HxDesign.standard;
  }
}
