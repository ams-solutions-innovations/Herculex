import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/data/local/database.dart';
import 'package:herculex/features/fasting/application/fasting_providers.dart';
import 'package:herculex/features/fasting/presentation/widgets/active_fast_panel.dart';

import '../../support/card_harness.dart';

void main() {
  // The two tiles share the row, so each has about half a phone.
  testWidgets('the start and target times show whole in Sage', (t) async {
    await pumpCard(
      t,
      ActiveFastPanel(
        active: FastingSessionData(
          id: 1,
          startedAt: DateTime(2026, 12, 20, 8),
          targetSeconds: 16 * 3600,
          completed: false,
        ),
      ),
      width: 342,
      overrides: [
        fastingTimerTickerProvider.overrideWith(
          (ref) => Stream.value(const Duration(hours: 9)),
        ),
        fastingStagesProvider.overrideWith((ref) => Stream.value(const [])),
      ],
    );
    final times = find.textContaining('(Dec 2');
    expect(times, findsNWidgets(2));
    for (final p in t.renderObjectList<RenderParagraph>(
      find.descendant(of: times, matching: find.byType(RichText)),
    )) {
      expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
    }
    expect(t.takeException(), isNull);
  });
}
