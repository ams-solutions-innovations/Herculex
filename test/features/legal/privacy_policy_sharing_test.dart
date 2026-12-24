import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the privacy policy names the shared product list', () {
    final policy = File('docs/PRIVACY_POLICY.md').readAsStringSync();
    expect(policy, contains('**Shared product list:**'));
    expect(policy, contains('except the shared product list'));
    expect(policy, contains('**Last Updated:** December 23, 2026'));
    // "No photos are taken" is about the live barcode camera only.
    expect(
      policy,
      isNot(contains('No photos or video recordings are taken or saved.')),
    );
  });
}
