import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/features/legal/domain/legal_document.dart';
import 'package:herculex/features/legal/domain/legal_markdown.dart';

/// The parsed text of a [LegalDocument], read from the app bundle.
final legalDocumentProvider =
    FutureProvider.family<List<LegalBlock>, LegalDocument>((
      ref,
      document,
    ) async {
      final source = await rootBundle.loadString(document.assetPath);
      return parseLegalMarkdown(source);
    });
