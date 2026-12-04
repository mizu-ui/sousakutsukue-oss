import 'dart:convert';
import 'dart:math' as math;

import 'package:characters/characters.dart';
import 'package:crypto/crypto.dart';

import 'manuscript_decoration.dart';
import 'manuscript_notation.dart';
import 'manuscript_reference.dart';

/// Deterministic diff algorithm identifier persisted in `selected_hunks_json`.
const String authorDiffAlgorithmVersion = 'line-myers-v1';

/// Maximum Myers edit distance before partial-apply hunking refuses to truncate.
const int maxAuthorDiffMyersSteps = 8192;

/// Maximum token count for Myers diff to keep UI responsive on long manuscripts.
const int maxAuthorDiffTokens = 24000;

/// Threshold for subdividing long no-newline text into sentence/grapheme segments.
const int longLineSubdivisionThreshold = 4000;

/// Maximum characters per inline char-diff calculation to avoid quadratic lag.
const int maxInlineCharDiffLength = 2000;

enum DiffHunkKind { insert, delete, replace }

enum InlineSegmentKind { equal, delete, insert }

class InlineDiffSegment {
  const InlineDiffSegment({required this.kind, required this.text});
  final InlineSegmentKind kind;
  final String text;
}

class AuthorDiffHunk {
  const AuthorDiffHunk({
    required this.index,
    required this.hunkId,
    required this.kind,
    required this.baseStart,
    required this.baseEnd,
    required this.baseText,
    required this.proposedStart,
    required this.proposedEnd,
    required this.proposedText,
    required this.baseSha256,
    required this.proposedSha256,
    required this.baseLineStart,
    required this.baseLineEnd,
    required this.proposedLineStart,
    required this.proposedLineEnd,
    required this.contextBefore,
    required this.contextAfter,
    required this.inlineSegments,
  });

  final int index;
  final String hunkId;
  final DiffHunkKind kind;
  final int baseStart;
  final int baseEnd;
  final String baseText;
  final int proposedStart;
  final int proposedEnd;
  final String proposedText;
  final String baseSha256;
  final String proposedSha256;
  final int baseLineStart;
  final int baseLineEnd;
  final int proposedLineStart;
  final int proposedLineEnd;
  final String contextBefore;
  final String contextAfter;
  final List<InlineDiffSegment> inlineSegments;

  Map<String, Object?> toEvidenceJson() => {
    'index': index,
    'hunk_id': hunkId,
    'kind': kind.name,
    'base_start': baseStart,
    'base_end': baseEnd,
    'proposed_start': proposedStart,
    'proposed_end': proposedEnd,
    'base_sha256': baseSha256,
    'proposed_sha256': proposedSha256,
    'base_line_start': baseLineStart,
    'base_line_end': baseLineEnd,
    'proposed_line_start': proposedLineStart,
    'proposed_line_end': proposedLineEnd,
  };
}

class AuthorDiffResult {
  const AuthorDiffResult({
    required this.algorithmVersion,
    required this.baseBody,
    required this.proposedBody,
    required this.baseBodySha256,
    required this.proposedBodySha256,
    required this.hunks,
    required this.partialApplySupported,
    this.partialApplyBlockedReason,
    required this.subdividedLongLines,
  });

  final String algorithmVersion;
  final String baseBody;
  final String proposedBody;
  final String baseBodySha256;
  final String proposedBodySha256;
  final List<AuthorDiffHunk> hunks;
  final bool partialApplySupported;
  final String? partialApplyBlockedReason;
  final bool subdividedLongLines;

  bool get hasChanges => baseBody != proposedBody;
}

class PartialApplyException implements Exception {
  const PartialApplyException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => message;
}

enum ReferenceImpactKind {
  preservedExact,
  shiftedExact,
  needsReview,
  rangeLost,
  alreadyInactive,
}

enum ReferenceImpactReasonKind {
  preexistingRangeLost,
  preexistingNeedsReview,
  fullyCovered,
  overlapped,
  boundaryInvalid,
  maintainedNoShift,
  maintainedShifted,
}

class ReferenceImpactItem {
  const ReferenceImpactItem({
    required this.referenceId,
    required this.name,
    required this.isLink,
    required this.beforeStatus,
    required this.afterStatus,
    required this.beforeRange,
    required this.afterRange,
    required this.kind,
    required this.reason,
    this.reasonKind,
    this.shift = 0,
  });

  final String referenceId;
  final String? name;
  final bool isLink;
  final DecorationStatus beforeStatus;
  final DecorationStatus afterStatus;
  final AnchoredRange beforeRange;
  final AnchoredRange afterRange;
  final ReferenceImpactKind kind;
  final String reason;
  final ReferenceImpactReasonKind? reasonKind;
  final int shift;
}

class NotationImpactSummary {
  const NotationImpactSummary({
    required this.beforeInvalidCount,
    required this.afterInvalidCount,
    required this.lostValidNotationCount,
  });

  final int beforeInvalidCount;
  final int afterInvalidCount;
  final int lostValidNotationCount;

  bool get hasWarnings =>
      afterInvalidCount > beforeInvalidCount || lostValidNotationCount > 0;
}

/// Deterministic mapping from a diff hunk to its exact range in the assembled
/// preview/result body (whether the hunk is selected or kept as original).
class PreviewHunkRange {
  const PreviewHunkRange({
    required this.hunkId,
    required this.hunkIndex,
    required this.kind,
    required this.isSelected,
    required this.resultStart,
    required this.resultEnd,
    required this.resultLineStart,
    required this.resultLineEnd,
  });

  final String hunkId;
  final int hunkIndex;
  final DiffHunkKind kind;
  final bool isSelected;
  final int resultStart;
  final int resultEnd;
  final int resultLineStart;
  final int resultLineEnd;

  /// True when the hunk occupies zero characters in the resulting text
  /// (e.g. a selected delete-only hunk, or an unselected insert-only hunk).
  bool get isBoundaryOnly => resultStart == resultEnd;
}

/// Computes 0-based UTF-16 start offsets of every logical line in [text],
/// handling CRLF (`\r\n`), LF (`\n`), and standalone CR (`\r`) identically to
/// [_splitLinesLossless]. Always contains at least `[0]`.
List<int> computeLogicalLineStarts(String text) {
  final starts = <int>[0];
  var i = 0;
  final len = text.length;
  while (i < len) {
    final unit = text.codeUnitAt(i);
    if (unit == 0x0D) {
      i += (i + 1 < len && text.codeUnitAt(i + 1) == 0x0A) ? 2 : 1;
      starts.add(i);
    } else if (unit == 0x0A) {
      i += 1;
      starts.add(i);
    } else {
      i += 1;
    }
  }
  return starts;
}

