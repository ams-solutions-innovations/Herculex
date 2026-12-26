import 'package:flutter/material.dart';
import 'package:herculex/design_system/tokens/tokens.dart';

/// What to do with the changes when the template editor closes.
enum TemplateExit { save, discard }

/// Asks before the template editor closes with changes in it. Null means the
/// user stays. A new template ([isNew]) goes away when it is discarded.
Future<TemplateExit?> askTemplateExit(
  BuildContext context, {
  required bool isNew,
}) => showDialog<TemplateExit>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(isNew ? 'Save this template?' : 'Save your changes?'),
    content: Text(
      isNew
          ? 'Discard deletes the template you just made.'
          : 'Discard puts the template back as it was.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Keep editing'),
      ),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: context.hx.danger),
        onPressed: () => Navigator.pop(context, TemplateExit.discard),
        child: const Text('Discard'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, TemplateExit.save),
        child: const Text('Save'),
      ),
    ],
  ),
);
