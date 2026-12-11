import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/utils/clock_format.dart';
import 'package:herculex/features/settings/application/clock_format_provider.dart';

/// Puts the user's 12-hour or 24-hour choice into `MediaQuery`, so every
/// `TimeOfDay.format`, `formatClockTime` and `showTimePicker` below it follows
/// the setting with no further change.
class ClockFormatScope extends ConsumerWidget {
  const ClockFormatScope({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = ref.watch(clockFormatProvider);
    final media = MediaQuery.of(context);
    final use24h = use24hFor(
      format,
      platformUses24h: media.alwaysUse24HourFormat,
    );
    if (use24h == media.alwaysUse24HourFormat) return child;
    return MediaQuery(
      data: media.copyWith(alwaysUse24HourFormat: use24h),
      child: child,
    );
  }
}