/// Returns the 1-based logical line number for UTF-16 [offset] using binary
/// search over [lineStarts] produced by [computeLogicalLineStarts].
int lineNumberAtOffset(List<int> lineStarts, int offset) {
  if (lineStarts.isEmpty) return 1;
  var low = 1;
  var high = lineStarts.length;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (lineStarts[middle] <= offset) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

/// Builds preview hunk ranges when no hunks are selected (`resultBody == baseBody`).
Map<String, PreviewHunkRange> computeUnselectedPreviewHunkRanges(
  AuthorDiffResult diff,
) {
  if (diff.hunks.isEmpty) return const {};
  final lineStarts = computeLogicalLineStarts(diff.baseBody);
  final map = <String, PreviewHunkRange>{};
  for (final h in diff.hunks) {
    final lineStart = lineNumberAtOffset(lineStarts, h.baseStart);
    final lineEnd = h.baseStart == h.baseEnd
        ? lineStart
        : lineNumberAtOffset(lineStarts, h.baseEnd - 1);
    map[h.hunkId] = PreviewHunkRange(
      hunkId: h.hunkId,
      hunkIndex: h.index,
      kind: h.kind,
      isSelected: false,
      resultStart: h.baseStart,
      resultEnd: h.baseEnd,
      resultLineStart: lineStart,
      resultLineEnd: lineEnd,
    );
  }
  return Map.unmodifiable(map);
}

class PartialApplyBuildResult {
  const PartialApplyBuildResult({
    required this.resultBody,
    required this.resultBodySha256,
    required this.selectedHunks,
    required this.unselectedHunks,
    required this.isFullApply,
    required this.selectedHunksJson,
    required this.transformedReferences,
    required this.referenceImpacts,
    required this.notationImpact,
    this.hunkRanges = const {},
  });

  final String resultBody;
  final String resultBodySha256;
  final List<AuthorDiffHunk> selectedHunks;
  final List<AuthorDiffHunk> unselectedHunks;
  final bool isFullApply;
  final String selectedHunksJson;
  final List<ManuscriptReference> transformedReferences;
  final List<ReferenceImpactItem> referenceImpacts;
  final NotationImpactSummary notationImpact;
  final Map<String, PreviewHunkRange> hunkRanges;

  int get warningReferenceCount => referenceImpacts
      .where(
        (item) =>
            item.kind == ReferenceImpactKind.needsReview ||
            item.kind == ReferenceImpactKind.rangeLost,
      )
      .length;
}

class _TextToken {
  const _TextToken({
    required this.start,
    required this.end,
    required this.text,
    required this.lineNumber,
  });

  final int start;
  final int end;
  final String text;
  final int lineNumber;
}

enum _OpKind { equal, delete, insert }

class _TokenOp {
  const _TokenOp(this.kind, this.baseIndex, this.proposedIndex);
  final _OpKind kind;
  final int baseIndex;
  final int proposedIndex;
}

String sha256OfUtf8(String text) => sha256.convert(utf8.encode(text)).toString();

/// Computes an exact, lossless, deterministic diff between [baseBody] and
/// [proposedBody] suitable for both GUI display and exact partial adoption.
AuthorDiffResult computeAuthorDiff(String baseBody, String proposedBody) {
  final baseSha = sha256OfUtf8(baseBody);
  final proposedSha = sha256OfUtf8(proposedBody);

  if (baseBody == proposedBody) {
    return AuthorDiffResult(
      algorithmVersion: authorDiffAlgorithmVersion,
      baseBody: baseBody,
      proposedBody: proposedBody,
      baseBodySha256: baseSha,
      proposedBodySha256: proposedSha,
      hunks: const [],
      partialApplySupported: true,
      subdividedLongLines: false,
    );
  }

  final rawBaseLines = _splitLinesLossless(baseBody);
  final rawProposedLines = _splitLinesLossless(proposedBody);

  final needsSubdivision =
      rawBaseLines.any((t) => t.text.length > longLineSubdivisionThreshold) ||
      rawProposedLines.any((t) => t.text.length > longLineSubdivisionThreshold);

  final baseTokens = needsSubdivision
      ? _subdivideLongLineTokens(rawBaseLines)
      : rawBaseLines;
  final proposedTokens = needsSubdivision
      ? _subdivideLongLineTokens(rawProposedLines)
      : rawProposedLines;

  // Trim identical prefix and suffix in O(N) before running Myers.
  var prefix = 0;
  final minLen = math.min(baseTokens.length, proposedTokens.length);
  while (prefix < minLen &&
      baseTokens[prefix].text == proposedTokens[prefix].text) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < minLen - prefix &&
      baseTokens[baseTokens.length - 1 - suffix].text ==
          proposedTokens[proposedTokens.length - 1 - suffix].text) {
    suffix++;
  }

  final midBase = baseTokens.sublist(prefix, baseTokens.length - suffix);
  final midProposed = proposedTokens.sublist(
    prefix,
    proposedTokens.length - suffix,
  );

  if (midBase.length + midProposed.length > maxAuthorDiffTokens) {
    final fallbackHunk = _buildWholeChangeHunk(
      baseBody: baseBody,
      proposedBody: proposedBody,
      baseTokens: baseTokens,
      proposedTokens: proposedTokens,
      prefix: prefix,
      suffix: suffix,
    );
    return AuthorDiffResult(
      algorithmVersion: authorDiffAlgorithmVersion,
      baseBody: baseBody,
      proposedBody: proposedBody,
      baseBodySha256: baseSha,
      proposedBodySha256: proposedSha,
      hunks: [fallbackHunk],
      partialApplySupported: false,
      partialApplyBlockedReason:
          '変更行数が部分採用の安全上限（$maxAuthorDiffTokens トークン）を超えたため、部分採用を停止しました。全文適用または手動編集をご利用ください。',
      subdividedLongLines: needsSubdivision,
    );
  }

  final ops = _myersDiff(midBase, midProposed, prefix);
  if (ops == null) {
    final fallbackHunk = _buildWholeChangeHunk(
      baseBody: baseBody,
      proposedBody: proposedBody,
      baseTokens: baseTokens,
      proposedTokens: proposedTokens,
      prefix: prefix,
      suffix: suffix,
    );
    return AuthorDiffResult(
      algorithmVersion: authorDiffAlgorithmVersion,
      baseBody: baseBody,
      proposedBody: proposedBody,
      baseBodySha256: baseSha,
      proposedBodySha256: proposedSha,
      hunks: [fallbackHunk],
      partialApplySupported: false,
      partialApplyBlockedReason:
          '差分探索が安全上限（$maxAuthorDiffMyersSteps ステップ）を超えたため、部分採用を停止しました。全文適用または手動編集をご利用ください。',
      subdividedLongLines: needsSubdivision,
    );
  }

  // Group contiguous non-equal operations into hunks.
  final hunks = <AuthorDiffHunk>[];
  var opIdx = 0;
  var hunkIndex = 0;
  while (opIdx < ops.length) {
    if (ops[opIdx].kind == _OpKind.equal) {
      opIdx++;
      continue;
    }
    final groupStart = opIdx;
    while (opIdx < ops.length && ops[opIdx].kind != _OpKind.equal) {
      opIdx++;
    }
    final group = ops.sublist(groupStart, opIdx);
    final delIndices = <int>[
      for (final op in group)
        if (op.kind == _OpKind.delete) op.baseIndex,
    ];
    final insIndices = <int>[
      for (final op in group)
        if (op.kind == _OpKind.insert) op.proposedIndex,
    ];

    final int baseStart;
    final int baseEnd;
    final int baseLineStart;
    final int baseLineEnd;
    if (delIndices.isNotEmpty) {
      baseStart = baseTokens[delIndices.first].start;
      baseEnd = baseTokens[delIndices.last].end;
      baseLineStart = baseTokens[delIndices.first].lineNumber;
      baseLineEnd = baseTokens[delIndices.last].lineNumber;
    } else {
      // Pure insertion: anchor at the exact UTF-16 offset where it occurs.
      final anchorBaseIdx = _findBaseAnchorIndex(ops, groupStart, prefix);
      if (anchorBaseIdx < baseTokens.length) {
        baseStart = baseTokens[anchorBaseIdx].start;
        baseEnd = baseStart;
        baseLineStart = baseTokens[anchorBaseIdx].lineNumber;
        baseLineEnd = baseLineStart;
      } else {
        baseStart = baseBody.length;
        baseEnd = baseBody.length;
        baseLineStart = baseTokens.isEmpty ? 1 : baseTokens.last.lineNumber;
        baseLineEnd = baseLineStart;
      }
    }

    final int propStart;
    final int propEnd;
    final int propLineStart;
    final int propLineEnd;
    if (insIndices.isNotEmpty) {
      propStart = proposedTokens[insIndices.first].start;
      propEnd = proposedTokens[insIndices.last].end;
      propLineStart = proposedTokens[insIndices.first].lineNumber;
      propLineEnd = proposedTokens[insIndices.last].lineNumber;
    } else {
      final anchorPropIdx = _findProposedAnchorIndex(ops, groupStart, prefix);
      if (anchorPropIdx < proposedTokens.length) {
        propStart = proposedTokens[anchorPropIdx].start;
        propEnd = propStart;
        propLineStart = proposedTokens[anchorPropIdx].lineNumber;
        propLineEnd = propLineStart;
      } else {
        propStart = proposedBody.length;
        propEnd = proposedBody.length;
        propLineStart = proposedTokens.isEmpty
            ? 1
            : proposedTokens.last.lineNumber;
        propLineEnd = propLineStart;
      }
    }

    final bText = baseBody.substring(baseStart, baseEnd);
    final pText = proposedBody.substring(propStart, propEnd);
    final bSha = sha256OfUtf8(bText);
    final pSha = sha256OfUtf8(pText);
    final kind = delIndices.isEmpty
        ? DiffHunkKind.insert
        : insIndices.isEmpty
        ? DiffHunkKind.delete
        : DiffHunkKind.replace;

    final ctxBefore = _extractContextBefore(baseBody, baseStart);
    final ctxAfter = _extractContextAfter(baseBody, baseEnd);
    final hunkId = sha256OfUtf8(
      '$authorDiffAlgorithmVersion|$hunkIndex|$baseStart:$baseEnd|$propStart:$propEnd|$bSha|$pSha',
    ).substring(0, 16);

    hunks.add(
      AuthorDiffHunk(
        index: hunkIndex,
        hunkId: hunkId,
        kind: kind,
        baseStart: baseStart,
        baseEnd: baseEnd,
        baseText: bText,
        proposedStart: propStart,
        proposedEnd: propEnd,
        proposedText: pText,
        baseSha256: bSha,
        proposedSha256: pSha,
        baseLineStart: baseLineStart,
        baseLineEnd: baseLineEnd,
        proposedLineStart: propLineStart,
        proposedLineEnd: propLineEnd,
        contextBefore: ctxBefore,
        contextAfter: ctxAfter,
        inlineSegments: _computeInlineSegments(bText, pText),
      ),
    );
    hunkIndex++;
  }

  return AuthorDiffResult(
    algorithmVersion: authorDiffAlgorithmVersion,
    baseBody: baseBody,
    proposedBody: proposedBody,
    baseBodySha256: baseSha,
    proposedBodySha256: proposedSha,
    hunks: List.unmodifiable(hunks),
    partialApplySupported: true,
    subdividedLongLines: needsSubdivision,
  );
}

