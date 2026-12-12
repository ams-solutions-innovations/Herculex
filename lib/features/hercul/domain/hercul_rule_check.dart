import 'package:herculex/features/hercul/domain/hercul_context.dart';
import 'package:herculex/features/hercul/domain/hercul_rule.dart';
import 'package:intl/intl.dart';

/// The founder's verdict on a rule's copy, collected before it is rewritten.
enum RuleMark { keep, fix, kill }

/// One thing a rule asked for, with what this phone's data answered.
class RuleClause {
  final String description;
  final String actual;

  /// Null when there was no value to compare — no data, or withheld.
  final bool? met;

  const RuleClause({
    required this.description,
    required this.actual,
    required this.met,
  });

  /// Every condition of [rule], then every `requires` signal that is missing.
  static List<RuleClause> of(HerculRule rule, HerculContext context) => [
    for (final condition in rule.when) _condition(condition, context),
    for (final signal in rule.requires)
      if (!context.has(signal) && !context.series.containsKey(signal))
        RuleClause(
          description: 'needs $signal',
          actual: _missing(context, signal, null),
          met: null,
        ),
  ];

  static RuleClause _condition(HerculCondition c, HerculContext context) {
    final subject = c.arg == null ? c.signal : '${c.signal}:${c.arg}';
    final number = context.number(c.signal, c.arg);
    final actual = c.text != null
        ? context.label(c.signal)
        : (number == null ? null : _trim(number));
    final target = c.text ?? (c.value == null ? '?' : _trim(c.value!));
    final upper = c.upper == null ? '' : '..${_trim(c.upper!)}';
    return RuleClause(
      description: '$subject ${c.op.id} $target$upper',
      actual: actual ?? _missing(context, c.signal, c.arg),
      met: c.evaluate(context),
    );
  }

  static String _missing(HerculContext context, String signal, String? arg) {
    final reason =
        (arg == null ? null : context.withheld['$signal:$arg']) ??
        context.withheld[signal];
    return reason == null ? 'no data' : 'withheld: $reason';
  }

  static String _trim(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

/// One rule, evaluated for the founder's rule check.
class RuleCheck {
  final HerculRule rule;
  final List<RuleClause> clauses;

  /// Whether the rule's trigger holds, cooldown aside.
  final bool matched;
  final bool coolingDown;

  /// The copy as it would be shown, with this phone's numbers in it.
  final String text;

  const RuleCheck({
    required this.rule,
    required this.clauses,
    required this.matched,
    required this.coolingDown,
    required this.text,
  });

  String get verdict {
    if (!matched) return 'not matched';
    return coolingDown ? 'matched (cooling down)' : 'matched';
  }
}

/// The plain-text dump the founder copies out and sends back.
String ruleCheckReport({
  required List<RuleCheck> checks,
  required Map<String, RuleMark> marks,
  required DateTime generatedAt,
  List<String> heartRateLines = const [],
}) {
  int count(RuleMark mark) =>
      checks.where((c) => marks[c.rule.id] == mark).length;
  final domains = {for (final c in checks) c.rule.domain};
  final buffer = StringBuffer()
    ..writeln(
      'Hercul rule check '
      '${DateFormat('yyyy-MM-dd HH:mm').format(generatedAt)}',
    )
    ..writeln(
      '${checks.length} rules, ${checks.where((c) => c.matched).length} '
      'matched. Marked: ${count(RuleMark.keep)} keep, '
      '${count(RuleMark.fix)} fix, ${count(RuleMark.kill)} kill.',
    );
  for (final domain in domains) {
    buffer
      ..writeln()
      ..writeln('## ${domain.name}');
    for (final check in checks.where((c) => c.rule.domain == domain)) {
      final mark = marks[check.rule.id]?.name.toUpperCase() ?? 'unmarked';
      buffer.writeln('${check.rule.id} [$mark] ${check.verdict}');
      for (final clause in check.clauses) {
        buffer.writeln('  ${clause.description} -> ${clause.actual}');
      }
      buffer.writeln('  "${check.text}"');
    }
  }
  if (heartRateLines.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('## Heart rate check');
    heartRateLines.forEach(buffer.writeln);
  }
  return buffer.toString();
}
