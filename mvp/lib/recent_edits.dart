import 'manuscript_decoration.dart';
import 'manuscript_search.dart';
import 'writing_position.dart';

typedef RecentLocation = ({WritingPosition position, DateTime time});

class _EditMoment {
  _EditMoment(this.document, this.offset, this.time);
  final String document;
  int offset;
  final DateTime time;
  WritingPosition? point;
  bool invalid = false;

  void follow(List<ManuscriptEdit>? edits) {
    if (invalid) return;
    if (edits == null) {
      invalid = true;
    } else if (point case final previous?) {
      final next = previous.follow(edits);
      point = next;
      offset = next.offset;
      invalid = !next.valid;
    } else {
      for (final edit in edits) {
        if (edit.end <= offset) {
          offset += edit.inserted.length - (edit.end - edit.start);
        } else if (edit.start <= offset) {
          invalid = true;
          break;
        }
      }
    }
  }
}

/// One bounded history per work for the current program session.
class RecentEdits {
  static const limit = 30;
  final _moments = <_EditMoment>[];
  final _pending = <String, ({String text, bool composing})>{};
  int cursor = -1;

  int get length => _moments.length;

  RecentLocation? operator [](int index) {
    if (index < 0 || index >= _moments.length) return null;
    final entry = _moments[index];
    final point = entry.point;
    if (entry.invalid || point == null) return null;
    return (position: point, time: entry.time);
  }

  void changed(
    String doc,
    String before,
    String after,
    List<ManuscriptEdit>? edits, {
    required int caret,
    required bool composing,
    required bool record,
    required DateTime time,
  }) {
    final pending = _pending[doc];
    if (!record && pending == null && before == after) return;
    if (record && cursor > 0) _moments.removeRange(0, cursor);
    final previousOffset = _moments.firstOrNull?.offset;
    if (before != after) {
      String? fingerprint;
      for (final entry in _moments) {
        if (entry.document != doc || entry.invalid) continue;
        if (pending == null && entry.point != null) {
          fingerprint ??= searchFingerprint(before);
          if (entry.point!.fingerprint != fingerprint) {
            entry.invalid = true;
            continue;
          }
        } else if (pending != null && !identical(pending.text, before)) {
          entry.invalid = true;
          continue;
        }
        entry.follow(edits);
      }
    }
    if (record) {
      cursor = -1;
      final head = _moments.firstOrNull;
      final offset = caret.clamp(0, after.length);
      final near =
          head != null &&
          head.document == doc &&
          previousOffset != null &&
          time.difference(head.time).abs() <= const Duration(seconds: 2) &&
          _sameLineNearby(
            after,
            head.invalid ? previousOffset : head.offset,
            offset,
          );
      if (near) _moments.removeAt(0);
      _moments.insert(0, _EditMoment(doc, offset, time));
      if (_moments.length > limit) _moments.removeLast();
    }
    if (pending != null ||
        _moments.any((item) => item.document == doc && !item.invalid)) {
      _pending[doc] = (text: after, composing: composing);
    }
  }

  static bool _sameLineNearby(String text, int left, int right) {
    var from = left <= right ? left : right;
    final to = left <= right ? right : left;
    if (from < 0 || to > text.length || to - from > 64) return false;
    while (from < to) {
      final unit = text.codeUnitAt(from++);
      if (unit == 10 || unit == 13) return false;
    }
    return true;
  }

  void checkpoint() {
    for (final doc in _pending.keys.toList()) {
      final value = _pending[doc]!;
      if (value.composing) continue;
      _pending.remove(doc);
      final body = value.text;
      String? version;
      for (final entry in _moments) {
        if (entry.document != doc || entry.invalid) continue;
        version ??= searchFingerprint(body);
        entry.point =
            entry.point?.withFingerprint(version) ??
            WritingPosition.at(doc, body, entry.offset, version);
      }
    }
  }

  void releasePending() {
    checkpoint();
    for (final entry in _moments) {
      if (_pending.containsKey(entry.document)) entry.invalid = true;
    }
    _pending.clear();
  }

  Iterable<int> steps(int direction) sync* {
    if (direction != -1 && direction != 1) return;
    if (direction < 0 && cursor < 1) return;
    for (var i = cursor + direction; i >= 0 && i < length; i += direction) {
      if (this[i] != null) yield i;
    }
  }
}
