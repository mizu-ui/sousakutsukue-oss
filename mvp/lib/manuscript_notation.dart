import 'package:characters/characters.dart';

enum NotationKind { ruby, emphasis, invalid }

enum NotationIssue {
  empty,
  unclosed,
  overlap,
  emphasisPunctuation,
  unexpectedClose,
}

typedef NotationSpan = ({
  int start,
  int end,
  NotationKind kind,
  NotationIssue? issue,
});

final _brackets = RegExp('[《》]');
final _breaks = RegExp(r'\r\n?|\n');
final _han = RegExp(
  r'^\p{Script=Han}[\uFE00-\uFE0F\u{E0100}-\u{E01EF}]*$',
  unicode: true,
);
final _emphasisReview = RegExp(r'[\p{White_Space}\p{P}]', unicode: true);

/// Half-open UTF-16 spans. Everything outside these intervals is literal text.
List<NotationSpan> parseManuscriptNotation(String body) {
  final brackets = _brackets.allMatches(body).iterator;
  if (!brackets.moveNext()) return const [];
  var next = brackets.current.start;
  var start = 0;
  final result = <NotationSpan>[];

  void readLine(int end) {
    if (next >= end) return;
    _parseLine(body.substring(start, end), start, result);
    do {
      next = brackets.moveNext() ? brackets.current.start : body.length;
    } while (next < end);
  }

  for (final newline in _breaks.allMatches(body)) {
    readLine(newline.start);
    start = newline.end;
    if (next == body.length) break;
  }
  if (next < body.length) readLine(body.length);
  return result;
}

void _parseLine(String line, int base, List<NotationSpan> result) {
  final clusters = line.characters.toList(growable: false);
  var units = 0;
  final offsets = [0, for (final cluster in clusters) units += cluster.length];
  int? explicit;
  var hanStart = 0;

  void add(int start, int end, NotationKind kind, [NotationIssue? issue]) =>
      result.add((
        start: base + offsets[start],
        end: base + offsets[end],
        kind: kind,
        issue: issue,
      ));

  for (var i = 0; i < clusters.length;) {
    final char = clusters[i];
    if (char == '｜' || char == '|') {
      explicit = i;
      hanStart = ++i;
      continue;
    }
    if (char != '《') {
      if (char == '》') {
        explicit = null;
        if (i + 1 < clusters.length && clusters[i + 1] == '》') {
          add(i, i + 2, NotationKind.invalid, NotationIssue.unexpectedClose);
          hanStart = i += 2;
          continue;
        }
      }
      if (!_han.hasMatch(char)) hanStart = i + 1;
      i++;
      continue;
    }

    final doubled = i + 1 < clusters.length && clusters[i + 1] == '《';
    final bar = explicit;
    final explicitOverlap =
        doubled &&
        bar != null &&
        (bar == i - 1 || clusters[i - 1].trim().isNotEmpty);
    final kind = doubled ? NotationKind.emphasis : NotationKind.ruby;
    final tokenStart = doubled && !explicitOverlap ? i : bar ?? hanStart;
    final hasTarget = doubled || bar != null || hanStart < i;
    final openWidth = doubled ? 2 : 1;
    final contentStart = i + openWidth;
    var cursor = contentStart;
    var depth = openWidth;
    var nested = false;
    while (cursor < clusters.length && depth > 0) {
      final symbol = clusters[cursor++];
      if (symbol == '《') {
        depth++;
        nested = true;
      } else if (symbol == '》') {
        depth--;
      }
    }
    if (hasTarget) {
      final balanced = depth == 0;
      final matchingClose =
          !doubled ||
          (cursor > contentStart + 1 && clusters[cursor - 2] == '》');
      final contentEnd = cursor - openWidth;
      final content = balanced && contentEnd >= contentStart
          ? line.substring(offsets[contentStart], offsets[contentEnd])
          : '';
      if (nested || explicitOverlap || (balanced && !matchingClose)) {
        add(tokenStart, cursor, NotationKind.invalid, NotationIssue.overlap);
      } else if (!balanced) {
        add(tokenStart, cursor, NotationKind.invalid, NotationIssue.unclosed);
      } else if (content.trim().isEmpty ||
          (!doubled &&
              bar != null &&
              line.substring(offsets[bar + 1], offsets[i]).trim().isEmpty)) {
        add(tokenStart, cursor, NotationKind.invalid, NotationIssue.empty);
      } else {
        add(
          tokenStart,
          cursor,
          kind,
          doubled && _emphasisReview.hasMatch(content)
              ? NotationIssue.emphasisPunctuation
              : null,
        );
      }
    }
    explicit = null;
    hanStart = i = cursor;
  }
}
