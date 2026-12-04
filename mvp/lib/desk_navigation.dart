part of 'main.dart';

extension _DeskWritingNavigation on _DeskState {
  (String, String)? get _recentScope =>
      work == null ? null : (widget.library.filename, work!);

  RecentEdits? get _existingRecent => _recentByWork[_recentScope];

  bool _openRecent(RecentEdits history, int index) {
    if (history[index] case final visit?) {
      final point = visit.position;
      final body = store.searchableBody(
        work!,
        point.document,
        session: _openSearchBody,
      );
      if (body == null || !point.matches(body)) return false;
      if (jumpTo(point.document, writingPosition: point)) {
        history.cursor = index;
      }
      return true;
    }
    return false;
  }

  void _moveRecent(int direction) {
    if (editor?.composing == true) return;
    final history = _existingRecent;
    history?.checkpoint();
    if (history != null) {
      for (final index in history.steps(direction)) {
        if (_openRecent(history, index)) return;
      }
    }
    say(l10nOf(context).msgNoEditPosToMove);
  }

  Future<void> _previousEdit() async => _moveRecent(1);
  Future<void> _nextEdit() async => _moveRecent(-1);

  Future<void> _showRecent() async {
    if (editor?.composing == true) return;
    final history = _existingRecent;
    if (history == null) {
      say(l10nOf(context).msgNoRecentEditPos);
      return;
    }
    history.checkpoint();
    final titles = {
      for (final title in documentTitles(visibleNodes())) title.id: title.name,
    };
    final selection = await showDialog<int>(
      context: context,
      builder: (context) {
        final l10n = l10nOf(context);
        return AlertDialog(
          title: Text(l10n.menuRecentEditPos),
          content: SizedBox(
            width: 460,
            height: 320,
            child: ListView.builder(
              itemCount: history.length,
              itemBuilder: (context, index) {
                final visit = history[index];
                final point = visit?.position;
                final title = titles[point?.document];
                return ListTile(
                  key: ValueKey(('recent-edit', index)),
                  title: Text(title ?? l10n.msgPositionUnknown),
                  subtitle: point == null
                      ? null
                      : Text(
                          'UTF-16 ${point.offset} · ${point.excerpt}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                  onTap: title == null
                      ? null
                      : () => Navigator.pop(context, index),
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
    if (mounted &&
        selection != null &&
        identical(_existingRecent, history) &&
        editor?.composing != true &&
        !_openRecent(history, selection)) {
      say(l10nOf(context).msgCheckPosition);
    }
  }

  Future<void> _openTitlePalette() async {
    final scope = work;
    if (scope == null || editor?.composing == true) return;
    final source = store;
    final left = _leftNavigationView;
    final titles = documentTitles(visibleNodes());
    final choice = await showDialog<TitleChoice>(
      context: context,
      builder: (_) => TitlePalette(titles),
    );
    if (!mounted ||
        choice == null ||
        work != scope ||
        !identical(store, source) ||
        editor?.composing == true)
      return;
    final location = source.references.locate(choice.document);
    if (location?.node['work'] != scope) {
      say(l10nOf(context).msgCannotOpenDocument);
      return;
    }
    if (choice.reference) {
      _openNavigationReference(choice.document, left);
    } else {
      selectNode(location!.node, showWriting: !_navigationCanSplit);
    }
  }

  bool get _navigationCanSplit {
    final width = MediaQuery.sizeOf(context).width;
    return _canSplit(width - (width >= 740 ? _DeskState._treeWidth + 1 : 0));
  }

  (String, double)? get _leftNavigationView => switch (_tabs[_activeTab]) {
    final tab? => (tab.id, tab.scroll),
    null => null,
  };

  void _openNavigationReference(
    String id,
    (String, double)? left, {
    SearchHit? hit,
    bool temporary = false,
  }) {
    _deskFocus.requestFocus();
    _openReference(id, hit: hit, temporaryHighlight: temporary);
    if (left case (final writing, final pixels) when writing == _activeTab) {
      _tabs[writing]?.scroll = pixels;
      _fieldKeys[writing]?.currentState?.restoreScroll(pixels);
    }
  }

  BookmarkShelf? get _bookmarkShelf {
    final scope = work;
    if (scope == null) return null;
    return _bookmarks ??= BookmarkShelf(
      widget.library.directory,
      widget.library.filename,
      scope,
    );
  }

  void _trackNavigableEdits(
    Manuscript manuscript,
    TextEditingValue before,
    TextEditingValue after,
    List<ManuscriptEdit>? edits,
    bool recordPosition,
  ) {
    final composing =
        after.isComposingRangeValid && !after.composing.isCollapsed;
    _bookmarkShelf?.tracked(
      manuscript.id,
      before.text,
      after.text,
      edits,
      composing: composing,
    );
    if (_recentScope case final scope?) {
      final history = recordPosition
          ? _recentByWork.putIfAbsent(scope, RecentEdits.new)
          : _recentByWork[scope];
      history?.changed(
        manuscript.id,
        before.text,
        after.text,
        edits,
        caret: after.selection.extentOffset,
        composing: composing,
        record: recordPosition,
        time: DateTime.now(),
      );
    }
    _queueWorkspace();
  }

  void _flushBookmarks() {
    try {
      _bookmarks?.flush();
    } on FileSystemException {
      // Metadata publication must not affect existing save guards.
    } on FormatException {
      // Keep the previous published checkpoint if this update is oversized.
    }
  }

  WritingPosition _point(Manuscript editor) {
    final body = editor.controller.text;
    return WritingPosition.at(
      editor.id,
      body,
      editor.controller.selection.extentOffset,
      searchFingerprint(body),
    );
  }

  Future<String?> _bookmarkName(String title, {String initial = ''}) =>
      showDialog<String>(
        context: context,
        builder: (_) => BookmarkNameDialog(title, initial: initial),
      );

  Future<void> _addBookmark() async {
    final current = editor;
    final shelf = _bookmarkShelf;
    if (current == null || shelf == null || current.composing) return;
    final position = _point(current);
    final name = await _bookmarkName(l10nOf(context).menuAddBookmark);
    if (!mounted ||
        name == null ||
        current != editor ||
        shelf != _bookmarkShelf)
      return;
    if (!position.matches(current.controller.text)) {
      say(l10nOf(context).msgBodyChangedRecheckBookmark);
      return;
    }
    final id = newId();
    _saveBookmark(shelf, id, (id: id, name: name, position: position));
  }

  void _saveBookmark(BookmarkShelf shelf, String id, Bookmark? bookmark) {
    try {
      shelf.change(id, bookmark);
    } on FileSystemException {
      say(l10nOf(context).msgBookmarkWriteFailed);
    } on FormatException catch (error) {
      say(error.message);
    }
  }

  Future<void> _showBookmarks() async {
    if (editor?.composing == true || work == null) return;
    final shelf = _bookmarkShelf!;
    _flushBookmarks();
    final current = editor;
    final left = _leftNavigationView;
    final titles = {
      for (final node in visibleNodes())
        if (node['kind'] == 'document')
          node['id'] as String: node['name'] as String,
    };
    final result = await showBookmarks(
      context,
      shelf.items,
      titles,
      current: current?.id,
      currentBody: current?.controller.text,
      fingerprint: current == null
          ? null
          : searchFingerprint(current.controller.text),
    );
    if (!mounted ||
        result == null ||
        shelf != _bookmarkShelf ||
        editor?.composing == true)
      return;
    final (mark, action) = result;
    final point = mark.position;
    switch (action) {
      case BookmarkAction.edit:
        jumpTo(point.document, writingPosition: point);
      case BookmarkAction.reference:
        final body = store.searchableBody(
          work!,
          point.document,
          session: _openSearchBody,
        );
        if (body == null || !point.matches(body)) {
          say(l10nOf(context).msgCheckPosition);
          return;
        }
        _openNavigationReference(
          point.document,
          left,
          temporary: true,
          hit: (
            work: work!,
            document: (id: point.document, title: titles[point.document] ?? ''),
            version: point.fingerprint,
            range: (start: point.start, end: point.end),
            match: body.substring(point.start, point.end),
            before: '',
            after: '',
          ),
        );
      case BookmarkAction.rename:
        final name = await _bookmarkName(
          l10nOf(context).dialogRenameBookmark,
          initial: mark.name,
        );
        if (mounted && name != null && shelf == _bookmarkShelf) {
          _saveBookmark(shelf, mark.id, (
            id: mark.id,
            name: name,
            position: point,
          ));
        }
      case BookmarkAction.reset:
        if (editor case final active?) {
          _saveBookmark(shelf, mark.id, (
            id: mark.id,
            name: mark.name,
            position: _point(active),
          ));
        }
      case BookmarkAction.delete:
        _saveBookmark(shelf, mark.id, null);
    }
  }
}
