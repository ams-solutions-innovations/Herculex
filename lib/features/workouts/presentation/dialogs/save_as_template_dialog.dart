import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/core/notifications/app_notice.dart';
import 'package:herculex/features/workouts/application/workouts_providers.dart';
import 'package:herculex/features/workouts/presentation/views/template_builder_view.dart';

/// Asks for a name (prefilled with the workout's own) and saves the logged
/// workout as a template, opening the editor when asked to. Works for any session that has exercises, imported
/// Hevy workouts included.
Future<void> saveWorkoutAsTemplate(
  BuildContext context,
  WidgetRef ref, {
  required int sessionId,
  required String suggestedName,
}) async {
  final answer = await showDialog<_Answer>(
    context: context,
    builder: (_) => _SaveAsTemplateDialog(suggestedName: suggestedName),
  );
  if (answer == null || !context.mounted) return;
  final name = answer.name;
  try {
    final id = await ref
        .read(templatesRepositoryProvider)
        .saveSessionAsTemplate(sessionId, name);
    if (!context.mounted) return;
    AppNotice.show(context, 'Saved “$name” to your templates.');
    if (!answer.edit) return;
    final saved = await ref.read(templatesRepositoryProvider).template(id);
    if (!context.mounted) return;
    await TemplateBuilderView.show(context, existing: saved);
  } catch (error, stack) {
    debugPrint('Could not save workout as template: $error\n$stack');
    if (context.mounted) {
      AppNotice.show(
        context,
        'Could not save the template. Please try again.',
        kind: AppNoticeKind.error,
      );
    }
  }
}

typedef _Answer = ({String name, bool edit});

class _SaveAsTemplateDialog extends StatefulWidget {
  const _SaveAsTemplateDialog({required this.suggestedName});

  final String suggestedName;

  @override
  State<_SaveAsTemplateDialog> createState() => _SaveAsTemplateDialogState();
}

class _SaveAsTemplateDialogState extends State<_SaveAsTemplateDialog> {
  late final _controller = TextEditingController(text: widget.suggestedName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit({bool edit = false}) {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, (name: name, edit: edit));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save as template'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(labelText: 'Template name'),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _controller.text.trim().isEmpty
              ? null
              : () => _submit(edit: true),
          child: const Text('Save and edit'),
        ),
        TextButton(
          onPressed: _controller.text.trim().isEmpty ? null : _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