AuthorDiffHunk _buildWholeChangeHunk({
  required String baseBody,
  required String proposedBody,
  required List<_TextToken> baseTokens,
  required List<_TextToken> proposedTokens,
  required int prefix,
  required int suffix,
}) {
  final baseStart = prefix < baseTokens.length
      ? baseTokens[prefix].start
      : baseBody.length;
  final baseEnd = suffix < baseTokens.length
      ? baseTokens[baseTokens.length - 1 - suffix].end
      : baseBody.length;
  final safeBaseEnd = math.max(baseStart, baseEnd);
  final propStart = prefix < proposedTokens.length
      ? proposedTokens[prefix].start
      : proposedBody.length;
  final propEnd = suffix < proposedTokens.length
      ? proposedTokens[proposedTokens.length - 1 - suffix].end
      : proposedBody.length;
  final safePropEnd = math.max(propStart, propEnd);
  final bText = baseBody.substring(baseStart, safeBaseEnd);
  final pText = proposedBody.substring(propStart, safePropEnd);
  final bSha = sha256OfUtf8(bText);
  final pSha = sha256OfUtf8(pText);
  return AuthorDiffHunk(
    index: 0,
    hunkId: sha256OfUtf8(
      '$authorDiffAlgorithmVersion|0|$baseStart:$safeBaseEnd|$propStart:$safePropEnd|$bSha|$pSha',
    ).substring(0, 16),
    kind: bText.isEmpty
        ? DiffHunkKind.insert
        : pText.isEmpty
        ? DiffHunkKind.delete
        : DiffHunkKind.replace,
    baseStart: baseStart,
    baseEnd: safeBaseEnd,
    baseText: bText,
    proposedStart: propStart,
    proposedEnd: safePropEnd,
    proposedText: pText,
    baseSha256: bSha,
    proposedSha256: pSha,
    baseLineStart: 1,
    baseLineEnd: baseTokens.isEmpty ? 1 : baseTokens.last.lineNumber,
    proposedLineStart: 1,
    proposedLineEnd: proposedTokens.isEmpty
        ? 1
        : proposedTokens.last.lineNumber,
    contextBefore: '',
    contextAfter: '',
    inlineSegments: const [],
  );
}

