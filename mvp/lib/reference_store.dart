import 'package:characters/characters.dart';
import 'package:sqlite3/sqlite3.dart';

import 'manuscript_decoration.dart';
import 'manuscript_reference.dart';

const _fields = '''
  id TEXT NOT NULL,
  name TEXT,
  target_doc TEXT,
  target_anchor TEXT,
  start INTEGER NOT NULL,
  end INTEGER NOT NULL,
  quote TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('active','needsReview','rangeLost')),
  CHECK(start >= 0 AND end > start),
  CHECK((name IS NOT NULL AND target_doc IS NULL AND target_anchor IS NULL)
    OR (name IS NULL AND target_doc IS NOT NULL))''';

const referenceSchema =
    '''
CREATE TABLE revision_reference(
  doc TEXT NOT NULL, rev INTEGER NOT NULL,
  $_fields,
  PRIMARY KEY(doc,rev,id), FOREIGN KEY(doc,rev) REFERENCES revisions(doc,rev) ON DELETE CASCADE
);
CREATE TABLE draft_reference(
  draft TEXT NOT NULL REFERENCES drafts(id) ON DELETE CASCADE,
  $_fields,
  PRIMARY KEY(draft,id)
);
CREATE INDEX reference_target ON revision_reference(target_doc,target_anchor,doc,rev)
  WHERE target_doc IS NOT NULL;
CREATE INDEX draft_reference_target ON draft_reference(target_doc,target_anchor,draft)
  WHERE target_doc IS NOT NULL;
CREATE INDEX draft_for_document ON drafts(doc,base,updated DESC,id);
''';

typedef ReferenceDocument = ({
  Row node,
  String workName,
  List<String> ancestors,
});

class ReferenceStore {
  ReferenceStore(this.db, {this.project});

  final String? project;

  final Database db;

  static ManuscriptReference _read(Row row) => (
    id: row['id'] as String,
    name: row['preserved_name'] != null
        ? (row['preserved_name'] as String).substring(1)
        : row['name'] as String?,
    target: row['target_doc'] == null
        ? null
        : (
            document: row['target_doc'] as String,
            anchor: row['target_anchor'] as String?,
            project: row['target_project'] as String?,
          ),
    range: (
      start: row['start'] as int,
      end: row['end'] as int,
      anchor: (row['preserved_quote'] as String).substring(1),
      status: DecorationStatus.values.byName(row['status'] as String),
    ),
  );

  List<ManuscriptReference> revision(String doc, int rev) {
    final rows = db.select(
      'SELECT *,char(1)||name AS preserved_name,char(1)||quote AS preserved_quote FROM revision_reference WHERE doc=? AND rev=? ORDER BY id',
      [doc, rev],
    );
    if (rows.isEmpty) return const [];
    final body =
        (db.select(
                  'SELECT char(1)||body AS body FROM revisions WHERE doc=? AND rev=?',
                  [doc, rev],
                ).single['body']
                as String?)
            ?.substring(1) ??
        '';
    return validateReferences(body, rows.map(_read).toList());
  }

  List<ManuscriptReference> draft(String key) {
    final rows = db.select(
      'SELECT *,char(1)||name AS preserved_name,char(1)||quote AS preserved_quote FROM draft_reference WHERE draft=? ORDER BY id',
      [key],
    );
    if (rows.isEmpty) return const [];
    final body =
        (db.select('SELECT char(1)||body AS body FROM drafts WHERE id=?', [
                  key,
                ]).single['body']
                as String)
            .substring(1);
    return validateReferences(body, rows.map(_read).toList());
  }

  List<ManuscriptReference> forSave(
    String doc,
    int rev,
    String body,
    List<ManuscriptReference>? references,
  ) {
    if (references != null) {
      return [...validateReferences(body, references)]
        ..sort((a, b) => a.id.compareTo(b.id));
    }
    final existing = revision(doc, rev);
    if (existing.isEmpty) return existing;
    final original =
        (db.select(
                  'SELECT char(1)||body AS body FROM revisions WHERE doc=? AND rev=?',
                  [doc, rev],
                ).single['body']
                as String?)
            ?.substring(1) ??
        '';
    return original == body
        ? existing
        : [
            for (final item in existing)
              withReferenceRange(item, reviewRange(item.range)),
          ];
  }

  List<Object?> _values(ManuscriptReference item) => [
    item.id,
    item.name,
    item.target?.document,
    item.target?.anchor,
    item.range.start,
    item.range.end,
    item.range.anchor,
    item.range.status.name,
  ];

