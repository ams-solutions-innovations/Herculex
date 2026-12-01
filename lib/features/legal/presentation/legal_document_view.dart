import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/design_system/components/components.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/legal/application/legal_document_providers.dart';
import 'package:herculex/features/legal/domain/legal_document.dart';
import 'package:herculex/features/legal/domain/legal_markdown.dart';

/// Reads a bundled [LegalDocument] in the app's own page shell.
///
/// Pushed with [route] rather than a router path: it opens from onboarding,
/// before an account exists, where router redirects would bounce it.
class LegalDocumentView extends ConsumerWidget {
  const LegalDocumentView({super.key, required this.document});

  final LegalDocument document;

  static Route<void> route(LegalDocument document) =>
      MaterialPageRoute(builder: (_) => LegalDocumentView(document: document));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocks = ref.watch(legalDocumentProvider(document));
    return HxScreenShell(
      title: document.title,
      children: blocks.when(
        data: (blocks) => [
          for (final block in blocks) _LegalBlockView(block),
          const SizedBox(height: HxSpace.x10),
        ],
        loading: () => const [
          Padding(
            padding: EdgeInsets.all(HxSpace.x8),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
        error: (error, _) => [HxLoadError(error)],
      ),
    );
  }
}

class _LegalBlockView extends StatelessWidget {
  const _LegalBlockView(this.block);

  final LegalBlock block;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final body = text.bodyMedium?.copyWith(height: 1.5);
    return switch (block) {
      LegalHeading(:final level, :final text) => Padding(
        padding: EdgeInsets.only(
          top: level == 1 ? HxSpace.x2 : HxSpace.x6,
          bottom: HxSpace.x2,
        ),
        child: _InlineText(
          text,
          style: switch (level) {
            1 => Theme.of(context).textTheme.headlineSmall,
            2 => Theme.of(context).textTheme.titleMedium,
            _ => Theme.of(context).textTheme.titleSmall,
          }?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      LegalParagraph(:final text) => Padding(
        padding: const EdgeInsets.only(bottom: HxSpace.x3),
        child: _InlineText(text, style: body),
      ),
      LegalListItem(:final text, :final marker) => Padding(
        padding: const EdgeInsets.only(bottom: HxSpace.x2, left: HxSpace.x1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: HxSpace.x6,
              child: Text(marker, style: body),
            ),
            Expanded(child: _InlineText(text, style: body)),
          ],
        ),
      ),
      LegalRule() => Padding(
        padding: const EdgeInsets.symmetric(vertical: HxSpace.x4),
        child: Divider(height: 1, color: context.hx.outlineVariant),
      ),
    };
  }
}

class _InlineText extends StatelessWidget {
  const _InlineText(this.source, {required this.style});

  final String source;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      style: style,
      children: [
        for (final run in parseLegalInline(source))
          TextSpan(
            text: run.text,
            style: run.bold
                ? const TextStyle(fontWeight: FontWeight.w700)
                : null,
          ),
      ],
    ),
  );
}
