// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_l10n.dart';
import 'bookmarks.dart';

enum BookmarkAction { edit, reference, rename, reset, delete }

Future<(Bookmark, BookmarkAction)?> showBookmarks(
  BuildContext context,
  Iterable<Bookmark> values,
  Map<String, String> titles, {
  required String? current,
  required String? currentBody,
  required String? fingerprint,
}) {
  final items = values.toList();
  return showDialog<(Bookmark, BookmarkAction)>(
    context: context,
    builder: (context) {
      final l10n = l10nOf(context);
      return AlertDialog(
        title: Text(l10n.menuBookmarkList),
        content: SizedBox(
          width: 540,
          height: 360,
          child: items.isEmpty
              ? Center(child: Text(l10n.bookmarkEmpty))
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final position = item.position;
                    final title = titles[position.document];
                    final usable =
                        title != null &&
                        position.valid &&
                        (position.document != current ||
                            currentBody != null &&
                                position.matches(
                                  currentBody,
                                  version: fingerprint,
                                ));
                    final status = !usable
                        ? l10n.bookmarkStatusCheck
                        : position.document == current
                        ? l10n.bookmarkStatusValid
                        : l10n.bookmarkStatusVerifyOnJump;
                    final name = item.name.isEmpty
                        ? '${title ?? l10n.bookmarkDeletedDoc} · ${position.offset}'
                        : item.name;
                    return ListTile(
                      key: ValueKey(('bookmark', item.id)),
                      title: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${title ?? l10n.bookmarkNoDoc} · UTF-16 ${position.offset} · $status\n${position.excerpt}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: usable
                          ? () => Navigator.pop(context, (
                              item,
                              BookmarkAction.edit,
                            ))
                          : null,
                      trailing: PopupMenuButton<BookmarkAction>(
                        tooltip: l10n.bookmarkActionsTooltip(name),
                        onSelected: (action) =>
                            Navigator.pop(context, (item, action)),
                        itemBuilder: (_) => [
                          if (usable) ...[
                            PopupMenuItem(
                              value: BookmarkAction.edit,
                              child: Text(l10n.bookmarkOpenInEditor),
                            ),
                            PopupMenuItem(
                              value: BookmarkAction.reference,
                              child: Text(l10n.bookmarkOpenInReference),
                            ),
                          ],
                          PopupMenuItem(
                            value: BookmarkAction.rename,
                            child: Text(l10n.commonRename),
                          ),
                          if (current != null)
                            PopupMenuItem(
                              value: BookmarkAction.reset,
                              child: Text(l10n.bookmarkResetToCurrent),
                            ),
                          PopupMenuItem(
                            value: BookmarkAction.delete,
                            child: Text(l10n.commonDelete),
                          ),
                        ],
                      ),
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

class BookmarkNameDialog extends StatefulWidget {
  const BookmarkNameDialog(this.title, {this.initial = '', super.key});
  final String title, initial;

  @override
  State<BookmarkNameDialog> createState() => _BookmarkNameDialogState();
}

class _BookmarkNameDialogState extends State<BookmarkNameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _name.text.trim();
    if (value.length <= 128 &&
        (!_name.value.isComposingRangeValid ||
            _name.value.composing.isCollapsed)) {
      Navigator.pop(context, value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('bookmark-name'),
        controller: _name,
        autofocus: true,
        maxLength: 80,
        decoration: InputDecoration(labelText: l10n.bookmarkNameOptional),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.commonSave)),
      ],
    );
  }
}