  Map<String, Row> _targetHistory(
    String table,
    String where,
    List<Object?> keys,
  ) => {
    for (final row in db.select(
      'SELECT id,target_doc,target_anchor,target_project,target_warning FROM "$table" WHERE $where',
      keys,
    ))
      row['id'] as String: row,
  };

  List<Object?> _projectTarget(ManuscriptReference item, Row? prior) {
    if (project == null) return const [];
    final target = item.target;
    return [
      target?.project,
      if (target == null)
        null
      else if (prior != null &&
          prior['target_doc'] == target.document &&
          prior['target_anchor'] == target.anchor &&
          prior['target_project'] == target.project)
        prior['target_warning']
      else if (target.project == null)
        'missing_target_document'
      else
        null,
    ];
  }

  void writeDraft(
    String key,
    List<ManuscriptReference> references, {
    required String document,
    required int base,
    void Function(ManuscriptReference)? afterWrite,
  }) {
    final previous = project == null || references.isEmpty
        ? const <String, Row>{}
        : {
            ..._targetHistory('revision_reference', 'doc=? AND rev=?', [
              document,
              base,
            ]),
            ..._targetHistory('draft_reference', 'draft=?', [key]),
          };
    db.execute('DELETE FROM draft_reference WHERE draft=?', [key]);
    final sql = project == null
        ? 'INSERT INTO draft_reference VALUES(?,?,?,?,?,?,?,?,?)'
        : '''INSERT INTO draft_reference(draft,id,name,target_doc,target_anchor,start,end,quote,status,target_project,target_warning)
             VALUES(?,?,?,?,?,?,?,?,?,?,?)''';
    if (references.isEmpty) return;
    final statement = db.prepare(sql);
    try {
      for (final item in references) {
        statement.execute([
          key,
          ..._values(item),
          ..._projectTarget(item, previous[item.id]),
        ]);
        afterWrite?.call(item);
      }
    } finally {
      statement.close();
    }
  }

  void writeRevision(
    String doc,
    int rev,
    List<ManuscriptReference> references, {
    String? draft,
    void Function(ManuscriptReference)? afterWrite,
  }) {
    if (references.isEmpty) return;
    final previous = project == null
        ? const <String, Row>{}
        : {
            ..._targetHistory('revision_reference', 'doc=? AND rev=?', [
              doc,
              rev - 1,
            ]),
            if (draft != null)
              ..._targetHistory('draft_reference', 'draft=?', [draft]),
          };
    final sql = project == null
        ? 'INSERT INTO revision_reference VALUES(?,?,?,?,?,?,?,?,?,?)'
        : '''INSERT INTO revision_reference(doc,rev,id,name,target_doc,target_anchor,start,end,quote,status,target_project,target_warning)
             VALUES(?,?,?,?,?,?,?,?,?,?,?,?)''';
    final statement = db.prepare(sql);
    try {
      for (final item in references) {
        statement.execute([
          doc,
          rev,
          ..._values(item),
          ..._projectTarget(item, previous[item.id]),
        ]);
        afterWrite?.call(item);
      }
    } finally {
      statement.close();
    }
  }

  ReferenceDocument? locate(String id) {
    final rows = db.select(
      '''
      WITH RECURSIVE lineage(id,work,parent,name,kind,position,deleted) AS (
        SELECT id,work,parent,name,kind,position,deleted FROM nodes WHERE id=? AND EXISTS (SELECT 1 FROM documents WHERE documents.id=nodes.id)
        UNION
        SELECT n.id,n.work,n.parent,n.name,n.kind,n.position,n.deleted
        FROM nodes n JOIN lineage l ON n.id=l.parent AND n.work=l.work
      )
      SELECT lineage.*,works.name AS work_name,works.deleted AS work_deleted
      FROM lineage JOIN works ON works.id=lineage.work
    ''',
      [id],
    );
    final node = rows.where((row) => row['id'] == id).firstOrNull;
    if (node == null ||
        node['kind'] != 'document' ||
        rows.any((row) => row['deleted'] != 0 || row['work_deleted'] != 0) ||
        !rows.any((row) => row['parent'] == null)) {
      return null;
    }
    return (
      node: node,
      workName: node['work_name'] as String,
      ancestors: [for (final row in rows.skip(1)) row['id'] as String],
    );
  }

  List<ManuscriptReference> forOpen(String doc) {
    final row = db
        .select(
          '''
      SELECT head,(SELECT id FROM drafts WHERE doc=d.id AND base=d.head
        ORDER BY updated DESC,id LIMIT 1) AS pending
      FROM documents d WHERE id=?
    ''',
          [doc],
        )
        .firstOrNull;
    if (row == null) return const [];
    final pending = row['pending'] as String?;
    return pending == null ? revision(doc, row['head'] as int) : draft(pending);
  }

