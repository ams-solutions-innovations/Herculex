import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/programs/application/programs_providers.dart';
import 'package:herculex/features/programs/domain/wave_label.dart';
import 'package:intl/intl.dart';

/// Where a template picked for a scheduled workout applies.
enum TemplateScope { thisSession, thisWave, everyFuture }

/// Asks whether a template covers one scheduled occurrence, the current
/// exercise-rotation wave (when present), or that program day across the
/// whole program. Shared by the day sheet and the planned workout preview's Edit
/// action.
class TemplateScopeSheet {
  const TemplateScopeSheet._();

  static Future<TemplateScope?> show(
    BuildContext context, {
    required DateTime date,
    required String dayTitle,
    ({WaveSegment current, int totalWaves})? wave,
  }) {
    return showModalBottomSheet<TemplateScope>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => HxSheet(
        scrollable: false,
        title: 'Apply to',
        subtitle: wave != null
            ? 'Choose whether this edit is for this workout, this wave or the whole program.'
            : 'Choose whether this edit is for this workout or the whole program.',
        child: Column(
          children: [
            _ScopeOption(
              icon: Icons.today_rounded,
              title: 'This workout only',
              subtitle: 'Applies only to ${DateFormat('MMM d').format(date)}.',
              onTap: () =>
                  Navigator.pop(sheetContext, TemplateScope.thisSession),
            ),
            if (wave != null) ...[
              const SizedBox(height: 8),
              _ScopeOption(
                icon: Icons.waves_rounded,
                title: 'This wave (${wave.current.weeksLabel})',
                subtitle:
                    'Wave ${wave.current.index} of ${wave.totalWaves} — other waves keep their own rotation.',
                onTap: () =>
                    Navigator.pop(sheetContext, TemplateScope.thisWave),
              ),
            ],
            const SizedBox(height: 8),
            _ScopeOption(
              icon: Icons.repeat_rounded,
              title: 'Whole program',
              subtitle: wave != null
                  ? 'Every future $dayTitle uses this version, replacing each wave\u2019s own exercises.'
                  : 'Use this version for every future $dayTitle.',
              onTap: () =>
                  Navigator.pop(sheetContext, TemplateScope.everyFuture),
            ),
          ],
        ),
      ),
    );
  }

  /// Asks for the scope, then links [templateId] accordingly. Returns false
  /// when the user dismissed the question.
  static Future<bool> apply(
    BuildContext context,
    WidgetRef ref, {
    required int scheduleId,
    required int programDayId,
    required int programId,
    required DateTime date,
    required String dayTitle,
    required int templateId,
  }) async {
    // Resolved before the sheet: the caller may be gone when it closes.
    final repo = ref.read(programsRepositoryProvider);
    final wave = await repo.waveForProgramDay(programDayId);
    if (!context.mounted) return false;
    final scope = await show(
      context,
      date: date,
      dayTitle: dayTitle,
      wave: wave,
    );
    if (scope == null) return false;

    Haptics.success();
    if (scope == TemplateScope.thisSession) {
      await repo.setScheduleTemplateOverride(scheduleId, templateId);
    } else {
      await repo.setProgramDayTemplateForWeeks(
        programId: programId,
        programDayId: programDayId,
        templateId: templateId,
        startWeek: scope == TemplateScope.thisWave
            ? wave?.current.startWeek
            : null,
        endWeek: scope == TemplateScope.thisWave ? wave?.current.endWeek : null,
      );
      await repo.setScheduleTemplateOverride(scheduleId, null);
      await repo.rematerializeProgram(programId);
    }
    return true;
  }
}

class _ScopeOption extends StatelessWidget {
  const _ScopeOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: hx.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: hx.outlineVariant.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(icon, color: hx.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hx.secondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
