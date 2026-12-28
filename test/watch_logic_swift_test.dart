import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs the Swift self-test for the watch rules (weight steps and colours,
/// rest, heart rate summary, finish questions). It needs a macOS toolchain.
void main() {
  test(
    'watch rules: steps, colours, rest, heart rate and finish questions',
    () async {
      final result = await Process.run('sh', ['tool/watch_logic_selftest.sh']);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(result.stdout, contains('all passed'));
    },
    skip: Platform.isMacOS ? false : 'needs swiftc on macOS',
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
