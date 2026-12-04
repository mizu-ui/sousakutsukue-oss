import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'ai_proposal_schema.dart';
import 'author_review_schema.dart';
import 'editor_project_format.dart';
import 'exclusive_file.dart';
import 'manuscript_decoration.dart';
import 'manuscript_notation.dart';
import 'manuscript_reference.dart';
import 'reference_store.dart';
import 'sqlite_open.dart';

part 'legacy_store_open.dart';
part 'manuscript_replacement.dart';

const standardFolders = [
  '本文',
  'ストーリー',
  '登場人物',
  '世界観',
  '時系列',
  '伏線・情報開示',
  '作品設計',
  '参考資料',
  'メモ・アイデア',
  'IF・旧設定',
];
const applicationId = 0x4e4f564c;
const schemaVersion = 3;
String newId() => const Uuid().v4();

const schema = '''
CREATE TABLE works(id TEXT PRIMARY KEY, name TEXT NOT NULL, position INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0);
CREATE TABLE nodes(id TEXT PRIMARY KEY, work TEXT NOT NULL REFERENCES works(id), parent TEXT, name TEXT NOT NULL,
  kind TEXT NOT NULL CHECK(kind IN ('folder','document')), position INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0,
  UNIQUE(work,id), FOREIGN KEY(work,parent) REFERENCES nodes(work,id));
CREATE UNIQUE INDEX sibling_order ON nodes(work,coalesce(parent,''),position);
CREATE TABLE documents(id TEXT PRIMARY KEY REFERENCES nodes(id), head INTEGER NOT NULL,
  FOREIGN KEY(id,head) REFERENCES revisions(doc,rev) DEFERRABLE INITIALLY DEFERRED);
CREATE TABLE revisions(doc TEXT NOT NULL REFERENCES documents(id), rev INTEGER NOT NULL, body TEXT,
  created TEXT NOT NULL, PRIMARY KEY(doc,rev));
CREATE TABLE drafts(id TEXT PRIMARY KEY, doc TEXT NOT NULL REFERENCES documents(id), base INTEGER NOT NULL,
  body TEXT NOT NULL, updated TEXT NOT NULL, FOREIGN KEY(doc,base) REFERENCES revisions(doc,rev));
CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE import_intent(id TEXT PRIMARY KEY, payload TEXT NOT NULL);
CREATE TABLE import_receipt(id TEXT PRIMARY KEY REFERENCES import_intent(id), result TEXT NOT NULL);
CREATE TABLE normal_import(source TEXT PRIMARY KEY, request TEXT NOT NULL REFERENCES import_receipt(id));
CREATE TABLE legacy_raw(request TEXT NOT NULL REFERENCES import_intent(id), source_table TEXT NOT NULL,
  legacy_id INTEGER NOT NULL, target TEXT, data TEXT NOT NULL, PRIMARY KEY(request,source_table,legacy_id));
''';

const decorationSchema = '''
CREATE TABLE revision_decoration(doc TEXT NOT NULL, rev INTEGER NOT NULL, payload TEXT NOT NULL,
  PRIMARY KEY(doc,rev), FOREIGN KEY(doc,rev) REFERENCES revisions(doc,rev) ON DELETE CASCADE);
CREATE TABLE draft_decoration(draft TEXT PRIMARY KEY NOT NULL REFERENCES drafts(id) ON DELETE CASCADE,
  payload TEXT NOT NULL);
''';

T atomic<T>(Database db, T Function() event) {
  db.execute('BEGIN IMMEDIATE');
  try {
    final result = event();
    db.execute('COMMIT');
    return result;
  } catch (_) {
    if (!db.autocommit) db.execute('ROLLBACK');
    rethrow;
  }
}

String timestamp() => DateTime.now().toUtc().toIso8601String();

class SaveConflict implements Exception {
  @override
  String toString() => '別の保存で本文が更新されました。下書きを保持しました。';
}

