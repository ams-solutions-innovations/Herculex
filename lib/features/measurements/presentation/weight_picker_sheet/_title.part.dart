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

/// The grab bar at the top of the sheet.
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12, bottom: 6),
    width: 42,
    height: 4,
    decoration: BoxDecoration(
      color: context.hx.outlineVariant.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(2),
    ),
  );
}
