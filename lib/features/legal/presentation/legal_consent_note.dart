import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/legal/domain/legal_document.dart';
import 'package:herculex/features/legal/presentation/legal_document_view.dart';

/// "By continuing you agree to the Terms and Privacy Policy." under every
/// sign-up surface, with both names opening the bundled document.
class LegalConsentNote extends StatefulWidget {
  const LegalConsentNote({super.key});

  @override
  State<LegalConsentNote> createState() => _LegalConsentNoteState();
}

class _LegalConsentNoteState extends State<LegalConsentNote> {
  late final _terms = TapGestureRecognizer()
    ..onTap = () => _open(LegalDocument.terms);
  late final _privacy = TapGestureRecognizer()
    ..onTap = () => _open(LegalDocument.privacy);

  void _open(LegalDocument document) =>
      Navigator.of(context).push(LegalDocumentView.route(document));

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final base = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: hx.onSurfaceVariant);
    final link = base?.copyWith(
      color: hx.primaryText,
      decoration: TextDecoration.underline,
      decorationColor: hx.primaryText,
    );
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          const TextSpan(text: 'By continuing you agree to the '),
          TextSpan(text: 'Terms', style: link, recognizer: _terms),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