int _findBaseAnchorIndex(List<_TokenOp> ops, int groupStart, int prefix) {
  for (var i = groupStart - 1; i >= 0; i--) {
    if (ops[i].kind == _OpKind.equal || ops[i].kind == _OpKind.delete) {
      return ops[i].baseIndex + 1;
    }
  }
  return prefix;
}

int _findProposedAnchorIndex(List<_TokenOp> ops, int groupStart, int prefix) {
  for (var i = groupStart - 1; i >= 0; i--) {
    if (ops[i].kind == _OpKind.equal || ops[i].kind == _OpKind.insert) {
      return ops[i].proposedIndex + 1;
    }
  }
  return prefix;
}

List<_TextToken> _splitLinesLossless(String text) {
  if (text.isEmpty) return const [];
  final tokens = <_TextToken>[];
  var start = 0;
  var line = 1;
  var i = 0;
  while (i < text.length) {
    final unit = text.codeUnitAt(i);
    if (unit == 0x0D) {
      final end = (i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A)
          ? i + 2
          : i + 1;
      tokens.add(
        _TextToken(
          start: start,
          end: end,
          text: text.substring(start, end),
          lineNumber: line,
        ),
      );
      line++;
      start = end;
      i = end;
    } else if (unit == 0x0A) {
      final end = i + 1;
      tokens.add(
        _TextToken(
          start: start,
          end: end,
          text: text.substring(start, end),
          lineNumber: line,
        ),
      );
      line++;
      start = end;
      i = end;
    } else {
      i++;
    }
  }
  if (start < text.length) {
    tokens.add(
      _TextToken(
        start: start,
        end: text.length,
        text: text.substring(start),
        lineNumber: line,
      ),
    );
  }
  return tokens;
}

/// Subdivides very long single lines along sentence punctuation or grapheme
/// cluster boundaries so long no-newline manuscripts still produce fine-grained
/// partial-apply hunks without ever splitting a grapheme cluster.
List<_TextToken> _subdivideLongLineTokens(List<_TextToken> lines) {
  final result = <_TextToken>[];
  for (final line in lines) {
    if (line.text.length <= longLineSubdivisionThreshold) {
      result.add(line);
      continue;
    }
    var segStart = 0;
    var offset = 0;
    const maxChunkUnits = 160;
    for (final grapheme in line.text.characters) {
      offset += grapheme.length;
      final isPunct =
          grapheme == '。' ||
          grapheme == '！' ||
          grapheme == '？' ||
          grapheme == '」' ||
          grapheme == '』';
      if ((isPunct && offset - segStart >= 16) ||
          offset - segStart >= maxChunkUnits) {
        result.add(
          _TextToken(
            start: line.start + segStart,
            end: line.start + offset,
            text: line.text.substring(segStart, offset),
            lineNumber: line.lineNumber,
          ),
        );
        segStart = offset;
      }
    }
    if (segStart < line.text.length) {
      result.add(
        _TextToken(
          start: line.start + segStart,
          end: line.end,
          text: line.text.substring(segStart),
          lineNumber: line.lineNumber,
        ),
      );
    }
  }
  return result;
}

List<_TokenOp>? _myersDiff(
  List<_TextToken> a,
  List<_TextToken> b,
  int indexOffset,
) {
  final n = a.length;
  final m = b.length;
  if (n == 0 && m == 0) return const [];
  if (n == 0) {
    return [
      for (var j = 0; j < m; j++) _TokenOp(_OpKind.insert, -1, indexOffset + j),
    ];
  }
  if (m == 0) {
    return [
      for (var i = 0; i < n; i++) _TokenOp(_OpKind.delete, indexOffset + i, -1),
    ];
  }

  final maxD = math.min(n + m, maxAuthorDiffMyersSteps);
  final offset = maxD;
  final v = List<int>.filled(2 * maxD + 1, 0);
  final trace = <List<int>>[];

  var foundD = -1;
  for (var d = 0; d <= maxD; d++) {
    trace.add(List<int>.from(v));
    for (var k = -d; k <= d; k += 2) {
      int x;
      if (k == -d || (k != d && v[offset + k - 1] < v[offset + k + 1])) {
        x = v[offset + k + 1];
      } else {
        x = v[offset + k - 1] + 1;
      }
      var y = x - k;
      while (x < n && y < m && a[x].text == b[y].text) {
        x++;
        y++;
      }
      v[offset + k] = x;
      if (x >= n && y >= m) {
        foundD = d;
        break;
      }
    }
    if (foundD >= 0) break;
  }
  if (foundD < 0) return null;

  final reversed = <_TokenOp>[];
  var x = n;
  var y = m;
  for (var d = foundD; d > 0; d--) {
    final prevV = trace[d];
    final k = x - y;
    int prevK;
    if (k == -d || (k != d && prevV[offset + k - 1] < prevV[offset + k + 1])) {
      prevK = k + 1;
    } else {
      prevK = k - 1;
    }
    final prevX = prevV[offset + prevK];
    final prevY = prevX - prevK;
    while (x > prevX && y > prevY) {
      x--;
      y--;
      reversed.add(_TokenOp(_OpKind.equal, indexOffset + x, indexOffset + y));
    }
    if (x == prevX) {
      y--;
      reversed.add(_TokenOp(_OpKind.insert, -1, indexOffset + y));
    } else {
      x--;
      reversed.add(_TokenOp(_OpKind.delete, indexOffset + x, -1));
    }
  }
  while (x > 0 && y > 0) {
    x--;
    y--;
    reversed.add(_TokenOp(_OpKind.equal, indexOffset + x, indexOffset + y));
  }
  return reversed.reversed.toList(growable: false);
}

