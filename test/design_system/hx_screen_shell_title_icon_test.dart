import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_screen_shell.dart';

void main() {
  test('screens get a dedicated icon', () {
    expect(
      HxScreenShell.iconForTitle('Latest PRs'),
      Icons.emoji_events_outlined,
    );
    expect(
      HxScreenShell.iconForTitle('Personal Records'),
      Icons.emoji_events_outlined,
    );
    expect(HxScreenShell.iconForTitle('Fasting'), Icons.timer_outlined);
    expect(HxScreenShell.iconForTitle('Sleep'), Icons.bedtime_outlined);
    expect(
      HxScreenShell.iconForTitle('Muscle Volume'),
      Icons.bar_chart_rounded,
    );
  });

  test('words match at their start only', () {
    // "fast" is in "Breakfast", "pr" in "Approach": neither is that screen.
    expect(HxScreenShell.iconForTitle('Breakfast ideas'), isNull);
    expect(HxScreenShell.iconForTitle('Approach'), isNull);
  });

  test('no icon at all rather than a placeholder', () {
    expect(HxScreenShell.iconForTitle('Something else entirely'), isNull);
    expect(HxScreenShell.iconForTitle('   '), isNull);
    // Emoji-led titles (template folders) bring their own symbol.
    expect(HxScreenShell.iconForTitle('💪 Push day'), isNull);
  });
}
