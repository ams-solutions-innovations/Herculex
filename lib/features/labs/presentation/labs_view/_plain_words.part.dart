part of '../labs_view.dart';

// Results in plain words: what moved, how much to trust it, and, folded away,
// how it was worked out. The q values and intervals stay in the PDF report.

/// The screen name of a support level. The stored values are matched in code,
/// so only what is shown changes.
String _supportLabel(String support) => switch (support) {
  'Descriptive change' => 'Change you logged',
  'Exploratory association' => 'Early sign',
  'Collecting data' => 'Need more days',
  'Inconclusive' => 'No clear link yet',
  _ => support,
};

/// Whether the two sides of a link rose and fell together.
bool _movedTogether(LabsFinding f) => f.intervalLow! + f.intervalHigh! > 0;

/// Two things compared: which way they moved, and how much to trust it.
(String headline, String sub) _linkText(LabsFinding f) {
  final days = '${f.n} days compared';
  if (f.support != 'Exploratory association') {
    return ('No clear link yet', days);
  }
  return (
    _movedTogether(f) ? 'They move together' : 'They move opposite ways',
    'Early sign · $days',
  );
}

/// What a link does and does not tell the reader.
String _linkNote(LabsFinding f) => f.support == 'Exploratory association'
    ? 'In your records these two moved '
          '${_movedTogether(f) ? 'together' : 'opposite ways'}. '
          "That doesn't show that one causes the other."
    : "Your records don't show a clear link between these two yet.";

/// Why days are missing from a category without that being a problem.
String? _coverageNote(LabsCategory category) => switch (category) {
  LabsCategory.strength || LabsCategory.training || LabsCategory.techniques =>
    "Training isn't expected every day, so coverage isn't a score.",
  LabsCategory.sleep => "Nights with no sleep recorded aren't counted.",
  _ => null,
};

/// Method, statistics and limits, closed until the reader asks.
class _HowWeWorkedThisOut extends StatelessWidget {
  const _HowWeWorkedThisOut({required this.finding});

  final LabsFinding finding;

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final f = finding;
    final small = TextStyle(
      color: hx.secondary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.45,
    );
    final method = [
      ...switch (f.method) {
        'weekly-detrended-block-permutation-bh-v1' => const [
          'Weekly blocks',
          'Time-detrended',
          'Multiple-comparison corrected',
        ],
        'diet-period-descriptive-v1' => const ['Diet period comparison'],
        _ => const ['First vs second half'],
      },
      '${f.n} observed days',
    ];
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: const Text(
          'How we worked this out',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
        children: [
          // A link's detail is its statistics; a change's is shown above.
          if (f.q != null) Text(f.detail, style: small),
          for (final l in f.limitations)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('• $l', style: small),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in method)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: hx.surfaceContainer,
                    borderRadius: HxRadius.pillAll,
                    border: Border.all(color: hx.outlineVariant),
                  ),
                  child: Text(
                    m,
                    style: TextStyle(
                      color: hx.onSurfaceVariant,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
