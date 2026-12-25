import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:herculex/app/router/routes.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';
import 'package:herculex/design_system/theme/colors.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/dashboard/presentation/widgets/dashboard_shared.dart';
import 'package:herculex/features/health/application/cycle_providers.dart';
import 'package:herculex/features/health/domain/cycle_adjuster.dart';

/// Cycle-phase focus card (§18). Live reactive card showing current phase,
/// physiological recommendations, volume adjustments, and tap to view cycle tracker.
class CycleFocusCard extends ConsumerWidget {
  const CycleFocusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final adjustmentAsync = ref.watch(cycleAdjustmentProvider);

    return adjustmentAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (adjustment) {
        final phase = adjustment.phase;
        Color phaseColor;
        switch (phase) {
          case CyclePhase.menstrual:
            phaseColor = Colors.redAccent; // fixed-colour: phase, inked below
            break;
          case CyclePhase.follicular:
            phaseColor =
                Colors.orangeAccent; // fixed-colour: phase, inked below
            break;
          case CyclePhase.ovulatory:
            phaseColor =
                Colors.purpleAccent; // fixed-colour: phase, inked below
            break;
          case CyclePhase.luteal:
            phaseColor = AppColors.primary;
            break;
        }

        // Text in the phase colour has to read on the tile and on its chip.
        final phaseInk = context.hxInk(
          phaseColor,
          tint: 0.2,
          on: context.hxBlock(HxBlock.sand),
        );

        final title = Text(
          phase.title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        );

        final sage = context.hxLook.tintedCards;
        final mark = cardMark(
          context,
          HxDoodleId.breathe,
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: phaseColor.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(phase.icon, color: phaseColor, size: 22),
          ),
          size: 44,
        );
        final day = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: phaseColor.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            adjustment.isManualOverride
                ? 'OVERRIDE'
                : 'DAY ${adjustment.dayOfCycle + 1}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: phaseInk,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
        final status = Text(
          adjustment.statusLabel,
          style: theme.textTheme.labelSmall?.copyWith(
            color: phaseInk,
            fontWeight: FontWeight.bold,
          ),
        );
        final track = Text(
          'Track & Sync ›',
          style: theme.textTheme.labelSmall?.copyWith(
            color: phaseInk,
            fontWeight: FontWeight.w600,
          ),
        );
        Widget body(int adviceLines) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Sage draws the text larger, so both rows may break in two.
            if (sage)
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [title, day],
                ),
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [title, day],
              ),
            const SizedBox(height: 4),
            Text(
              adjustment.trainingRecommendation,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
                height: 1.3,
              ),
              maxLines: adviceLines,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            if (sage)
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [status, track],
                ),
              )
            else
              Row(children: [status, const Spacer(), track]),
          ],
        );
        Widget beside(int adviceLines) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            mark,
            const SizedBox(width: 14),
            Expanded(child: body(adviceLines)),
          ],
        );

        final big = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.15;

        return dashboardCard(
          accent: phaseColor,
          block: HxBlock.sand,
          onTap: () => context.push(AppRoutes.cycle),
          padding: const EdgeInsets.all(20),
          child: sage
              ? LayoutBuilder(
                  builder: (context, box) {
                    final stacked = box.hasBoundedHeight;
                    final lines = stacked && big ? 1 : 2;
                    // On half a row the mark leaves no room for words beside
                    // it.
                    final content = box.maxWidth < 220
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              mark,
                              const SizedBox(height: 10),
                              body(lines),
                            ],
                          )
                        : beside(lines);
                    if (!stacked) return content;
                    // A stack has a fixed height: shrink rather than
                    // overflow it.
                    // The text stops growing at twice its size: past that
                    // the shrink would make it smaller than ordinary text.
                    return MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topLeft,
                        child: SizedBox(width: box.maxWidth, child: content),
                      ),
                    );
                  },
                )
              : beside(2),
        );
      },
    );
  }
}
