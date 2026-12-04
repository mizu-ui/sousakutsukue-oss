part of 'store.dart';

typedef ManuscriptVersion = ({
  int revision,
  String? body,
  List<ManuscriptReference> references,
});

typedef _ReplacementDocument = ({
  String id,
  String name,
  int revision,
  String? body,
  bool hasDraft,
});

class ReplacementBlocked implements Exception {
  const ReplacementBlocked(this.message, {this.code, this.documentName});
  final String message;
  final String? code;
  final String? documentName;

  @override
  String toString() => message;
}

class ManuscriptReplacement {
  const ManuscriptReplacement._(
    this.id,
    this.name,
    this.before,
    this.after,
    this._starts,
    this._searchLength,
    this._replacementLength,
  );
  final String id;
  final String name;
  final String before;
  final String after;
  final List<int> _starts;
  final int _searchLength;
  final int _replacementLength;
  int get count => _starts.length;
  int get firstOffset => _starts.first;

  int _matchesEndingBy(int offset) {
    var low = 0;
    var high = count;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (_starts[middle] + _searchLength <= offset) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  int mapOffset(int offset) {
    if (offset < 0) return offset;
    final preceding = _matchesEndingBy(offset);
    if (preceding < count && _starts[preceding] < offset) {
      offset = _starts[preceding];
    }
    return offset + preceding * (_replacementLength - _searchLength);
  }

  AnchoredRange Function(AnchoredRange) _preservingRanges() {
    final boundaries = graphemeBoundaries(after);
    return (range) {
      if (range.status != DecorationStatus.active) return range;
      final preceding = _matchesEndingBy(range.start);
      if (preceding < count && _starts[preceding] < range.end) {
        throw ReplacementBlocked(
          '「$name」のリンク・アンカーに重なる一致があります。範囲を確認してください。',
          code: 'link_overlap',
          documentName: name,
        );
      }
      final shift = preceding * (_replacementLength - _searchLength);
      final moved = (
        start: range.start + shift,
        end: range.end + shift,
        anchor: range.anchor,
        status: range.status,
      );
      if (validateRange(after, boundaries, moved).status != range.status) {
        throw ReplacementBlocked(
          '「$name」のリンク・アンカーの境界を維持できません。',
          code: 'link_boundary',
          documentName: name,
        );
      }
      return moved;
    };
  }
}

class ReplacementPlan {
  const ReplacementPlan._(
    this._store,
    this._work,
    this.document,
    this._documents,
    this.changes,
    this.notationWarnings,
  );
  final Store _store;
  final String _work;
  final String? document;
  final List<_ReplacementDocument> _documents;
  final List<ManuscriptReplacement> changes;
  final Map<String, int> notationWarnings;
  int get count => changes.fold(0, (sum, item) => sum + item.count);
}

extension ManuscriptReplacementStore on Store {
  List<_ReplacementDocument> _replacementDocuments(String work, String? id) => [
    for (final row in db.select(
      '''
      WITH RECURSIVE visible(id) AS (
        SELECT nodes.id FROM nodes JOIN works ON works.id=nodes.work
        WHERE nodes.work=? AND nodes.parent IS NULL AND nodes.deleted=0 AND works.deleted=0
        UNION
        SELECT n.id FROM nodes n JOIN visible v ON n.parent=v.id
        WHERE n.work=? AND n.deleted=0
      )
      SELECT n.id,n.name,d.head,char(1)||r.body AS body,
             EXISTS(SELECT 1 FROM drafts WHERE doc=n.id) AS has_draft
      FROM visible v JOIN nodes n ON n.id=v.id JOIN documents d ON d.id=v.id
      JOIN revisions r ON r.doc=d.id AND r.rev=d.head
      WHERE n.kind='document' AND (? IS NULL OR d.id=?)
      ORDER BY n.position,n.id
    ''',
      [work, work, id, id],
    ))
      (
        id: row['id'] as String,
        name: row['name'] as String,
        revision: row['head'] as int,
        body: (row['body'] as String?)?.substring(1),
        hasDraft: row['has_draft'] != 0,
      ),
  ];

