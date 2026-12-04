import 'package:characters/characters.dart';

import 'manuscript_decoration.dart';
import 'manuscript_search.dart';

class WritingPosition {
  const WritingPosition(
    this.document,
    this.start,
    this.end,
    this.trailing,
    this.fingerprint,
    this.excerpt, {
    this.valid = true,
  });
  final String document;
  final int start, end;
  final bool trailing;
  final String fingerprint, excerpt;
  final bool valid;
  int get offset => trailing ? end : start;

  factory WritingPosition.at(
    String document,
    String body,
    int offset,
    String fingerprint,
  ) {
    if (body.isEmpty)
      return WritingPosition(document, 0, 0, false, fingerprint, '');
    final caret = offset.clamp(0, body.length);
    final probe = caret == body.length ? caret - 1 : caret;
    final range = CharacterRange.at(body, probe, probe + 1);
    final start = range.stringBeforeLength;
    final end = body.length - range.stringAfterLength;
    return WritingPosition(
      document,
      start,
      end,
      caret == body.length,
      fingerprint,
      _excerpt(body, start, end),
    );
  }

  static String _excerpt(String body, int start, int end) {
    var left = (start - 18).clamp(0, body.length);
    var right = (end.clamp(start, start + 48) + 18).clamp(left, body.length);
    if (left > 0 && (body.codeUnitAt(left) & 0xfc00) == 0xdc00) left--;
    if (right < body.length && (body.codeUnitAt(right) & 0xfc00) == 0xdc00)
      right++;
    return body.substring(left, right);
  }

  WritingPosition withFingerprint(String version) => WritingPosition(
    document,
    start,
    end,
    trailing,
    version,
    excerpt,
    valid: valid,
  );

  WritingPosition get review => WritingPosition(
    document,
    start,
    end,
    trailing,
    fingerprint,
    excerpt,
    valid: false,
  );

  /// Integer-only while typing. Exact text and grapheme boundaries are verified before navigation.
  WritingPosition follow(List<ManuscriptEdit>? edits) {
    if (!valid) return this;
    if (edits == null || start == end) return review;
    var left = start;
    var right = end;
    for (final edit in edits) {
      if (edit.end <= left) {
        final difference = edit.inserted.length - (edit.end - edit.start);
        left += difference;
        right += difference;
      } else if (edit.start < right) {
        return review;
      }
    }
    return WritingPosition(
      document,
      left,
      right,
      trailing,
      fingerprint,
      excerpt,
    );
  }

  bool matches(String body, {String? version}) {
    if (!valid ||
        (version ?? searchFingerprint(body)) != fingerprint ||
        start < 0 ||
        end < start ||
        end > body.length)
      return false;
    if (start == end) return body.isEmpty && start == 0;
    final range = CharacterRange.at(body, start, end);
    return range.stringBeforeLength == start &&
        body.length - range.stringAfterLength == end;
  }

  List<Object?> encode() => [
    document,
    start,
    end,
    trailing,
    fingerprint,
    excerpt,
    valid,
  ];

  static WritingPosition? decode(Object? raw) => switch (raw) {
    [
      final String doc,
      final int start,
      final int end,
      final bool trailing,
      final String digest,
      final String excerpt,
      final bool alive,
    ]
        when doc.isNotEmpty &&
            doc.length <= 128 &&
            start >= 0 &&
            end >= start &&
            digest.length == 64 &&
            excerpt.length < 100 =>
      WritingPosition(doc, start, end, trailing, digest, excerpt, valid: alive),
    _ => null,
  };
}
