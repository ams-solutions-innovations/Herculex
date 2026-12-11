import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Text-level guard on the v58 migration (schema chore 5): a column that
/// exists locally but not in Postgres makes PostgREST answer PGRST204 and the
/// outbox quarantines the row after 8 attempts.
void main() {
  const path =
      'supabase/migrations/20261208120000_meal_and_weigh_in_times_v58.sql';

  String executableSql() {
    final file = File(path);
    expect(file.existsSync(), isTrue, reason: '$path must exist');
    return file
        .readAsStringSync()
        .split('\n')
        .map((line) {
          final i = line.indexOf('--');
          return i < 0 ? line : line.substring(0, i);
        })
        .join('\n')
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  test('the v58 migration adds eaten_at and measured_at', () {
    final sql = executableSql();
    expect(
      sql,
      contains(
        'alter table public.food_entries add column if not exists eaten_at '
        'timestamptz;',
      ),
    );
    expect(
      sql,
      contains(
        'alter table public.body_measurements add column if not exists '
        'measured_at timestamptz;',
      ),
    );
  });

  test('both columns are nullable and nothing else changes', () {
    final sql = executableSql();
    expect(sql, isNot(contains('not null')));
    expect(sql, isNot(contains('drop ')));
    expect(RegExp('alter table').allMatches(sql), hasLength(2));
  });
}