  ReplacementPlan previewReplacement(
    String work,
    String search,
    String replacement, {
    String? document,
  }) {
    if (search.isEmpty) {
      throw const ReplacementBlocked(
        '検索文字列を入力してください。',
        code: 'empty_search',
      );
    }
    if (search == replacement) {
      throw const ReplacementBlocked(
        '検索文字列と置換後の文字列が同じです。',
        code: 'same_text',
      );
    }
    if ([search, replacement].any(
      (value) => value.runes.any((rune) => rune >= 0xd800 && rune <= 0xdfff),
    )) {
      throw const ReplacementBlocked(
        '検索・置換文字列のUnicode境界が不正です。',
        code: 'invalid_unicode',
      );
    }
    final documents = _replacementDocuments(work, document);
    final changes = <ManuscriptReplacement>[];
    final warnings = <String, int>{};
    for (final row in documents) {
      _requireNoDraft(row);
      final before = row.body ?? '';
      final first = before.indexOf(search);
      if (first < 0) continue;
      final edges = graphemeBoundaries(before);
      final starts = <int>[];
      final after = StringBuffer();
      var consumed = 0;
      for (
        var start = first;
        start >= 0;
        start = before.indexOf(search, consumed)
      ) {
        final end = start + search.length;
        if (!edges.contains(start) || !edges.contains(end)) {
          throw ReplacementBlocked(
            '「${row.name}」に文字の途中で一致する箇所があります。',
            code: 'mid_grapheme',
            documentName: row.name,
          );
        }
        starts.add(start);
        after
          ..write(before.substring(consumed, start))
          ..write(replacement);
        consumed = end;
      }
      after.write(before.substring(consumed));
      final change = ManuscriptReplacement._(
        row.id,
        row.name,
        before,
        after.toString(),
        List.unmodifiable(starts),
        search.length,
        replacement.length,
      );
      _replacementVersion(row, change);
      changes.add(change);
      final count = _notationWarningCount(change);
      if (count > 0) warnings[row.id] = count;
    }
    return ReplacementPlan._(
      this,
      work,
      document,
      List.unmodifiable(documents),
      List.unmodifiable(changes),
      Map.unmodifiable(warnings),
    );
  }

  int _notationWarningCount(ManuscriptReplacement change) {
    final after = parseManuscriptNotation(change.after);
    var count = after.where((span) => span.issue != null).length;
    var next = 0;
    // A removed opening delimiter can turn the surviving token into ordinary
    // text. Report that loss separately from malformed syntax in the result.
    for (final before in parseManuscriptNotation(change.before)) {
      if (before.kind == NotationKind.invalid) continue;
      final start = change.mapOffset(before.start);
      final end = change.mapOffset(before.end);
      if (start == end) continue;
      while (next < after.length && after[next].end <= start) {
        next++;
      }
      if (next == after.length || after[next].start >= end) count++;
    }
    return count;
  }

  void _requireNoDraft(_ReplacementDocument row) {
    if (row.hasDraft) {
      throw ReplacementBlocked(
        '「${row.name}」に下書きがあります。保存または競合の解消後にやり直してください。',
        code: 'has_draft',
        documentName: row.name,
      );
    }
  }

  ManuscriptVersion _replacementVersion(
    _ReplacementDocument row,
    ManuscriptReplacement change,
  ) {
    final links = references.revision(row.id, row.revision);
    final transform = links.isEmpty ? null : change._preservingRanges();
    return (
      revision: row.revision,
      body: change.after,
      references: [
        for (final link in links)
          withReferenceRange(link, transform!(link.range)),
      ],
    );
  }

  Map<String, ManuscriptVersion> applyReplacement(ReplacementPlan plan) {
    if (!identical(plan._store, this)) throw StateError('作品の保存先が変わりました。');
    if (plan.changes.isEmpty) return const {};
    return _write(() {
      final live = _replacementDocuments(plan._work, plan.document);
      for (final row in live) {
        _requireNoDraft(row);
      }
      if (live.length != plan._documents.length ||
          Iterable<int>.generate(live.length)
              .any((i) => live[i] != plan._documents[i])) {
        throw const ReplacementBlocked(
          'プレビュー後に本文・版または対象文書が変わりました。もう一度確認してください。',
          code: 'doc_changed',
        );
      }
      final byId = {for (final row in live) row.id: row};
      return {
        for (final change in plan.changes)
          change.id: _publishProtectedVersion(
            byId[change.id]!,
            _replacementVersion(byId[change.id]!, change),
          ),
      };
    });
  }

  List<({int revision, String created})> manuscriptHistory(String document) => [
    for (final row in db.select(
      'SELECT rev,created FROM revisions WHERE doc=? ORDER BY rev DESC',
      [document],
    ))
      (revision: row['rev'] as int, created: row['created'] as String),
  ];

  ManuscriptVersion manuscriptVersion(String document, int revision) => (
    revision: revision,
    body:
        (db.select(
                  'SELECT char(1)||body AS body FROM revisions WHERE doc=? AND rev=?',
                  [document, revision],
                ).single['body']
                as String?)
            ?.substring(1),
    references: references.revision(document, revision),
  );

  ManuscriptVersion restoreManuscriptVersion(
    String work,
    String document,
    int expectedRevision,
    int revision,
  ) => _write(() {
    final row = _replacementDocuments(work, document).singleOrNull;
    if (row == null || row.revision != expectedRevision) {
      throw const ReplacementBlocked(
        '文書または現在の版が変わりました。履歴を開き直してください。',
        code: 'history_changed',
      );
    }
    _requireNoDraft(row);
    return _publishProtectedVersion(
      row,
      manuscriptVersion(document, revision),
      referenceSource: revision,
    );
  });

  ManuscriptVersion _publishProtectedVersion(
    _ReplacementDocument row,
    ManuscriptVersion version, {
    int? referenceSource,
  }) {
    final key = newId();
    _storeDraft(
      key,
      row.id,
      row.revision,
      version.body ?? '',
      version.references,
      referenceSource: referenceSource,
    );
    final next = _publishRevision(
      key,
      row.id,
      row.revision,
      version.body,
      version.references,
    );
    return (revision: next, body: version.body, references: version.references);
  }
}
