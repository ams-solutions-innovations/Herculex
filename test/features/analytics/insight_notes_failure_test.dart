import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/core/error/error_log.dart';
import 'package:herculex/features/analytics/application/daily_brief_providers.dart';
import 'package:herculex/features/analytics/application/insight_notes_providers.dart';
import 'package:herculex/features/analytics/domain/daily_brief/daily_brief_composer.dart';
import 'package:herculex/features/sleep/application/sleep_intelligence_providers.dart';

import 'daily_brief/brief_fixtures.dart';

void main() {
  test('trends still arrive when the pattern search fails', () async {
    final inputs = fullDay();
    final container = ProviderContainer(
      overrides: [
        dailyBriefInputsProvider.overrideWith((ref) async => inputs),
        dailyBriefProvider.overrideWith(
          (ref) async => composeDailyBrief(inputs),
        ),
        personalPatternsProvider.overrideWith(
          (ref) async => throw StateError('no patterns today'),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(insightNotesProvider, (_, _) {});
    final logged = ErrorLog.instance.length;

    final notes = await container.read(insightNotesProvider.future);

    expect(notes.trends, isNotEmpty);
    expect(ErrorLog.instance.length, logged + 1);
    expect(ErrorLog.instance.records.first.source, 'insightNotes');
  });
}
