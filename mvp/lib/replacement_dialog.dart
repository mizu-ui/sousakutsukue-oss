// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_l10n.dart';
import 'store.dart';

String localizeReplacementBlocked(
  AppLocalizations l10n,
  ReplacementBlocked error,
) => switch (error.code) {
  'empty_search' => l10n.replaceBlockedEmptySearch,
  'same_text' => l10n.replaceBlockedSameText,
  'invalid_unicode' => l10n.replaceBlockedInvalidUnicode,
  'mid_grapheme' => l10n.replaceBlockedMidGrapheme(error.documentName ?? ''),
  'has_draft' => l10n.replaceBlockedHasDraft(error.documentName ?? ''),
  'link_overlap' => l10n.replaceBlockedLinkOverlap(error.documentName ?? ''),
  'link_boundary' => l10n.replaceBlockedLinkBoundary(error.documentName ?? ''),
  'doc_changed' => l10n.replaceBlockedDocChanged,
  'history_changed' => l10n.replaceBlockedHistoryChanged,
  _ => error.message,
};

class ReplacementDialog extends StatefulWidget {
  const ReplacementDialog({
    required this.document,
    required this.preview,
    super.key,
  });

  final String? document;
  final ReplacementPlan Function(
    String search,
    String replacement,
    String? document,
  )
  preview;

  @override
  State<ReplacementDialog> createState() => _ReplacementDialogState();
}

class _ReplacementDialogState extends State<ReplacementDialog> {
  final _search = TextEditingController();
  final _replacement = TextEditingController();
  late bool _wholeWork = widget.document == null;
  ReplacementPlan? _plan;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    _replacement.dispose();
    super.dispose();
  }

  void _invalidate() {
    _plan = null;
    _error = null;
  }

  bool get _composing => [_search, _replacement].any(
    (field) =>
        field.value.composing.isValid && !field.value.composing.isCollapsed,
  );

  void _preview() {
    final l10n = l10nOf(context);
    _invalidate();
    if (_composing) {
      setState(() => _error = l10n.replaceImeError);
      return;
    }
    FocusScope.of(context).unfocus();
    try {
      _plan = widget.preview(
        _search.text,
        _replacement.text,
        _wholeWork ? null : widget.document,
      );
    } on ReplacementBlocked catch (error) {
      _error = localizeReplacementBlocked(l10n, error);
    } catch (_) {
      _error = l10n.replacePreviewFailed;
    }
    setState(() {});
  }

  Future<void> _confirm(ReplacementPlan plan) async {
    final l10n = l10nOf(context);
    if (_composing) {
      setState(() => _error = l10n.replaceImeError);
      return;
    }
    final verb = _replacement.text.isEmpty
        ? l10n.replaceVerbDelete
        : l10n.replaceVerbReplace;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final dl10n = l10nOf(context);
        return AlertDialog(
          title: Text(dl10n.replaceConfirmTitle(verb)),
          content: Text(
            '${dl10n.replaceConfirmBody(plan.changes.length, plan.count, verb)}'
            '${plan.notationWarnings.isEmpty ? '' : dl10n.replaceConfirmNotationWarning}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(dl10n.commonBack),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(dl10n.replaceConfirmExecute(verb)),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) Navigator.pop(context, plan);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    final plan = _plan;
    final height = (MediaQuery.sizeOf(context).height * .55).clamp(
      180.0,
      470.0,
    );
    return AlertDialog(
      title: Text(l10n.deskReplaceTooltip),
      content: SizedBox(
        width: 560,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView.builder(
                itemCount: 1 + (plan?.changes.length ?? 0),
                itemBuilder: (context, index) {
                  if (index > 0) {
                    final change = plan!.changes[index - 1];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.replaceDocHitCount(change.count, change.name),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            l10n.replaceBeforePrefix(
                              _excerpt(change.before, change.firstOffset),
                            ),
                          ),
                          Text(
                            l10n.replaceAfterPrefix(
                              _excerpt(change.after, change.firstOffset),
                            ),
                          ),
                          if (plan.notationWarnings[change.id]
                              case final count?)
                            Text(
                              l10n.replaceNotationWarningCount(count),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _search,
                        minLines: 1,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: l10n.replaceSearchLabel,
                        ),
                        onChanged: (_) => setState(_invalidate),
                      ),
                      TextField(
                        controller: _replacement,
                        minLines: 1,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: l10n.replaceReplacementLabel,
                        ),
                        onChanged: (_) => setState(_invalidate),
                      ),
                      DropdownButton<bool>(
                        isExpanded: true,
                        value: _wholeWork,
                        items: [
                          if (widget.document != null)
                            DropdownMenuItem(
                              value: false,
                              child: Text(l10n.replaceScopeCurrentDoc),
                            ),
                          DropdownMenuItem(
                            value: true,
                            child: Text(l10n.replaceScopeWholeWork),
                          ),
                        ],
                        onChanged: (value) => setState(() {
                          _wholeWork = value!;
                          _invalidate();
                        }),
                      ),
                      if (_error case final error?)
                        Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      if (plan != null)
                        Text(
                          '${l10n.replaceSummaryCounts(plan.changes.length, plan.count)}'
                          '${plan.count == 0 ? '' : l10n.replaceSummaryFirstMatchNote}',
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonClose),
        ),
        OutlinedButton(
          onPressed: _preview,
          child: Text(l10n.replacePreviewButton),
        ),
        FilledButton(
          onPressed: plan == null || plan.changes.isEmpty
              ? null
              : () => _confirm(plan),
          child: Text(l10n.replaceReviewButton),
        ),
      ],
    );
  }
}