List<InlineDiffSegment> _computeInlineSegments(String before, String after) {
  if (before.isEmpty && after.isEmpty) return const [];
  if (before.isEmpty) {
    return [InlineDiffSegment(kind: InlineSegmentKind.insert, text: after)];
  }
  if (after.isEmpty) {
    return [InlineDiffSegment(kind: InlineSegmentKind.delete, text: before)];
  }
  if (before.length > maxInlineCharDiffLength ||
      after.length > maxInlineCharDiffLength) {
    return [
      InlineDiffSegment(kind: InlineSegmentKind.delete, text: before),
      InlineDiffSegment(kind: InlineSegmentKind.insert, text: after),
    ];
  }
  final a = before.characters.toList(growable: false);
  final b = after.characters.toList(growable: false);

  var prefix = 0;
  final minLen = math.min(a.length, b.length);
  while (prefix < minLen && a[prefix] == b[prefix]) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < minLen - prefix &&
      a[a.length - 1 - suffix] == b[b.length - 1 - suffix]) {
    suffix++;
  }

  final segments = <InlineDiffSegment>[];
  if (prefix > 0) {
    segments.add(
      InlineDiffSegment(
        kind: InlineSegmentKind.equal,
        text: a.sublist(0, prefix).join(),
      ),
    );
  }
  final midA = a.sublist(prefix, a.length - suffix);
  final midB = b.sublist(prefix, b.length - suffix);
  if (midA.isNotEmpty) {
    segments.add(
      InlineDiffSegment(kind: InlineSegmentKind.delete, text: midA.join()),
    );
  }
  if (midB.isNotEmpty) {
    segments.add(
      InlineDiffSegment(kind: InlineSegmentKind.insert, text: midB.join()),
    );
  }
  if (suffix > 0) {
    segments.add(
      InlineDiffSegment(
        kind: InlineSegmentKind.equal,
        text: a.sublist(a.length - suffix).join(),
      ),
    );
  }
  return segments;
}

String _extractContextBefore(String body, int offset) {
  if (offset <= 0) return '';
  final start = math.max(0, offset - 120);
  var slice = body.substring(start, offset);
  final lines = _splitLinesLossless(slice);
  if (lines.length > 2) {
    slice = lines.sublist(lines.length - 2).map((e) => e.text).join();
  }
  return slice;
}

String _extractContextAfter(String body, int offset) {
  if (offset >= body.length) return '';
  final end = math.min(body.length, offset + 120);
  var slice = body.substring(offset, end);
  final lines = _splitLinesLossless(slice);
  if (lines.length > 2) {
    slice = lines.sublist(0, 2).map((e) => e.text).join();
  }
  return slice;
}

/// Builds the exact resulting body, normalized `selected_hunks_json`, and
/// transformed references/notation warnings for the chosen subset of hunks.
///
/// Guarantees:
/// - Single-pass reconstruction from `baseBody`: unselected slices are copied
///   verbatim without any offset drift or repeated-string misapplication.
/// - Validates grapheme boundaries on both `baseBody` and `resultBody`, and
///   blocks unintended CR+LF fusion or combining-character fusion across splices.
/// - Never auto-reconnects lost/overlapping references; marks them `rangeLost`
///   or `needsReview` using the canonical `DecorationStatus` values.
PartialApplyBuildResult buildPartialApplyResult({
  required AuthorDiffResult diff,
  required Set<String> selectedHunkIds,
  required List<ManuscriptReference> baseReferences,
  bool allowFullApplyWhenPartialBlocked = true,
}) {
  if (!diff.hasChanges) {
    throw const PartialApplyException('NO_CHANGES', '変更案と基準本文に差分がありません。');
  }
  if (selectedHunkIds.isEmpty) {
    throw const PartialApplyException(
      'EMPTY_SELECTION',
      '適用する変更箇所を1件以上選択してください。',
    );
  }

  final knownIds = {for (final h in diff.hunks) h.hunkId};
  for (final id in selectedHunkIds) {
    if (!knownIds.contains(id)) {
      throw PartialApplyException('UNKNOWN_HUNK_ID', '不明な変更箇所IDが指定されました: $id');
    }
  }

  final selectedHunks = <AuthorDiffHunk>[];
  final unselectedHunks = <AuthorDiffHunk>[];
  for (final h in diff.hunks) {
    if (selectedHunkIds.contains(h.hunkId)) {
      selectedHunks.add(h);
    } else {
      unselectedHunks.add(h);
    }
  }
  final isFullApply = unselectedHunks.isEmpty;

  if (!diff.partialApplySupported &&
      !(isFullApply && allowFullApplyWhenPartialBlocked)) {
    throw PartialApplyException(
      'PARTIAL_APPLY_UNSUPPORTED',
      diff.partialApplyBlockedReason ?? 'この変更案は部分採用できません。全文適用または手動編集をご利用ください。',
    );
  }

  final baseBody = diff.baseBody;
  final baseBoundaries = graphemeBoundaries(baseBody);

  // Verify strict ascending non-overlapping order and grapheme boundaries.
  var prevEnd = 0;
  for (final h in selectedHunks) {
    if (h.baseStart < prevEnd ||
        h.baseStart > h.baseEnd ||
        h.baseEnd > baseBody.length) {
      throw const PartialApplyException(
        'INVALID_HUNK_RANGE',
        '選択された変更範囲が重複または不正な順序です。',
      );
    }
    if (!baseBoundaries.contains(h.baseStart) ||
        !baseBoundaries.contains(h.baseEnd)) {
      throw const PartialApplyException(
        'GRAPHEME_BOUNDARY_VIOLATION',
        '選択された変更箇所の境界が書記素クラスタの途中にあるため自動適用を停止しました。',
      );
    }
    prevEnd = h.baseEnd;
  }

  // Single-pass lossless assembly with deterministic preview range mapping
  // for every hunk (both selected and unselected).
  final buffer = StringBuffer();
  final spliceOffsets = <int>[];
  final rawHunkOffsets =
      <({AuthorDiffHunk hunk, bool isSelected, int start, int end})>[];
  var cursor = 0;
  int? lastCodeUnit;
  var prevSelectedSpliceEnd = false;

  void writeChecked(String chunk, {required bool checkFusion}) {
    if (chunk.isEmpty) return;
    if (checkFusion && lastCodeUnit == 0x0D && chunk.codeUnitAt(0) == 0x0A) {
      throw const PartialApplyException(
        'CRLF_FUSION_BLOCKED',
        '部分採用の境界で単独のCRとLFが結合して改行種別が変化するため自動適用を停止しました。',
      );
    }
    buffer.write(chunk);
    lastCodeUnit = chunk.codeUnitAt(chunk.length - 1);
  }

  for (final h in diff.hunks) {
    final unchanged = baseBody.substring(cursor, h.baseStart);
    if (unchanged.isNotEmpty) {
      writeChecked(unchanged, checkFusion: prevSelectedSpliceEnd);
      prevSelectedSpliceEnd = false;
    }

    final isSelected = selectedHunkIds.contains(h.hunkId);
    final resStart = buffer.length;
    if (isSelected) {
      writeChecked(h.proposedText, checkFusion: true);
      final resEnd = buffer.length;
      spliceOffsets.add(resStart);
      spliceOffsets.add(resEnd);
      rawHunkOffsets.add((
        hunk: h,
        isSelected: true,
        start: resStart,
        end: resEnd,
      ));
      prevSelectedSpliceEnd = true;
    } else {
      final kept = baseBody.substring(h.baseStart, h.baseEnd);
      if (kept.isNotEmpty) {
        writeChecked(kept, checkFusion: prevSelectedSpliceEnd);
        prevSelectedSpliceEnd = false;
      }
      final resEnd = buffer.length;
      rawHunkOffsets.add((
        hunk: h,
        isSelected: false,
        start: resStart,
        end: resEnd,
      ));
    }
    cursor = h.baseEnd;
  }
  final tail = baseBody.substring(cursor);
  writeChecked(tail, checkFusion: prevSelectedSpliceEnd);

  final resultBody = buffer.toString();
  final resultLineStarts = computeLogicalLineStarts(resultBody);
  final hunkRanges = <String, PreviewHunkRange>{};
  for (final entry in rawHunkOffsets) {
    final lineStart = lineNumberAtOffset(resultLineStarts, entry.start);
    final lineEnd = entry.start == entry.end
        ? lineStart
        : lineNumberAtOffset(resultLineStarts, entry.end - 1);
    hunkRanges[entry.hunk.hunkId] = PreviewHunkRange(
      hunkId: entry.hunk.hunkId,
      hunkIndex: entry.hunk.index,
      kind: entry.hunk.kind,
      isSelected: entry.isSelected,
      resultStart: entry.start,
      resultEnd: entry.end,
      resultLineStart: lineStart,
      resultLineEnd: lineEnd,
    );
  }
  if (isFullApply && resultBody != diff.proposedBody) {
    throw const PartialApplyException(
      'FULL_APPLY_MISMATCH',
      '全選択の合成結果が提案本文と一致しませんでした。安全のため停止しました。',
    );
  }

  // Verify splice boundaries remain valid grapheme boundaries in resultBody
  // (prevents combining marks / ZWJ / regional indicators fusing across edges).
  final resultBoundaries = graphemeBoundaries(resultBody);
  for (final off in spliceOffsets) {
    if (!resultBoundaries.contains(off)) {
      throw const PartialApplyException(
        'RESULT_GRAPHEME_FUSION',
        '部分採用の連結境界で結合文字または書記素が融合するため自動適用を停止しました。',
      );
    }
  }

  final resultSha = sha256OfUtf8(resultBody);

  // Transform references strictly against SELECTED hunks only.
  final transformedRefs = <ManuscriptReference>[];
  final refImpacts = <ReferenceImpactItem>[];
  for (final ref in baseReferences) {
    final (:updated, :impact) = _transformSingleReference(
      ref: ref,
      selectedHunks: selectedHunks,
      resultBody: resultBody,
      resultBoundaries: resultBoundaries,
    );
    transformedRefs.add(updated);
    refImpacts.add(impact);
  }

  final notationImpact = _analyzeNotationImpact(
    baseBody: baseBody,
    resultBody: resultBody,
    selectedHunks: selectedHunks,
  );

  final evidence = <String, Object?>{
    'algorithm_version': diff.algorithmVersion,
    'is_full_apply': isFullApply,
    'base_body_sha256': diff.baseBodySha256,
    'proposed_body_sha256': diff.proposedBodySha256,
    'result_body_sha256': resultSha,
    'selected_hunks': [for (final h in selectedHunks) h.toEvidenceJson()],
    'unselected_hunks': [for (final h in unselectedHunks) h.toEvidenceJson()],
  };

  return PartialApplyBuildResult(
    resultBody: resultBody,
    resultBodySha256: resultSha,
    selectedHunks: List.unmodifiable(selectedHunks),
    unselectedHunks: List.unmodifiable(unselectedHunks),
    isFullApply: isFullApply,
    selectedHunksJson: jsonEncode(evidence),
    transformedReferences: List.unmodifiable(transformedRefs),
    referenceImpacts: List.unmodifiable(refImpacts),
    notationImpact: notationImpact,
    hunkRanges: Map.unmodifiable(hunkRanges),
  );
}



