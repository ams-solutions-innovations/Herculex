import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/data/sleep_layout_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'a saved body layout moves Tonight alone and keeps hidden choices',
    () async {
      SharedPreferences.setMockInitialValues({
        'sleep_layout_v1':
            'stages:1,timeline:0,summary:1,today:1,'
            'training:1,tonight:0,vitals:0,heartRate:1,hrvTrend:1,hrv:1,'
            'debt:0,average:1,tags:0,patterns:1',
      });
      final repo = SleepLayoutRepository(await SharedPreferences.getInstance());
      final layout = repo.load();
      expect(SleepCard.tonight.group.label, 'Tonight');
      expect(layout.slotsOf(SleepCard.tonight.group), [
        (card: SleepCard.tonight, visible: false),
      ]);
      expect(layout.visibleIn(SleepCardGroup.body), [
        SleepCard.training,
        SleepCard.heartRate,
        SleepCard.hrvTrend,
        SleepCard.hrv,
      ]);
      expect(layout.visibleIn(SleepCardGroup.lastNight), [
        SleepCard.stages,
        SleepCard.summary,
        SleepCard.today,
      ]);
      expect(
        layout.visibleIn(SleepCardGroup.week),
        isNot(contains(SleepCard.debt)),
      );
      expect(
        layout.visibleIn(SleepCardGroup.affects),
        isNot(contains(SleepCard.tags)),
      );
      await repo.save(layout);
      expect(repo.load().slots, layout.slots);
    },
  );

  test('a moved and hidden card stays that way after saving', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = SleepLayoutRepository(await SharedPreferences.getInstance());
    expect(repo.load().encode(), SleepCardLayout.defaults.encode());

    final layout = repo
        .load()
        .reorder(SleepCardGroup.lastNight, 3, 0)
        .toggle(SleepCard.timeline);
    await repo.save(layout);

    final restored = repo.load();
    expect(restored.visibleIn(SleepCardGroup.lastNight), [
      SleepCard.stages,
      SleepCard.summary,
      SleepCard.today,
    ]);
    expect(
      restored.visibleIn(SleepCardGroup.body),
      SleepCardLayout.defaults.visibleIn(SleepCardGroup.body),
    );
  });

  test('a card the stored order does not know is added at the end', () {
    final layout = SleepCardLayout.decode('today:1,summary:0,gone:1');

    expect(layout.slots, hasLength(SleepCard.values.length));
    expect(layout.slots.take(2).map((s) => s.card), [
      SleepCard.today,
      SleepCard.summary,
    ]);
    expect(layout.slots[1].visible, isFalse);
    expect(layout.slots[2].card, SleepCard.timeline);
    expect(layout.slots[2].visible, isTrue);
  });

  test('a move past the end of the group stays inside it', () {
    final layout = SleepCardLayout.defaults.reorder(SleepCardGroup.body, 0, 99);

    expect(layout.slotsOf(SleepCardGroup.body).last.card, SleepCard.hrv);
    expect(
      layout.slotsOf(SleepCardGroup.week),
      SleepCardLayout.defaults.slotsOf(SleepCardGroup.week),
    );
  });
}
