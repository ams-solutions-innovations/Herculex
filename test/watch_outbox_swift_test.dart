import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs the Swift self-test for the phone-side watch outbox (replace same
/// kind, caps, off-main-thread writes). It needs a macOS toolchain.
void main() {
  test(
    'watch outbox replaces same-kind packets, caps itself, writes off-thread',
    () async {
      final result = await Process.run('sh', ['tool/watch_outbox_selftest.sh']);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(result.stdout, contains('all passed'));
    },
    skip: Platform.isMacOS ? false : 'needs swiftc on macOS',
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