({ManuscriptReference updated, ReferenceImpactItem impact})
_transformSingleReference({
  required ManuscriptReference ref,
  required List<AuthorDiffHunk> selectedHunks,
  required String resultBody,
  required Set<int> resultBoundaries,
}) {
  final r = ref.range;
  // Never promote an already inactive (needsReview / rangeLost) reference back to active.
  if (r.status != DecorationStatus.active) {
    return (
      updated: ref,
      impact: ReferenceImpactItem(
        referenceId: ref.id,
        name: ref.name,
        isLink: ref.target != null,
        beforeStatus: r.status,
        afterStatus: r.status,
        beforeRange: r,
        afterRange: r,
        kind: ReferenceImpactKind.alreadyInactive,
        reason:
            '適用前から既に「${r.status == DecorationStatus.rangeLost ? '範囲消失' : '要確認'}」状態です。',
        reasonKind: r.status == DecorationStatus.rangeLost
            ? ReferenceImpactReasonKind.preexistingRangeLost
            : ReferenceImpactReasonKind.preexistingNeedsReview,
      ),
    );
  }

  var shift = 0;
  var fullyCovered = false;
  var overlapped = false;
  for (final h in selectedHunks) {
    final delta = h.proposedText.length - (h.baseEnd - h.baseStart);
    if (h.baseStart == h.baseEnd) {
      // Pure insertion at h.baseStart.
      if (h.baseStart <= r.start) {
        shift += delta;
      } else if (h.baseStart >= r.end) {
        // After reference: no effect.
      } else {
        // Inserted strictly inside [r.start, r.end).
        overlapped = true;
      }
    } else {
      if (h.baseEnd <= r.start) {
        shift += delta;
      } else if (h.baseStart >= r.end) {
        // After reference: no effect.
      } else if (h.baseStart <= r.start && h.baseEnd >= r.end) {
        fullyCovered = true;
      } else {
        overlapped = true;
      }
    }
  }

  if (fullyCovered) {
    final lost = (
      start: r.start,
      end: r.end,
      anchor: r.anchor,
      status: DecorationStatus.rangeLost,
    );
    return (
      updated: withReferenceRange(ref, lost),
      impact: ReferenceImpactItem(
        referenceId: ref.id,
        name: ref.name,
        isLink: ref.target != null,
        beforeStatus: r.status,
        afterStatus: DecorationStatus.rangeLost,
        beforeRange: r,
        afterRange: lost,
        kind: ReferenceImpactKind.rangeLost,
        reason: '選択された変更範囲に完全に含まれるため、参照範囲が失われます（自動再接続は行いません）。',
        reasonKind: ReferenceImpactReasonKind.fullyCovered,
      ),
    );
  }

  if (overlapped) {
    final review = (
      start: r.start,
      end: r.end,
      anchor: r.anchor,
      status: DecorationStatus.needsReview,
    );
    return (
      updated: withReferenceRange(ref, review),
      impact: ReferenceImpactItem(
        referenceId: ref.id,
        name: ref.name,
        isLink: ref.target != null,
        beforeStatus: r.status,
        afterStatus: DecorationStatus.needsReview,
        beforeRange: r,
        afterRange: review,
        kind: ReferenceImpactKind.needsReview,
        reason: '選択された変更箇所と重なるため「要確認」となります（自動再接続は行いません）。',
        reasonKind: ReferenceImpactReasonKind.overlapped,
      ),
    );
  }

  final newStart = r.start + shift;
  final newEnd = r.end + shift;
  final moved = (
    start: newStart,
    end: newEnd,
    anchor: r.anchor,
    status: DecorationStatus.active,
  );
  final validated = validateRange(resultBody, resultBoundaries, moved);
  if (validated.status != DecorationStatus.active) {
    return (
      updated: withReferenceRange(ref, validated),
      impact: ReferenceImpactItem(
        referenceId: ref.id,
        name: ref.name,
        isLink: ref.target != null,
        beforeStatus: r.status,
        afterStatus: validated.status,
        beforeRange: r,
        afterRange: validated,
        kind: validated.status == DecorationStatus.rangeLost
            ? ReferenceImpactKind.rangeLost
            : ReferenceImpactKind.needsReview,
        reason: '追従後の書記素境界または引用文字列が一致しないため「要確認」となります。',
        reasonKind: ReferenceImpactReasonKind.boundaryInvalid,
      ),
    );
  }

  return (
    updated: withReferenceRange(ref, validated),
    impact: ReferenceImpactItem(
      referenceId: ref.id,
      name: ref.name,
      isLink: ref.target != null,
      beforeStatus: r.status,
      afterStatus: DecorationStatus.active,
      beforeRange: r,
      afterRange: validated,
      kind: shift == 0
          ? ReferenceImpactKind.preservedExact
          : ReferenceImpactKind.shiftedExact,
      reason: shift == 0 ? '位置変更なしで維持されます。' : '文字位置を $shift 追従して維持されます。',
      reasonKind: shift == 0
          ? ReferenceImpactReasonKind.maintainedNoShift
          : ReferenceImpactReasonKind.maintainedShifted,
      shift: shift,
    ),
  );
}

