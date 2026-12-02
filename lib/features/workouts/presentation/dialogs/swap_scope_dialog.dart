import 'package:flutter/material.dart';

/// How far an in-workout swap reaches into the program.
enum SwapChoice { today, thisWave, futureWaves, entireBlock }

class SwapScopeDialog extends StatelessWidget {
  const SwapScopeDialog({
    super.key,
    required this.exerciseName,
    required this.percentage,
    this.waveWeeksLabel,
    this.hasLaterWeeks = false,
  });

  final String exerciseName;
  final int? percentage;

  /// "Weeks 1–3". Null when the program has no separate wave to offer.
  final String? waveWeeksLabel;
  final bool hasLaterWeeks;

  @override
  Widget build(BuildContext context) {
    final match = percentage == null ? '' : ' ($percentage% match)';
    final wave = waveWeeksLabel;
    return SimpleDialog(
      title: const Text('Apply replacement to'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text('Replace with $exerciseName$match.'),
        ),
        _option(context, SwapChoice.today, 'This workout only', null),
        if (wave != null) ...[
          _option(
            context,
            SwapChoice.thisWave,
            'This wave ($wave)',
            'Other waves keep their exercise.',
          ),
          if (hasLaterWeeks)
            _option(
              context,
              SwapChoice.futureWaves,
              'This and future waves',
              'Keeps earlier waves, replaces this one and all later ones.',
            ),
        ],
        _option(
          context,
          SwapChoice.entireBlock,
          'Whole program',
          'Every week of the program.',
        ),
      ],
    );
  }

  Widget _option(
    BuildContext context,
    SwapChoice choice,
    String title,
    String? subtitle,
  ) {
    return ListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      onTap: () => Navigator.pop(context, choice),
    );
  }
}
