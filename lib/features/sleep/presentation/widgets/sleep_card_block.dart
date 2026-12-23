import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/domain/sleep_card_layout.dart';

/// The tile a Sleep card sits on: body signals are blue, lifting is orange,
/// everything else is about sleep.
HxBlock sleepCardBlock(SleepCard card) => switch (card) {
  SleepCard.hrv ||
  SleepCard.heartRate ||
  SleepCard.vitals ||
  SleepCard.hrvTrend => HxBlock.body,
  SleepCard.training || SleepCard.lifting => HxBlock.training,
  _ => HxBlock.sleep,
};
