import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/data/sleep_coach_service.dart';
import 'package:herculex/features/sleep/domain/intelligence/night_features.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_coach_card.dart';
import 'package:herculex/services/ai/gemini_backend_service.dart';

import '../../support/sleep_report_fixture.dart';

typedef _Result = (Map<String, dynamic>, Map<String, dynamic>);

class _Backend implements SleepCoachBackend {
  _Backend(this._answers);

  final List<Future<_Result> Function()> _answers;
  int calls = 0;

  @override
  Future<_Result> generateSleepCoach({required Map<String, dynamic> facts}) =>
      _answers[calls++]();
}

const _reply = {
  'summary': 'You slept 6.2 h against 8 h.',
  'tonight': ['Aim for bed by 22:30.'],
  'next_time': ['Keep late coffee earlier in the day.'],
};

final _report = buildSleepReport(
  night: const NightFeatures(dateIso: '2026-12-09', totalSleepMin: 372),
);

final _longerNight = buildSleepReport(
  night: const NightFeatures(dateIso: '2026-12-09', totalSleepMin: 372),
  debtHours: 2,
);

Widget _host(
  _Backend backend, {
  String nightIso = '2026-12-09',
  SleepIntelligenceReport? report,
}) => ProviderScope(
  // One scope for every pump, so a reply asked for earlier is still there.
  key: const ValueKey('scope'),
  overrides: [
    sleepCoachServiceProvider.overrideWithValue(SleepCoachService(backend)),
  ],
  child: MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: SleepCoachCard(
          report: report ?? _report,
          nightIso: nightIso,
          needHours: 8,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('asking shows the reply under its provenance line', (
    tester,
  ) async {
    final backend = _Backend([() async => (_reply, <String, dynamic>{})]);
    await tester.pumpWidget(_host(backend));

    expect(find.text('Ask Herculex AI'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();
    await tester.pump();

    expect(find.text('You slept 6.2 h against 8 h.'), findsOneWidget);
    expect(find.text('Aim for bed by 22:30.'), findsOneWidget);
    expect(find.text('Keep late coffee earlier in the day.'), findsOneWidget);
    expect(
      find.text('Herculex AI · based on the numbers above'),
      findsOneWidget,
    );
    expect(find.text('Ask again'), findsOneWidget);
    expect(backend.calls, 1);
  });

  testWidgets('a progress line shows while the reply is on its way', (
    tester,
  ) async {
    final gate = Completer<_Result>();
    await tester.pumpWidget(_host(_Backend([() => gate.future])));

    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();

    expect(find.text('Reading your numbers…'), findsOneWidget);
    expect(find.byKey(const Key('sleep_coach_ask')), findsNothing);

    gate.complete((_reply, <String, dynamic>{}));
    await tester.pump();
    expect(find.text('Reading your numbers…'), findsNothing);
  });

  testWidgets('a failed ask shows the message and can be tried again', (
    tester,
  ) async {
    final backend = _Backend([
      () async => throw const AiBackendException(
        AiFailureKind.invalidInput,
        'Unsupported Herculex AI analysis kind.',
      ),
      () async => (_reply, <String, dynamic>{}),
    ]);
    await tester.pumpWidget(_host(backend));

    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();
    await tester.pump();

    expect(find.text(sleepCoachRetryMessage), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();
    await tester.pump();

    expect(find.text(sleepCoachRetryMessage), findsNothing);
    expect(find.text('You slept 6.2 h against 8 h.'), findsOneWidget);
  });

  testWidgets('a spent quota is shown without a button to try again', (
    tester,
  ) async {
    final backend = _Backend([
      () async => throw const AiBackendException(
        AiFailureKind.quota,
        "Today's Sleep coach replies (5/day) are used up — try again tomorrow.",
      ),
    ]);
    await tester.pumpWidget(_host(backend));

    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Sleep coach replies'), findsOneWidget);
    expect(find.byKey(const Key('sleep_coach_ask')), findsNothing);
  });

  testWidgets('a reply is kept for its night and does not show on another', (
    tester,
  ) async {
    final backend = _Backend([() async => (_reply, <String, dynamic>{})]);
    await tester.pumpWidget(_host(backend));
    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();
    await tester.pump();

    await tester.pumpWidget(_host(backend, nightIso: '2026-12-08'));
    expect(find.text('You slept 6.2 h against 8 h.'), findsNothing);
    expect(find.text('Ask Herculex AI'), findsOneWidget);

    await tester.pumpWidget(_host(backend));
    expect(find.text('You slept 6.2 h against 8 h.'), findsOneWidget);
    expect(backend.calls, 1);
  });

  testWidgets('a reply is hidden once the numbers behind it change', (
    tester,
  ) async {
    final backend = _Backend([() async => (_reply, <String, dynamic>{})]);
    await tester.pumpWidget(_host(backend));
    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();
    await tester.pump();
    expect(find.text('You slept 6.2 h against 8 h.'), findsOneWidget);

    // The evening outlook arrives: the page now says more than the reply did.
    await tester.pumpWidget(_host(backend, report: _longerNight));
    expect(find.text('You slept 6.2 h against 8 h.'), findsNothing);
    expect(find.text('Ask Herculex AI'), findsOneWidget);

    await tester.pumpWidget(_host(backend));
    expect(find.text('You slept 6.2 h against 8 h.'), findsOneWidget);
  });

  testWidgets('moving to another night mid-request shows its own button', (
    tester,
  ) async {
    final gate = Completer<_Result>();
    final backend = _Backend([() => gate.future]);
    await tester.pumpWidget(_host(backend));
    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();
    expect(find.text('Reading your numbers…'), findsOneWidget);

    await tester.pumpWidget(_host(backend, nightIso: '2026-12-08'));
    expect(find.text('Reading your numbers…'), findsNothing);
    expect(find.byKey(const Key('sleep_coach_ask')), findsOneWidget);

    gate.complete((_reply, <String, dynamic>{}));
    await tester.pump();
    // The reply belongs to the night it was asked for.
    expect(find.text('You slept 6.2 h against 8 h.'), findsNothing);
    await tester.pumpWidget(_host(backend));
    expect(find.text('You slept 6.2 h against 8 h.'), findsOneWidget);
  });

  testWidgets('a reply that arrives after the page closed is still kept', (
    tester,
  ) async {
    final gate = Completer<_Result>();
    final container = ProviderContainer(
      overrides: [
        sleepCoachServiceProvider.overrideWithValue(
          SleepCoachService(_Backend([() => gate.future])),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: SleepCoachCard(
              report: _report,
              nightIso: '2026-12-09',
              needHours: 8,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('sleep_coach_ask')));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    gate.complete((_reply, <String, dynamic>{}));
    await tester.pump();

    expect(
      container.read(sleepCoachReplyProvider('2026-12-09'))?.summary,
      'You slept 6.2 h against 8 h.',
    );
  });

  test('the card is offered only when there is something to ask about', () {
    expect(SleepCoachCard.shouldShow(buildSleepReport()), isFalse);
    expect(SleepCoachCard.shouldShow(_report), isTrue);
  });
}
