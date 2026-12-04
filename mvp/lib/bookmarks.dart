import 'dart:convert';
import 'dart:io';

import 'manuscript_decoration.dart';
import 'manuscript_search.dart';
import 'workspace_preferences.dart';
import 'writing_position.dart';

typedef Bookmark = ({String id, String name, WritingPosition position});

/// Per library and work. Drafts and revisions are published by their own store.
class BookmarkShelf {
  BookmarkShelf(Directory root, String library, String work)
    : _file = WorkspacePreferences(root, library, work, prefix: 'bookmarks') {
    final data = _file.readRaw();
    if (data == null) return;
    try {
      if (jsonDecode(data) case {'version': 1, 'items': final List items}) {
        for (final item in items.take(1024)) {
          if (item case [final String id, final String name, final Object? raw]
              when id.isNotEmpty && id.length <= 128 && name.length <= 128) {
            if (WritingPosition.decode(raw) case final position?) {
              _items[id] = (id: id, name: name, position: position);
            }
          }
        }
      }
    } on FormatException {
      // A malformed bookmark file never affects opening the manuscript.
    }
  }

  final WorkspacePreferences _file;
  final _items = <String, Bookmark>{};
  final _pending = <String, ({String body, bool composing})>{};
  bool _dirty = false;
  Iterable<Bookmark> get items => _items.values;
  Bookmark? operator [](String id) => _items[id];

  void change(String id, Bookmark? value) {
    flush();
    final previous = _items[id];
    if (value == null) {
      _items.remove(id);
    } else {
      if (_items.length >= 1024 && previous == null) {
        throw const FormatException('しおりは作品ごとに1,024件まで登録できます。');
      }
      _items[id] = value;
    }
    try {
      _write();
    } catch (_) {
      if (previous == null) {
        _items.remove(id);
      } else {
        _items[id] = previous;
      }
      rethrow;
    }
  }

  void tracked(
    String doc,
    String before,
    String after,
    List<ManuscriptEdit>? edits, {
    required bool composing,
  }) {
    final affected = _items.values
        .where((item) => item.position.document == doc && item.position.valid)
        .toList();
    final pending = _pending[doc];
    if (affected.isEmpty) {
      if (pending != null) _pending[doc] = (body: after, composing: composing);
      return;
    }
    if (before == after && pending == null) return;
    if (before != after) {
      if (pending == null || !identical(before, pending.body)) {
        final fingerprint = searchFingerprint(before);
        for (final item in affected) {
          final position = item.position;
          _items[item.id] = (
            id: item.id,
            name: item.name,
            position: position.fingerprint == fingerprint
                ? position.follow(edits)
                : position.review,
          );
        }
      } else {
        for (final item in affected) {
          _items[item.id] = (
            id: item.id,
            name: item.name,
            position: item.position.follow(edits),
          );
        }
      }
      _dirty = true;
    }
    _pending[doc] = (body: after, composing: composing);
  }

  void flush() {
    if (!_dirty) return;
    // Keep the previously published snapshot while an IME transaction is open.
    if (_pending.values.any((p) => p.composing)) return;
    final hashes = {
      for (final entry in _pending.entries)
        entry.key: searchFingerprint(entry.value.body),
    };
    for (final item in _items.values.toList()) {
      final point = item.position;
      final hash = hashes[point.document];
      if (hash != null && point.valid) {
        _items[item.id] = (
          id: item.id,
          name: item.name,
          position: point.withFingerprint(hash),
        );
      }
    }
    _pending.clear();
    _write();
    _dirty = false;
  }

  void _write() => _file.write(
    jsonEncode({
      'version': 1,
      'items': [
        for (final item in _items.values)
          [item.id, item.name, item.position.encode()],
      ],
    }),
  );
}
