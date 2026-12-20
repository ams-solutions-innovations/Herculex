part of '../weight_picker_sheet.dart';

/// The sheet's title and the day it logs for: the day being weighed, which
/// follows the "Weighed on" row, not the day the sheet was opened.
class _SheetTitle extends StatelessWidget {
  const _SheetTitle({required this.title, required this.when});

  final String title;
  final WeighInExtrasController when;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        ListenableBuilder(
          listenable: when,
          builder: (_, _) => Text(
            DateFormat('EEEE, MMM d').format(when.measuredAt),
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.hx.secondary,
            ),
          ),
        ),
      ],
    );
  }
}
