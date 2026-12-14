import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/data/sleep_layout_repository.dart';
import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
