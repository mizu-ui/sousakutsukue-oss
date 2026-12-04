import 'dart:typed_data';

import 'package:crypto/crypto.dart';

typedef SearchDocument = ({String id, String title});
typedef SearchBody = ({String body, String version});
typedef SearchRange = ({int start, int end});
typedef DocumentSearchMarks = ({Uint32List offsets, int length, int current});
typedef SearchHit = ({
  String work,
  SearchDocument document,
  String version,
  SearchRange range,
  String match,
  String before,
  String after,
});
typedef SearchGroup = ({int documentCount, List<SearchHit> hits});
typedef SearchCursor = ({int document, int offset});
typedef SearchPage = ({List<SearchGroup> groups, SearchCursor? next});

/// Literal and case-sensitive, with non-overlapping UTF-16 ranges.
Iterable<int> literalMatches(String body, String query, {int from = 0}) sync* {
  if (query.isEmpty || from < 0 || from > body.length) return;
  for (
    var offset = body.indexOf(query, from);
    offset >= 0;
    offset = body.indexOf(query, offset + query.length)
  ) {
    yield offset;
  }
}

Uint32List documentSearchOffsets(String body, String query) =>
    Uint32List.fromList(literalMatches(body, query).toList());

/// Hash UTF-16 code units exactly, keeping only a small reusable byte buffer.
String searchFingerprint(String body) {
  final result = _DigestSink();
  final hash = sha256.startChunkedConversion(result);
  final bytes = ByteData(8192);
  final chunk = bytes.buffer.asUint8List();
  var length = 0;
  for (var i = 0; i < body.length; i++) {
    bytes.setUint16(length, body.codeUnitAt(i), Endian.little);
    length += 2;
    if (length == chunk.length) {
      hash.add(chunk);
      length = 0;
    }
  }
  hash.addSlice(chunk, 0, length, true);
  return result.value.toString();
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

bool stillMatches(SearchHit hit, SearchBody body) {
  final range = hit.range;
  return hit.version == body.version &&
      range.start >= 0 &&
      range.end <= body.body.length &&
      range.end - range.start == hit.match.length &&
      body.body.startsWith(hit.match, range.start);
}

/// Does not retain any bodies. The caller supplies a fresh snapshot per document.
class ManuscriptSearch {
  const ManuscriptSearch(this.work, this.documents, this.read);
  final String work;
  final List<SearchDocument> documents;
  final SearchBody? Function(String id) read;

  /// Counts matches only for documents with hits on this page.
  /// The next cursor indicates unscanned results, including possibly no matches.
  Future<SearchPage?> page(
    String query, {
    SearchCursor start = (document: 0, offset: 0),
    int limit = 60,
    required bool Function() cancelled,
  }) async {
    if (query.isEmpty || limit <= 0) {
      return (groups: const <SearchGroup>[], next: null);
    }
    final groups = <SearchGroup>[];
    var remaining = limit;
    for (var i = start.document; i < documents.length; i++) {
      await Future<void>.delayed(Duration.zero);
      if (cancelled()) return null;
      final doc = documents[i];
      final source = read(doc.id);
      if (source == null) continue;
      final body = source.body;
      final hits = <SearchHit>[];
      var count = 0;
      int? next;
      final after = i == start.document ? start.offset : 0;
      for (final offset in literalMatches(body, query)) {
        count++;
        if (count % 2048 == 0) {
          await Future<void>.delayed(Duration.zero);
          if (cancelled()) return null;
        }
        if (offset < after) continue;
        if (remaining == 0) {
          next ??= offset;
          continue;
        }
        final end = offset + query.length;
        hits.add((
          work: work,
          document: doc,
          version: source.version,
          range: (start: offset, end: end),
          match: query,
          before: body.substring(
            _safeContext(body, offset - 24, false),
            offset,
          ),
          after: body.substring(end, _safeContext(body, end + 24, true)),
        ));
        remaining--;
      }
      if (hits.isNotEmpty) groups.add((documentCount: count, hits: hits));
      if (next != null)
        return (groups: groups, next: (document: i, offset: next));
      if (remaining == 0 && i + 1 < documents.length) {
        return (groups: groups, next: (document: i + 1, offset: 0));
      }
    }
    return (groups: groups, next: null);
  }
}

int _safeContext(String body, int proposed, bool forward) {
  final offset = proposed.clamp(0, body.length);
  if (offset < body.length &&
      offset > 0 &&
      body.codeUnitAt(offset) >= 0xdc00 &&
      body.codeUnitAt(offset) <= 0xdfff) {
    return offset + (forward ? 1 : -1);
  }
  return offset;
}
