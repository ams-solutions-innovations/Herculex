import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The auth emails Supabase should send. Production holds a pasted copy; these
/// files are the source of truth.
const _linkTemplates = [
  'confirmation',
  'recovery',
  'magic_link',
  'email_change',
  'invite',
];
const _templates = [..._linkTemplates, 'reauthentication'];

File _file(String name) => File('supabase/templates/$name.html');

void main() {
  test('every auth email template exists', () {
    for (final name in _templates) {
      expect(_file(name).existsSync(), isTrue, reason: name);
    }
  });

  // The PKCE flow needs Supabase's own confirmation URL: once on the button,
  // once spelled out for mail apps that block buttons.
  test('link emails carry the confirmation URL', () {
    for (final name in _linkTemplates) {
      final html = _file(name).readAsStringSync();
      expect(
        '{{ .ConfirmationURL }}'.allMatches(html).length,
        greaterThanOrEqualTo(2),
        reason: name,
      );
      expect(html, isNot(contains('.TokenHash')), reason: name);
    }
  });

  test('the reauthentication email carries the code', () {
    expect(
      _file('reauthentication').readAsStringSync(),
      contains('{{ .Token }}'),
    );
  });

  test('templates are self-contained', () {
    for (final name in _templates) {
      final html = _file(name).readAsStringSync().toLowerCase();
      for (final banned in ['<script', '<link ', 'src="http']) {
        expect(html, isNot(contains(banned)), reason: '$name: $banned');
      }
    }
  });

  test('config.toml points at each template', () {
    final config = File('supabase/config.toml').readAsStringSync();
    for (final name in _templates) {
      expect(config, contains('[auth.email.template.$name]'), reason: name);
      expect(
        config,
        contains('content_path = "./supabase/templates/$name.html"'),
        reason: name,
      );
    }
  });
}
