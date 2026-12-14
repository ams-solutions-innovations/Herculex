/// The home shell's tabs, in the order the navigation shows them.
enum MainTab {
  home,
  food,
  sleep,
  train,
  you;

  /// The tab an Android home-screen widget asks for (`HxWidgetProvider.openTab`
  /// sends a number). The numbers are the widgets' own and do not follow this
  /// order: a widget already placed keeps sending them after an app update.
  static MainTab fromWidgetArg(String? arg) => switch (arg) {
    '1' => food,
    '2' => train,
    '3' => you,
    _ => home,
  };
}