class Store {
  Store._(this.db, {this.project, void Function(ProjectWritePoint)? checkpoint})
    : references = ReferenceStore(db, project: project),
      _checkpoint = checkpoint;
  final String? project;
  final void Function(ProjectWritePoint)? _checkpoint;
  ProjectStoreScope? projectScope;

  static Store openEditorProject(
    String path,
    String project, {
    required void Function(Database) verify,
    void Function(ProjectWritePoint)? checkpoint,
  }) {
    final db = openSqliteDatabase(path, mode: OpenMode.readWrite);
    try {
      db.execute(
        'PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; PRAGMA busy_timeout=4000',
      );
      verify(db);
      if (db
              .select('SELECT project FROM migration_metadata')
              .single['project'] !=
          project) {
        throw const FormatException('作品の保存先が一致しません。');
      }
      db.execute('PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL');
      return Store._(db, project: project, checkpoint: checkpoint);
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  T _write<T>(T Function() action) => atomic(db, () {
    if (project != null) {
      verifiedEditorTicket(db);
      db.execute('PRAGMA defer_foreign_keys=ON');
    }
    final value = action();
    if (project != null) {
      db.execute(
        'UPDATE editor_state SET ticket=ticket+1,dirty=0 WHERE slot=1 AND dirty=1',
      );
    }
    return value;
  });

  T runAuthorTransaction<T>(T Function() action) => _write(action);

  Store? resolveTargetStore(ReferenceTarget target) {
    if (project == null) return target.project == null ? this : null;
    if (target.project == project) return this;
    return projectScope?.find(target.project);
  }

  List<Backlink> backlinksTo(String document, {String? anchor}) {
    if (project == null || projectScope == null) {
      return references.backlinks(document, anchor: anchor);
    }
    return [
      for (final source in projectScope!.stores)
        for (final link in source.references.backlinks(
          document,
          anchor: anchor,
          targetProject: project,
        ))
          if (source.references.locate(link.document) != null) link,
    ];
  }

  int backlinkCountTo(String document) {
    final id = project;
    final scope = projectScope;
    if (id == null || scope == null) return references.backlinkCount(document);
    return scope.stores.fold(
      0,
      (count, source) =>
          count + source.references.availableBacklinkCount(document, id),
    );
  }

  final Database db;
  final ReferenceStore references;

  static int inspectLibrary(File file) =>
      _checkedLibraryRead(file, (_, version) => version);

  static Store open(
    String path, {
    bool create = false,
    void Function(LibraryWritePoint)? checkpoint,
  }) {
    final file = File(path);
    if (create) _createLibrary(file, checkpoint);
    _requireCurrentLibrary(inspectLibrary(file));
    final db = openSqliteDatabase(file.path, mode: OpenMode.readWrite);
    try {
      _libraryPragmas(db);
      db.execute('BEGIN');
      try {
        _requireCurrentLibrary(verifySchema(db));
        integrity(db);
      } finally {
        db.execute('ROLLBACK');
      }
      db.execute('PRAGMA synchronous=FULL');
      return Store._(db);
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  /// Returns the schema version after matching the complete known schema.
  static int verifySchema(Database db) {
    final version = db.select('PRAGMA user_version').single.values.single;
    if (db.select('PRAGMA application_id').single.values.single !=
            applicationId ||
        (!const [
          1,
          2,
          schemaVersion,
          legacyProposalSchemaVersion,
          legacyAuthorReviewSchemaVersion,
        ].contains(version))) {
      throw const FormatException('このSQLiteの形式またはスキーマ版には対応していません。');
    }
    const query =
        'SELECT type,name,sql FROM sqlite_schema WHERE sql IS NOT NULL ORDER BY type,name';
    final expected = sqlite3.openInMemory();
    try {
      expected.execute(schema);
      if (version != 1) expected.execute(decorationSchema);
      if (version == schemaVersion ||
          version == legacyProposalSchemaVersion ||
          version == legacyAuthorReviewSchemaVersion) {
        expected.execute(referenceSchema);
      }
      if (version == legacyProposalSchemaVersion ||
          version == legacyAuthorReviewSchemaVersion) {
        expected.execute(aiProposalSchema);
      }
      if (version == legacyAuthorReviewSchemaVersion) {
        expected.execute(authorReviewSchema);
      }
      if (jsonEncode(expected.select(query)) != jsonEncode(db.select(query))) {
        throw const FormatException('データベースの構造が一致しません。');
      }
    } finally {
      expected.close();
    }
    return version as int;
  }

  static void integrity(Database db) {
    final checks = db.select('PRAGMA integrity_check');
    if (checks.length != 1 ||
        checks.single.values.single != 'ok' ||
        db.select('PRAGMA foreign_key_check').isNotEmpty) {
      throw const FormatException('SQLiteの整合性検査に失敗しました。');
    }
  }

  void close() => db.close();
  List<Row> works() => db.select('SELECT * FROM works ORDER BY position,id');
  List<Row> nodes(String work) => db.select(
    'SELECT * FROM nodes WHERE work=? ORDER BY position,id',
    [work],
  );
  List<Row> drafts() => db.select('''
    SELECT drafts.*,nodes.name FROM drafts JOIN nodes ON nodes.id=drafts.doc
    ORDER BY updated DESC,id
  ''');

  Map<String, Object?>? pendingDraft(
    String document,
    int base, {
    String? recovery,
  }) {
    final where = recovery == null
        ? 'doc=? AND base=? ORDER BY updated DESC,id LIMIT 1'
        : 'doc=? AND id=?';
    final row = db.select(
      'SELECT id,doc,base,updated,char(1)||body AS body FROM drafts WHERE $where',
      [document, recovery ?? base],
    ).firstOrNull;
    return row == null ? null : _decodeManuscriptRow(row);
  }

  Row? node(String id) =>
      db.select('SELECT * FROM nodes WHERE id=?', [id]).firstOrNull;

  void checkIntegrity() => integrity(db);

  void _editStatement(String sql, List<Object?> args) {
    if (project == null) {
      db.execute(sql, args);
    } else {
      _write(() => db.execute(sql, args));
    }
  }

  String? setting(String key) =>
      db.select('SELECT value FROM settings WHERE key=?', [
            key,
          ]).firstOrNull?['value']
          as String?;

  void setSetting(String key, String value) => _editStatement(
    'INSERT INTO settings VALUES (?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
    [key, value],
  );

  void setRecentDocument(String? work, String? document) => _write(() {
    db.execute(
      "INSERT INTO settings VALUES ('work',?),('document',?) "
      'ON CONFLICT(key) DO UPDATE SET value=excluded.value',
      [work ?? '', document ?? ''],
    );
  });

  List<String> get template => setting('template') == null
      ? [...standardFolders]
      : List<String>.from(jsonDecode(setting('template')!) as List);
  void setTemplate(List<String> folders) =>
      setSetting('template', jsonEncode(folders));

  String createWork(String name, {bool useTemplate = true}) => _write(() {
    final id = insertWork(name);
    if (useTemplate) {
      for (final name in template) {
        insertNode(id, null, name, true);
      }
    }
    return id;
  });

  String insertWork(String name, {String? id}) {
    if (project != null) throw StateError('プロジェクトには一作品を格納します。');
    id ??= newId();
    db.execute(
      'INSERT INTO works(id,name,position) VALUES(?,?,(SELECT coalesce(max(position)+1,0) FROM works))',
      [id, name],
    );
    return id;
  }

  int _nextPosition(String work, String? parent) {
    final maxVal = db.select(
      'SELECT max(position) AS m FROM nodes WHERE work=? AND parent IS ?',
      [work, parent],
    ).single['m'];
    if (maxVal == null) return 0;
    final maxInt = maxVal as int;
    if (maxInt == 0x7FFFFFFFFFFFFFFF) {
      throw StateError('位置番号が64ビット整数上限に達しているため挿入できません。');
    }
    return maxInt + 1;
  }

  String createNode(String work, String? parent, String name, bool folder) =>
      _write(() => insertNode(work, parent, name, folder));

  String insertNode(
    String work,
    String? parent,
    String name,
    bool folder, {
    String? body = '',
    String? id,
    String? created,
    int? position,
  }) {
    _checkParent(work, parent);
    id ??= newId();
    final int targetPosition;
    if (position == null) {
      targetPosition = _nextPosition(work, parent);
    } else {
      final visibleSiblings = db.select(
        'SELECT id, position FROM nodes WHERE work=? AND parent IS ? AND deleted=0 ORDER BY position ASC, id ASC',
        [work, parent],
      );
      if (position < 0 || position > visibleSiblings.length) {
        throw RangeError.range(position, 0, visibleSiblings.length, 'position');
      }
      if (position == visibleSiblings.length) {
        final maxRow = db.select(
          'SELECT max(position) AS m FROM nodes WHERE work=? AND parent IS ?',
          [work, parent],
        ).single['m'];
        if (maxRow is int && maxRow == 0x7FFFFFFFFFFFFFFF) {
          throw StateError('位置番号が64ビット整数上限に達しているため挿入できません。');
        }
        targetPosition = _nextPosition(work, parent);
      } else {
        targetPosition = visibleSiblings[position]['position'] as int;
        // Shift ONLY the exact rows at or after targetPosition by +1 using
        // temporary unique positions strictly below the current minimum so
        // pre-existing negative positions are never touched and int64 overflow
        // is rejected cleanly with full rollback.
        final toShift = db.select(
          'SELECT id, position FROM nodes WHERE work=? AND parent IS ? AND position >= ? ORDER BY position DESC, id DESC',
          [work, parent, targetPosition],
        );
        for (final row in toShift) {
          if ((row['position'] as int) == 0x7FFFFFFFFFFFFFFF) {
            throw StateError('位置番号が64ビット整数上限に達しているため順序を保持して挿入できません。');
          }
        }
        final minPos =
            db.select(
                  'SELECT coalesce(min(position), 0) AS m FROM nodes WHERE work=? AND parent IS ?',
                  [work, parent],
                ).single['m']
                as int;
        final baseMin = minPos < 0 ? minPos : 0;
        // Check that we have enough headroom above minInt64 without overflow.
        if (baseMin < -0x8000000000000000 + toShift.length) {
          throw StateError('位置番号の一時退避領域が不足しているため挿入できません。');
        }
        var tempPos = baseMin - 1;
        for (final row in toShift) {
          db.execute('UPDATE nodes SET position=? WHERE id=?', [
            tempPos,
            row['id'],
          ]);
          tempPos--;
        }
        for (final row in toShift) {
          db.execute('UPDATE nodes SET position=? WHERE id=?', [
            (row['position'] as int) + 1,
            row['id'],
          ]);
        }
      }
    }
    db.execute(
      'INSERT INTO nodes(id,work,parent,name,kind,position,deleted) VALUES(?,?,?,?,?,?,0)',
      [
        id,
        work,
        parent,
        name,
        folder ? 'folder' : 'document',
        targetPosition,
      ],
    );
    if (!folder) {
      db.execute('INSERT INTO documents VALUES(?,0)', [id]);
      db.execute('INSERT INTO revisions VALUES(?,0,?,?)', [
        id,
        body,
        created ?? timestamp(),
      ]);
    }
    return id;
  }

  void _checkParent(String work, String? parent, {String? moving}) {
    if (db.select('SELECT id FROM works WHERE id=? AND deleted=0', [
      work,
    ]).isEmpty) {
      throw StateError('有効な作品を選んでください。');
    }
    final seen = <String>{if (moving != null) moving};
    while (parent != null) {
      if (!seen.add(parent)) throw StateError('自分自身や配下には移動できません。');
      final row = db.select(
        "SELECT parent FROM nodes WHERE work=? AND id=? AND kind='folder' AND deleted=0",
        [work, parent],
      ).firstOrNull;
      if (row == null) throw StateError('有効な移動先フォルダを選んでください。');
      parent = row['parent'] as String?;
    }
  }

  void renameWork(String id, String name) =>
      _editStatement('UPDATE works SET name=? WHERE id=?', [name, id]);
  void renameNode(String id, String name) =>
      _editStatement('UPDATE nodes SET name=? WHERE id=?', [name, id]);
  void trashWork(String id, bool trash) => _editStatement(
    'UPDATE works SET deleted=? WHERE id=?',
    [trash ? 1 : 0, id],
  );

  void trashNode(String id, bool trash) => _write(() {
    final row = db.select('SELECT work,parent FROM nodes WHERE id=?', [
      id,
    ]).single;
    if (!trash) _checkParent(row['work'] as String, row['parent'] as String?);
    db.execute('UPDATE nodes SET deleted=? WHERE id=?', [trash ? 1 : 0, id]);
  });

  void move(String id, String? parent) => _write(() {
    final row = db.select(
      'SELECT work,parent FROM nodes WHERE id=? AND deleted=0',
      [id],
    ).single;
    final work = row['work'] as String;
    _checkParent(work, parent, moving: id);
    if (row['parent'] != parent) {
      db.execute('UPDATE nodes SET parent=?,position=? WHERE id=?', [
        parent,
        _nextPosition(work, parent),
        id,
      ]);
    }
  });

  void reorder(String id, int direction) => _write(() {
    final item = db.select('SELECT * FROM nodes WHERE id=? AND deleted=0', [
      id,
    ]).single;
    final siblings = db.select(
      'SELECT id,position FROM nodes WHERE work=? AND parent IS ? AND deleted=0 ORDER BY position',
      [item['work'], item['parent']],
    );
    final target = siblings.indexWhere((row) => row['id'] == id) + direction;
    if (target < 0 || target >= siblings.length) return;
    final other = siblings[target];
    db.execute('UPDATE nodes SET position=-1 WHERE id=?', [id]);
    db.execute('UPDATE nodes SET position=? WHERE id=?', [
      item['position'],
      other['id'],
    ]);
    db.execute('UPDATE nodes SET position=? WHERE id=?', [
      other['position'],
      id,
    ]);
  });

  Map<String, Object?> document(String id) => _decodeManuscriptRow(
    db
        .select(
          '''
    SELECT documents.head AS rev,char(1)||revisions.body AS body FROM documents JOIN revisions
    ON revisions.doc=documents.id AND revisions.rev=documents.head WHERE documents.id=?
  ''',
          [id],
        )
        .single,
  );

  // sqlite3's UTF-8 String reader consumes an initial BOM. A prefix preserves
  // it as part of the manuscript and SQL concatenation leaves NULL intact.
  Map<String, Object?> _decodeManuscriptRow(Row row) => {
    ...row,
    'body': (row['body'] as String?)?.substring(1),
  };

  void keepDraft(
    String key,
    String id,
    int base,
    String body, {
    List<ManuscriptReference>? manuscriptReferences,
  }) => _write(() {
    final ranges = references.forSave(id, base, body, manuscriptReferences);
    _storeDraft(key, id, base, body, ranges);
  });

  void _storeDraft(
    String key,
    String id,
    int base,
    String body,
    List<ManuscriptReference> ranges, {
    int? referenceSource,
  }) {
    db.execute(
      '''
      INSERT INTO drafts VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET
        doc=excluded.doc,base=excluded.base,body=excluded.body,updated=excluded.updated
    ''',
      [key, id, base, body, timestamp()],
    );
    _checkpoint?.call(ProjectWritePoint.draftBody);
    references.writeDraft(
      key,
      ranges,
      document: id,
      base: referenceSource ?? base,
      afterWrite: _checkpoint == null
          ? null
          : (item) => _checkpoint(
              item.target == null
                  ? ProjectWritePoint.draftAnchor
                  : ProjectWritePoint.draftLink,
            ),
    );
  }

  int save(
    String key,
    String id,
    int base,
    String? body, {
    void Function()? afterRevision,
    (String, String)? recoveredDraft,
    List<ManuscriptReference>? manuscriptReferences,
  }) {
    final ranges = references.forSave(
      id,
      base,
      body ?? '',
      manuscriptReferences,
    );
    keepDraft(key, id, base, body ?? '', manuscriptReferences: ranges);
    return _write(
      () => _publishRevision(
        key,
        id,
        base,
        body,
        ranges,
        recoveredDraft: recoveredDraft,
        afterRevision: afterRevision,
      ),
    );
  }

  int _publishRevision(
    String key,
    String id,
    int base,
    String? body,
    List<ManuscriptReference> ranges, {
    void Function()? afterRevision,
    (String, String)? recoveredDraft,
  }) {
    final current = document(id);
    if (current['rev'] != base) throw SaveConflict();
    void clearDrafts() {
      _deleteDraft('id=?', [key]);
      final source = recoveredDraft;
      if (source != null) {
        _deleteDraft('id=? AND doc=? AND updated=?', [
          source.$1,
          id,
          source.$2,
        ]);
      }
    }

    if (current['body'] == body &&
        _sameReferences(ranges, references.revision(id, base))) {
      clearDrafts();
      return base;
    }
    final next = base + 1;
    db.execute('INSERT INTO revisions VALUES(?,?,?,?)', [
      id,
      next,
      body,
      timestamp(),
    ]);
    _checkpoint?.call(ProjectWritePoint.revisionBody);
    references.writeRevision(
      id,
      next,
      ranges,
      draft: key,
      afterWrite: _checkpoint == null
          ? null
          : (item) => _checkpoint(
              item.target == null
                  ? ProjectWritePoint.revisionAnchor
                  : ProjectWritePoint.revisionLink,
            ),
    );
    afterRevision?.call();
    db.execute('UPDATE documents SET head=? WHERE id=? AND head=?', [
      next,
      id,
      base,
    ]);
    if (db.updatedRows != 1) throw SaveConflict();
    clearDrafts();
    return next;
  }

  void _deleteDraft(String predicate, List<Object?> args) {
    if (project != null) {
      // The immutable migration schema deliberately omitted ON DELETE CASCADE.
      for (final table in ['draft_reference', 'draft_decoration']) {
        db.execute(
          'DELETE FROM "$table" WHERE draft IN (SELECT id FROM drafts WHERE $predicate)',
          args,
        );
      }
    }
    db.execute('DELETE FROM drafts WHERE $predicate', args);
  }

  bool _sameReferences(
    List<ManuscriptReference> left,
    List<ManuscriptReference> right,
  ) =>
      left.length == right.length &&
      Iterable<int>.generate(left.length).every((i) => left[i] == right[i]);

  Future<void> export(File destination) async {
    final existing = await FileSystemEntity.type(
      destination.path,
      followLinks: false,
    );
    if (existing != FileSystemEntityType.notFound)
      throw StateError('既存のファイルは上書きしません。');
    await destination.create(exclusive: true);
    try {
      final target = openSqliteDatabase(destination.path);
      try {
        await db.backup(target).drain<void>();
        target.execute('PRAGMA journal_mode=DELETE');
        verifySchema(target);
        integrity(target);
      } finally {
        target.close();
      }
    } catch (_) {
      await destination.delete();
      rethrow;
    }
  }

  static Future<void> restore(
    File source,
    File destination, {
    void Function(LibraryWritePoint)? checkpoint,
  }) => _restoreLibrary(source, destination, checkpoint);
}

/// Holds open project connections for an opt-in editor session. Source Stores
/// retain their connection even when the active view switches.
class ProjectStoreScope {
  final _projects = <String, Store>{};

  Iterable<Store> get stores => _projects.values;
  Store? find(String? project) => _projects[project];

  void register(Store store) {
    final id = store.project;
    if (id == null || _projects.containsKey(id) || store.projectScope != null) {
      throw StateError('プロジェクトの登録が重複しています。');
    }
    _projects[id] = store;
    store.projectScope = this;
  }

  Store? unregister(String project) {
    final store = _projects.remove(project);
    if (store != null) store.projectScope = null;
    return store;
  }
}
