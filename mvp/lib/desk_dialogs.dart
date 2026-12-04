// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_l10n.dart';
import 'store.dart';

class NameDialog extends StatefulWidget {
  const NameDialog(this.label, this.initial, {super.key});
  final String label, initial;
  @override
  State<NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<NameDialog> {
  late final TextEditingController value = TextEditingController(
    text: widget.initial,
  );
  void submit() {
    if (value.text.trim().isNotEmpty) Navigator.pop(context, value.text);
  }

  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    return AlertDialog(
      title: Text(widget.label),
      content: TextField(
        controller: value,
        autofocus: true,
        onSubmitted: (_) => submit(),
        decoration: InputDecoration(labelText: l10n.commonName),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(onPressed: submit, child: Text(l10n.commonConfirm)),
      ],
    );
  }
}

class TemplateDialog extends StatefulWidget {
  const TemplateDialog(this.original, {super.key});
  final List<String> original;
  @override
  State<TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<TemplateDialog> {
  late List<String> entries = [...widget.original];
  Future<void> change([int? index]) async {
    final l10n = l10nOf(context);
    final text = await showDialog<String>(
      context: context,
      builder: (_) => NameDialog(
        index == null ? l10n.dialogAddCategory : l10n.dialogRenameCategory,
        index == null ? '' : entries[index],
      ),
    );
    if (text == null || !mounted) return;
    setState(() {
      if (index == null) {
        entries.add(text);
      } else {
        entries[index] = text;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    return AlertDialog(
      title: Text(l10n.dialogDefaultCategoriesTitle),
      content: SizedBox(
        width: 400,
        height: 400,
        child: ListView(
          children: [
            for (final (index, name) in entries.indexed)
              ListTile(
                dense: true,
                onTap: () => change(index),
                title: Text(name),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: l10n.commonMoveUp,
                      onPressed: index == 0
                          ? null
                          : () => setState(() {
                              entries.removeAt(index);
                              entries.insert(index - 1, name);
                            }),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      tooltip: l10n.commonDelete,
                      onPressed: () => setState(() => entries.removeAt(index)),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ],
                ),
              ),
            TextButton.icon(
              onPressed: () => change(),
              icon: const Icon(Icons.add),
              label: Text(l10n.dialogAddCategory),
            ),
            TextButton(
              onPressed: () => setState(() => entries = [...standardFolders]),
              child: Text(l10n.buttonResetToDefault),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, entries),
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