  String get _targetProjectColumn =>
      project == null ? 'NULL' : 'r.target_project';
  String get _scopeTarget => project == null ? '' : 'AND r.target_project=?';

  String get _currentLinks =>
      '''
      WITH affected(doc) AS (
        SELECT r.doc FROM revision_reference r WHERE r.target_doc=? $_scopeTarget
        UNION
        SELECT d.doc FROM draft_reference r JOIN drafts d ON d.id=r.draft WHERE r.target_doc=? $_scopeTarget
      ), current_view AS (
        SELECT id,head,(
          SELECT id FROM drafts WHERE doc=d.id AND base=d.head ORDER BY updated DESC,id LIMIT 1
        ) AS pending FROM documents d JOIN affected ON affected.doc=d.id
      ), links AS (
        SELECT r.doc,r.rev,r.id,r.name,r.target_doc,r.target_anchor,r.start,r.end,r.quote,r.status,
          $_targetProjectColumn AS target_project,NULL AS draft FROM revision_reference r
        JOIN current_view v ON v.id=r.doc AND v.head=r.rev AND v.pending IS NULL
        WHERE r.target_doc=? $_scopeTarget
        UNION ALL
        SELECT v.id,v.head,r.id,r.name,r.target_doc,r.target_anchor,r.start,r.end,r.quote,r.status,
          $_targetProjectColumn,r.draft
        FROM draft_reference r JOIN current_view v ON v.pending=r.draft WHERE r.target_doc=? $_scopeTarget
      )
  ''';

  List<Object?> _targetParameters(String target, String? targetProject) => [
    for (var i = 0; i < 4; i++) ...[
      target,
      if (project != null) targetProject ?? project,
    ],
  ];

  int backlinkCount(String target, {String? targetProject}) =>
      db
              .select(
                '$_currentLinks SELECT count(*) AS total FROM links',
                _targetParameters(target, targetProject),
              )
              .single['total']
          as int;

  int availableBacklinkCount(String document, String targetProject) {
    final rows = db.select(
      '$_currentLinks SELECT doc,count(*) AS total FROM links GROUP BY doc',
      _targetParameters(document, targetProject),
    );
    var count = 0;
    for (final row in rows) {
      if (locate(row['doc'] as String) != null) count += row['total'] as int;
    }
    return count;
  }

  List<Backlink> backlinks(
    String target, {
    String? anchor,
    String? targetProject,
  }) {
    db.execute('BEGIN');
    try {
      return _backlinks(target, anchor, targetProject);
    } finally {
      db.execute('ROLLBACK');
    }
  }

  List<Backlink> _backlinks(
    String target,
    String? anchor,
    String? targetProject,
  ) {
    final rows = db.select(
      '''
      $_currentLinks
      SELECT links.*,char(1)||links.quote AS preserved_quote,n.name AS document_name,w.name AS work_name
      FROM links JOIN nodes n ON n.id=links.doc JOIN works w ON w.id=n.work
      WHERE (? IS NULL OR links.target_anchor=?)
      ORDER BY w.name,n.name,links.doc,links.start,links.id
    ''',
      [..._targetParameters(target, targetProject), anchor, anchor],
    );
    final sources = <(String, int, String?), (String, Set<int>)>{};
    final result = <Backlink>[];
    for (final row in rows) {
      final doc = row['doc'] as String;
      final rev = row['rev'] as int;
      final draft = row['draft'] as String?;
      final (body, boundaries) = sources.putIfAbsent((doc, rev, draft), () {
        final body =
            ((draft == null
                            ? db.select(
                                'SELECT char(1)||body AS body FROM revisions WHERE doc=? AND rev=?',
                                [doc, rev],
                              )
                            : db.select(
                                'SELECT char(1)||body AS body FROM drafts WHERE id=?',
                                [draft],
                              ))
                        .single['body']
                    as String?)
                ?.substring(1) ??
            '';
        return (body, graphemeBoundaries(body));
      });
      final record = _read(row);
      final range = validateRange(body, boundaries, record.range);
      final link = withReferenceRange(record, range);
      final active = range.status == DecorationStatus.active;
      result.add((
        document: doc,
        project: project,
        documentName: row['document_name'] as String,
        workName: row['work_name'] as String,
        link: link,
        excerpt: active
            ? body
                      .substring(0, range.start)
                      .characters
                      .takeLast(16)
                      .toString() +
                  range.anchor +
                  body.substring(range.end).characters.take(16).toString()
            : range.anchor,
      ));
    }
    return result;
  }
}