String _excerpt(String text, int offset) {
  var start = (offset - 24).clamp(0, text.length);
  var end = (offset + 72).clamp(0, text.length);
  bool lowSurrogate(int index) {
    final unit = text.codeUnitAt(index);
    return unit >= 0xdc00 && unit <= 0xdfff;
  }

  if (start > 0 && start < text.length && lowSurrogate(start)) start--;
  if (end < text.length && lowSurrogate(end)) end++;
  return '${start == 0 ? '' : '…'}${text.substring(start, end)}'
      '${end == text.length ? '' : '…'}';
}

Future<int?> showManuscriptHistory(
  BuildContext context,
  Store store,
  String document,
  int current,
) {
  final history = store.manuscriptHistory(document);
  return showDialog<int>(
    context: context,
    builder: (context) {
      final l10n = l10nOf(context);
      return AlertDialog(
        title: Text(l10n.menuDocumentHistory),
        content: SizedBox(
          width: 520,
          height: 330,
          child: ListView.builder(
            itemCount: history.length,
            itemBuilder: (context, index) {
              final entry = history[index];
              return ListTile(
                title: Text(
                  entry.revision == current
                      ? l10n.historyRevisionCurrentLabel(entry.revision)
                      : l10n.historyRevisionLabel(entry.revision),
                ),
                subtitle: Text(entry.created),
                onTap: () async {
                  final version = store.manuscriptVersion(
                    document,
                    entry.revision,
                  );
                  final restore = await showDialog<bool>(
                    context: context,
                    builder: (context) {
                      final dl10n = l10nOf(context);
                      return AlertDialog(
                        title: Text(
                          dl10n.historyRevisionBodyTitle(entry.revision),
                        ),
                        content: SizedBox(
                          width: 520,
                          height: 300,
                          child: SingleChildScrollView(
                            child: SelectableText(version.body ?? ''),
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(dl10n.commonBack),
                          ),
                          if (entry.revision != current)
                            FilledButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: Text(dl10n.historyRestoreAsNewRevision),
                            ),
                        ],
                      );
                    },
                  );
                  if (restore == true && context.mounted) {
                    Navigator.pop(context, entry.revision);
                  }
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonClose),
          ),
        ],
      );
    },
  );
}
