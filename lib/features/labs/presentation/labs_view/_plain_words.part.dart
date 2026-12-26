part of '../labs_view.dart';

// Results in plain words: what moved, how much to trust it, and, folded away,
// how it was worked out. The q values and intervals stay in the PDF report.

/// The screen name of a support level. The stored values are matched in code,
/// so only what is shown changes.
String _supportLabel(String support) => switch (support) {
  'Descriptive change' => 'Change you logged',
  'Exploratory association' => 'Early sign',
  'Collecting data' => 'Need more days',
  'Inconclusive' => 'No link so far',
  _ => support,
};

/// Whether the two sides of a link rose and fell together.
bool _movedTogether(LabsFinding f) => f.intervalLow! + f.intervalHigh! > 0;

/// Under this the two sides of a link do not go together at all; above it they
/// do a little, and only more days can tell that from chance.
const _noLinkBelow = 0.3;

/// Two things compared: which way they moved, and how much to trust it.
(String headline, String sub) _linkText(LabsFinding f) {
  final days = '${f.n} days compared';
  if (f.support != 'Exploratory association') {
    return (_isUndecided(f) ? 'Too early to say' : 'No link so far', days);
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
    : _isUndecided(f)
    ? 'These two moved ${f.r! > 0 ? 'together' : 'opposite ways'} a little, '
          'but ${f.n} days are too few to rule out chance.'
    : 'We compared ${f.n} days. When one was higher, the other stayed about '
          'the same. That can change as you log more days.';

bool _isUndecided(LabsFinding f) => (f.r?.abs() ?? 0) >= _noLinkBelow;

/// What the dots of a link's chart are.
String _linkChartNote(LabsFinding f) =>
    'Each dot is one day: '
    '${labsMetricLabel(f.points.first.metric).toLowerCase()}, oldest on the '
    'left.';

/// How a number that nobody reads off a scale comes about.
String? _metricNote(LabsFinding f) =>
    switch (f.points.isEmpty ? null : f.points.first.metric) {
      'density' =>
        'The sets you ticked, divided by the minutes from Start to Finish. '
            'Rest counts too. A workout you forgot to finish makes the number '
            'too low.',
      'e1rm' =>
        'Worked out from your best set: the weight and how many times you '
            'lifted it. It is an estimate, not a tested maximum.',
      'training_minutes' =>
        'From Start to Finish, rest included. A workout you forgot to finish '
            'counts too long.',
      'rpe' => 'The average of how hard you said your sets felt, 1 to 10.',
      'advanced_fraction' =>
        'How many of your sets used a technique, such as drop sets or pause '
            'reps, out of all of them.',
      'superset_fraction' =>
        'How many of your sets were done in a superset, out of all of them.',
      _ => null,
    };

/// A link's method in plain sentences. The PDF report keeps the statistics.
List<String> _linkMethod(LabsFinding f) => [
  'We took the ${f.n} days that have both, and compared week by week, so one '
      'odd day decides nothing.',
  if (f.r case final r?)
    'How strongly they go together: ${r.toStringAsFixed(2)}. 0 is not at all, '
        '1 or −1 is completely.',
  'We compare many things at once and some match by accident, so a link has '
      'to be strong before we show it as one.',
  'Even a strong link does not show that one causes the other.',
];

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
    final isLink = f.q != null;
    final method = [
      if (!isLink)
        f.method == 'diet-period-descriptive-v1'
            ? 'Diet period comparison'
            : 'First vs second half',
      '${f.n} days',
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
          for (final l in isLink ? _linkMethod(f) : f.limitations)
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