NotationImpactSummary _analyzeNotationImpact({
  required String baseBody,
  required String resultBody,
  required List<AuthorDiffHunk> selectedHunks,
}) {
  final beforeSpans = parseManuscriptNotation(baseBody);
  final afterSpans = parseManuscriptNotation(resultBody);
  final beforeInvalid = beforeSpans.where((s) => s.issue != null).length;
  final afterInvalid = afterSpans.where((s) => s.issue != null).length;

  int mapOffset(int offset) {
    var shift = 0;
    for (final h in selectedHunks) {
      if (h.baseEnd <= offset) {
        shift += h.proposedText.length - (h.baseEnd - h.baseStart);
      } else if (h.baseStart < offset) {
        return h.baseStart + shift;
      } else {
        break;
      }
    }
    return offset + shift;
  }

  var lostValid = 0;
  var nextAfter = 0;
  for (final before in beforeSpans) {
    if (before.kind == NotationKind.invalid) continue;
    final mappedStart = mapOffset(before.start);
    final mappedEnd = mapOffset(before.end);
    if (mappedStart >= mappedEnd) {
      lostValid++;
      continue;
    }
    while (nextAfter < afterSpans.length &&
        afterSpans[nextAfter].end <= mappedStart) {
      nextAfter++;
    }
    if (nextAfter == afterSpans.length ||
        afterSpans[nextAfter].start >= mappedEnd) {
      lostValid++;
    }
  }

  return NotationImpactSummary(
    beforeInvalidCount: beforeInvalid,
    afterInvalidCount: afterInvalid,
    lostValidNotationCount: lostValid,
  );
}

typedef _DecorationHunkSpan = ({
  int baseStart,
  int baseEnd,
  int proposedLength,
});

/// Transforms legacy `revision_decoration` JSON marks against [selectedHunks]
/// and validates every remaining `active` mark against [resultBody].
///
/// Non-standard opaque legacy payloads (including BOM-prefixed payloads) are
/// preserved verbatim. Standard marks whose text is deleted become `rangeLost`;
/// marks overlapped by edits or failing grapheme/quote validation become
/// `needsReview` without deleting the mark or auto-reconnecting to similar text.
String? transformLegacyDecorationPayload({
  required String? payload,
  required List<AuthorDiffHunk> selectedHunks,
  required String resultBody,
  Set<int>? resultBoundaries,
}) => _transformLegacyDecorationPayloadWithSpans(
  payload: payload,
  spans: [
    for (final h in selectedHunks)
      (
        baseStart: h.baseStart,
        baseEnd: h.baseEnd,
        proposedLength: h.proposedText.length,
      ),
  ],
  resultBody: resultBody,
  resultBoundaries: resultBoundaries,
);

String? _transformLegacyDecorationPayloadWithSpans({
  required String? payload,
  required List<_DecorationHunkSpan> spans,
  required String resultBody,
  Set<int>? resultBoundaries,
}) {
  if (payload == null || payload.startsWith('\uFEFF')) return payload;
  final Object? decoded;
  try {
    decoded = jsonDecode(payload);
  } on FormatException {
    return payload;
  }
  if (decoded is! List) return payload;

  final edges = resultBoundaries ?? graphemeBoundaries(resultBody);
  var changed = false;
  final updated = <Object?>[];

  for (final item in decoded) {
    if (item is! Map<String, dynamic> ||
        item['start'] is! int ||
        item['end'] is! int ||
        item['anchor'] is! String ||
        item['status'] is! String) {
      updated.add(item);
      continue;
    }
    final status = item['status'] as String;
    if (status != DecorationStatus.active.name) {
      updated.add(item);
      continue;
    }

    final start = item['start'] as int;
    final end = item['end'] as int;
    final anchor = item['anchor'] as String;

    var shift = 0;
    var fullyCovered = false;
    var overlapped = false;
    for (final h in spans) {
      final delta = h.proposedLength - (h.baseEnd - h.baseStart);
      if (h.baseStart == h.baseEnd) {
        if (h.baseStart <= start) {
          shift += delta;
        } else if (h.baseStart < end) {
          overlapped = true;
        }
      } else {
        if (h.baseEnd <= start) {
          shift += delta;
        } else if (h.baseStart >= end) {
          // After mark: no effect.
        } else if (h.baseStart <= start && h.baseEnd >= end) {
          fullyCovered = true;
        } else {
          overlapped = true;
        }
      }
    }

    if (fullyCovered) {
      changed = true;
      updated.add({...item, 'status': DecorationStatus.rangeLost.name});
      continue;
    }
    if (overlapped) {
      changed = true;
      updated.add({...item, 'status': DecorationStatus.needsReview.name});
      continue;
    }

    final newStart = start + shift;
    final newEnd = end + shift;
    final validated = validateRange(resultBody, edges, (
      start: newStart,
      end: newEnd,
      anchor: anchor,
      status: DecorationStatus.active,
    ));
    if (validated.status != DecorationStatus.active) {
      changed = true;
      updated.add({...item, 'status': DecorationStatus.needsReview.name});
    } else if (newStart != start || newEnd != end) {
      changed = true;
      updated.add({...item, 'start': newStart, 'end': newEnd});
    } else {
      updated.add(item);
    }
  }

  return changed ? jsonEncode(updated) : payload;
}

