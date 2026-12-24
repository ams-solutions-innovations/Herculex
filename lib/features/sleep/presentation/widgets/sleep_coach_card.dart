import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/glass_container.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/sleep/data/sleep_coach_service.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_intelligence_report.dart';
import 'package:herculex/features/sleep/presentation/widgets/sleep_section_title.dart';

/// Herculex AI putting the numbers on this page into words, on request. The
/// reply is checked against those numbers and kept for the session.
class SleepCoachCard extends ConsumerStatefulWidget {
  const SleepCoachCard({
    super.key,
    required this.report,
    required this.nightIso,
    required this.needHours,
  });

  final SleepIntelligenceReport report;
  final String nightIso;
  final double needHours;

  /// Whether there is anything to ask about.
  static bool shouldShow(SleepIntelligenceReport report) =>
      SleepCoachService.hasEnoughToAsk(report);

  @override
  ConsumerState<SleepCoachCard> createState() => _SleepCoachCardState();
}

class _SleepCoachCardState extends ConsumerState<SleepCoachCard> {
  /// The night a request is out for, so another night shows its own button.
  String? _askingFor;
  SleepCoachException? _failure;

  @override
  void didUpdateWidget(SleepCoachCard old) {
    super.didUpdateWidget(old);
    if (old.nightIso != widget.nightIso) _failure = null;
  }

  Future<void> _ask() async {
    final nightIso = widget.nightIso;
    // A reply that costs a request is kept even if the page closes first.
    final container = ProviderScope.containerOf(context, listen: false);
    final service = ref.read(sleepCoachServiceProvider);
    setState(() {
      _askingFor = nightIso;
      _failure = null;
    });
    SleepCoachReply? reply;
    SleepCoachException? failure;
    try {
      reply = await service.ask(widget.report, needHours: widget.needHours);
    } on SleepCoachException catch (error) {
      failure = error;
    } on Object {
      failure = const SleepCoachException(sleepCoachRetryMessage);
    }
    if (reply != null) {
      container.read(sleepCoachReplyProvider(nightIso).notifier).state = reply;
    }
    // The page may have closed or moved to another night while we waited.
    if (!mounted) return;
    setState(() {
      if (_askingFor == nightIso) _askingFor = null;
      if (widget.nightIso == nightIso) _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hx = context.hx;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: hx.onSurfaceVariant,
      fontSize: 11,
      height: 1.35,
    );
    final stored = ref.watch(sleepCoachReplyProvider(widget.nightIso));
    // Only a reply written from what the page says now is shown.
    final reply =
        stored != null &&
            stored.basis ==
                SleepCoachService.basisOf(
                  widget.report,
                  needHours: widget.needHours,
                )
        ? stored
        : null;
    final asking = _askingFor == widget.nightIso;

    return GlassContainer(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SleepSectionTitle('HERCULEX AI'),
          const SizedBox(height: 10),
          if (reply != null) ...[
            Text(
              reply.summary,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
            ),
            for (final line in reply.tonight) ...[
              const SizedBox(height: 10),
              _Line(
                icon: Icons.nightlight_round,
                color: hx.domainRecovery,
                text: line,
              ),
            ],
            for (final line in reply.nextTime) ...[
              const SizedBox(height: 10),
              _Line(
                icon: Icons.event_repeat_rounded,
                color: hx.secondary,
                text: line,
              ),
            ],
            const SizedBox(height: 12),
            Text('Herculex AI · based on the numbers above', style: muted),
          ] else
            Text(
              'Have Herculex AI put the numbers on this page into words.',
              style: muted,
            ),
          if (_failure != null) ...[
            const SizedBox(height: 10),
            Text(
              _failure!.message,
              key: const Key('sleep_coach_failure'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.hxWarningText,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (asking)
            Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text('Reading your numbers…', style: muted),
              ],
            )
          else if (_failure == null || _failure!.retryable)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('sleep_coach_ask'),
                onPressed: _ask,
                child: Text(
                  reply != null
                      ? 'Ask again'
                      : _failure != null
                      ? 'Try again'
                      : 'Ask Herculex AI',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 14, color: color),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
        ),
      ),
    ],
  );
}
