import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/design_system/components/app_bottom_sheet.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/data/programs_repository.dart';
import 'package:herculex/features/programs/presentation/sheets/template_picker_sheet.dart';
import 'package:intl/intl.dart';

/// Asks which template goes on [date] and how often, then puts it there.
Future<void> addOwnWorkoutTo(
  BuildContext context,
  WidgetRef ref,
  DateTime date,
) async {
  final repository = ref.read(programsRepositoryProvider);
  final template = await TemplatePickerSheet.show(
    context,
    subtitle: 'For ${DateFormat('EEEE, MMMM d').format(date)}',
  );
  if (template == null || !context.mounted) return;
  final weekday = DateFormat('EEEE').format(date);
  final weeks = await _choose<int>(
    context,
    title: template.name,
    subtitle: 'How often?',
    options: [
      (1, Icons.looks_one_outlined, 'Only this $weekday'),
      for (final n in const [4, 8, 12])
        (n, Icons.event_repeat_rounded, 'Every $weekday for $n weeks'),
    ],
  );
  if (weeks == null) return;
  try {
    await repository.addOwnWorkout(
      templateId: template.id,
      date: date,
      weeks: weeks,
    );
  } on Exception {
    if (!context.mounted) return;
    AppNotice.show(
      context,
      'That workout could not be added. Try again.',
      kind: AppNoticeKind.error,
    );
  }
}

/// Whether deleting a workout that repeats takes the later ones with it. Null
/// when the member backs out.
Future<bool?> askDeleteLaterToo(BuildContext context, int later) =>
    _choose<bool>(
      context,
      title: 'Delete workout',
      subtitle: 'It also repeats on later weeks',
      options: [
        (false, Icons.looks_one_outlined, 'Only this day'),
        (
          true,
          Icons.delete_sweep_outlined,
          later == 1 ? 'This and the next one' : 'This and the next $later',
        ),
      ],
    );

Future<T?> _choose<T>(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<(T, IconData, String)> options,
}) => AppBottomSheet.show<T>(
  context,
  builder: (context) => AppBottomSheet(
    title: title,
    subtitle: subtitle,
    scrollable: false,
    child: Column(
      children: [
        for (final (value, icon, label) in options)
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon, color: context.hx.primary),
              title: Text(label),
              onTap: () => Navigator.of(context).pop(value),
            ),
          ),
      ],
    ),
  ),
);