List<_DecorationHunkSpan>? _parseSelectedHunkSpans(String? selectedHunksJson) {
  if (selectedHunksJson == null || selectedHunksJson.isEmpty) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(selectedHunksJson);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  final rawHunks = decoded['selected_hunks'];
  if (rawHunks is! List || rawHunks.isEmpty) return null;
  final spans = <_DecorationHunkSpan>[];
  for (final item in rawHunks) {
    if (item is! Map<String, dynamic>) return null;
    final baseStart = item['base_start'];
    final baseEnd = item['base_end'];
    final propStart = item['proposed_start'];
    final propEnd = item['proposed_end'];
    if (baseStart is! int ||
        baseEnd is! int ||
        propStart is! int ||
        propEnd is! int ||
        baseStart < 0 ||
        baseEnd < baseStart ||
        propStart < 0 ||
        propEnd < propStart) {
      return null;
    }
    spans.add((
      baseStart: baseStart,
      baseEnd: baseEnd,
      proposedLength: propEnd - propStart,
    ));
  }
  return spans;
}

String? _extractDecorationPayloadFromReferencesJson(String? referencesJson) {
  if (referencesJson == null || referencesJson.isEmpty) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(referencesJson);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  final raw = decoded['decoration_payload'];
  return raw is String ? raw : null;
}

String? _demoteAllActiveLegacyDecorationMarks(String? payload) {
  if (payload == null || payload.startsWith('\uFEFF')) return payload;
  final Object? decoded;
  try {
    decoded = jsonDecode(payload);
  } on FormatException {
    return payload;
  }
  if (decoded is! List) return payload;
  var changed = false;
  final updated = <Object?>[];
  for (final item in decoded) {
    if (item is Map<String, dynamic> &&
        item['start'] is int &&
        item['end'] is int &&
        item['anchor'] is String &&
        item['status'] == DecorationStatus.active.name) {
      changed = true;
      updated.add({...item, 'status': DecorationStatus.needsReview.name});
    } else {
      updated.add(item);
    }
  }
  return changed ? jsonEncode(updated) : payload;
}

/// Normalizes a legacy `revision_decoration` [payload] on a revision produced
/// by a historical `author_proposal_events` row (`apply` / `partial_apply` /
/// `redo` / `undo`).
///
/// When [payload] matches the pre-edit `decoration_payload` in
/// [beforeReferencesJson] verbatim across a body-changing AI edit
/// (`beforeBodySha256 != afterBodySha256`), it was copied untransformed by a
/// pre-fix build. In that case, if [selectedHunksJson] supplies valid hunk
/// spans, every `active` mark is deterministically shifted/transformed via
/// those spans (preventing an untransformed offset from accidentally matching
/// a duplicate word in [resultBody]). If hunk spans are unavailable or invalid,
/// all `active` marks are demoted to `needsReview` rather than risking silent
/// mis-attachment.
///
/// Otherwise, [validateLegacyDecorationPayload] demotes only marks that fail
/// UTF-16/grapheme/quote validation against [resultBody].
String? normalizeHistoricalAiDecorationPayload({
  required String? payload,
  required String resultBody,
  required String? operation,
  required String? beforeReferencesJson,
  required String? selectedHunksJson,
  required String? beforeBodySha256,
  required String? afterBodySha256,
  Set<int>? resultBoundaries,
}) {
  if (payload == null || payload.startsWith('\uFEFF')) return payload;
  final isForwardAiEdit =
      operation == 'apply' ||
      operation == 'partial_apply' ||
      operation == 'redo';
  final bodyChanged =
      beforeBodySha256 != null &&
      afterBodySha256 != null &&
      beforeBodySha256 != afterBodySha256;
  if (isForwardAiEdit && bodyChanged) {
    final beforeDeco = _extractDecorationPayloadFromReferencesJson(
      beforeReferencesJson,
    );
    if (beforeDeco != null && payload == beforeDeco) {
      final spans = _parseSelectedHunkSpans(selectedHunksJson);
      if (spans != null) {
        return _transformLegacyDecorationPayloadWithSpans(
          payload: payload,
          spans: spans,
          resultBody: resultBody,
          resultBoundaries: resultBoundaries,
        );
      }
      return _demoteAllActiveLegacyDecorationMarks(payload);
    }
  }
  return validateLegacyDecorationPayload(
    payload: payload,
    body: resultBody,
    boundaries: resultBoundaries,
  );
}

/// Validates legacy `revision_decoration` JSON marks against [body].
///
/// Any standard mark currently marked `active` whose UTF-16 range or quoted
/// anchor no longer matches [body] is demoted to `needsReview` while keeping
/// all original fields (`id`, `kind`, `start`, `end`, `anchor`, `reading`)
/// intact. Non-standard or BOM-prefixed payloads are preserved verbatim.
String? validateLegacyDecorationPayload({
  required String? payload,
  required String body,
  Set<int>? boundaries,
}) {
  if (payload == null || payload.startsWith('\uFEFF')) return payload;
  final Object? decoded;
  try {
    decoded = jsonDecode(payload);
  } on FormatException {
    return payload;
  }
  if (decoded is! List) return payload;

  final edges = boundaries ?? graphemeBoundaries(body);
  var changed = false;
  final updated = <Object?>[];

  for (final item in decoded) {
    if (item is! Map<String, dynamic> ||
        item['start'] is! int ||
        item['end'] is! int ||
        item['anchor'] is! String ||
        item['status'] is! String) {
      updated.add(item);
      continue;
    }
    if (item['status'] != DecorationStatus.active.name) {
      updated.add(item);
      continue;
    }
    final validated = validateRange(body, edges, (
      start: item['start'] as int,
      end: item['end'] as int,
      anchor: item['anchor'] as String,
      status: DecorationStatus.active,
    ));
    if (validated.status != DecorationStatus.active) {
      changed = true;
      updated.add({...item, 'status': DecorationStatus.needsReview.name});
    } else {
      updated.add(item);
    }
  }

  return changed ? jsonEncode(updated) : payload;
}
