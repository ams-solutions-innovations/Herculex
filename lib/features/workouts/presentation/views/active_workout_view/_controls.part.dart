part of '../active_workout_view.dart';

class _FloatyButton extends StatefulWidget {
  final String text;
  final IconData icon;
  final VoidCallback onTap;
  final bool isPrimary;

  const _FloatyButton({
    required this.text,
    required this.icon,
    required this.onTap,
    required this.isPrimary,
  });

  @override
  State<_FloatyButton> createState() => _FloatyButtonState();
}

class _FloatyButtonState extends State<_FloatyButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final bgColor = widget.isPrimary
        ? AppColors.primary
        : AppColors.surfaceContainer;
    final textColor = widget.isPrimary
        ? context.hxSwap(Colors.white, (hx) => hx.onPrimary)
        : theme.colorScheme.onSurface;
    final borderColor = widget.isPrimary
        ? Colors.transparent
        : AppColors.outlineVariant;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: () {
        Haptics.light();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _pressed ? 0.85 : 1.0,
          duration: const Duration(milliseconds: 100),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  // fixed-colour: shadow
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(widget.icon, color: textColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  widget.text,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkoutTimerText extends StatelessWidget {
  final DateTime startedAt;
  final DateTime? fixedEndedAt;
  final String Function(DateTime startedAt, {DateTime? fixedEndedAt})
  formatElapsed;

  const _WorkoutTimerText({
    required this.startedAt,
    required this.fixedEndedAt,
    required this.formatElapsed,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: Stream.periodic(const Duration(seconds: 1)),
      builder: (context, _) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                formatElapsed(startedAt, fixedEndedAt: fixedEndedAt),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              Icons.edit_outlined,
              size: 10,
              color: AppColors.primary.withValues(alpha: 0.8),
            ),
          ],
        );
      },
    );
  }
}

class _ActiveWorkoutStatsBar extends StatelessWidget {
  final DateTime startedAt;
  final DateTime? fixedEndedAt;
  final String Function(DateTime startedAt, {DateTime? fixedEndedAt})
  formatElapsed;
  final int totalSets;
  final int completedSets;
  final String tonnageText;
  final int? calories;
  final VoidCallback onEditDuration;

  const _ActiveWorkoutStatsBar({
    required this.startedAt,
    required this.fixedEndedAt,
    required this.formatElapsed,
    required this.totalSets,
    required this.completedSets,
    required this.tonnageText,
    required this.calories,
    required this.onEditDuration,
  });

  @override
  Widget build(BuildContext context) {
    final setsText = totalSets == 0
        ? '0'
        : (completedSets == totalSets
              ? '$totalSets'
              : '$completedSets / $totalSets');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.surfaceVariant.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // 1. Time / Duration
          Expanded(
            child: InkWell(
              onTap: onEditDuration,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 12,
                          color: AppColors.primary.withValues(alpha: 0.85),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'TIME',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.secondary,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    _WorkoutTimerText(
                      startedAt: startedAt,
                      fixedEndedAt: fixedEndedAt,
                      formatElapsed: formatElapsed,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(
            height: 28,
            width: 1,
            color: AppColors.surfaceVariant.withValues(alpha: 0.6),
          ),
          // 2. Sets
          Expanded(
            child: _StatColumn(
              icon: Icons.format_list_numbered_rounded,
              iconColor: context.hxInk(const Color(0xFFFF9800)),
              label: 'SETS',
              value: setsText,
            ),
          ),
          Container(
            height: 28,
            width: 1,
            color: AppColors.surfaceVariant.withValues(alpha: 0.6),
          ),
          // 3. Volume / Tonnage
          Expanded(
            child: _StatColumn(
              icon: Icons.fitness_center_rounded,
              iconColor: context.hxInk(const Color(0xFF26C6DA)),
              label: 'VOLUME',
              value: tonnageText,
            ),
          ),
          Container(
            height: 28,
            width: 1,
            color: AppColors.surfaceVariant.withValues(alpha: 0.6),
          ),
          Expanded(
            child: Tooltip(
              message:
                  'Estimated active calories above rest. Includes logged '
                  'sets and brief recovery; rounded down to 5 kcal.',
              child: _StatColumn(
                icon: Icons.local_fire_department_outlined,
                iconColor: AppColors.primary,
                label: 'KCAL',
                value: calories == null ? '…' : '≈$calories',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _StatColumn({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: iconColor.withValues(alpha: 0.85)),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondary,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
