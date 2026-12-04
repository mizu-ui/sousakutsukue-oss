import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:mvp/legacy.dart';
import 'package:mvp/sqlite_open.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'src/sqlite_audit.dart';

typedef DirectLegacySummary = ({
  String hash,
  int works,
  int documents,
  int metadata,
  List<String> warnings,
});

const _namespace = '65a7cf80-0566-47f8-a72c-a33e5e57e38a';
const directLegacyScratchPrefix = '.direct-legacy-';
const directLegacyScratchMarker = '.owned-direct-legacy';

class DirectLegacyImport {
  DirectLegacyImport._(this.source);

  final LegacySource source;

  static Future<T> withSnapshot<T>(
    File input,
    Directory workspace,
    Future<T> Function(DirectLegacyImport, File) use,
  ) async {
    final scratch = await workspace.createTemp(directLegacyScratchPrefix);
    try {
      await File.fromUri(scratch.uri.resolve(directLegacyScratchMarker))
          .create(exclusive: true);
      final snapshot = File.fromUri(scratch.uri.resolve('source.sqlite'));
      await copyStandaloneAuditInput(input, snapshot);
      late final LegacySource source;
      try {
        source = await LegacySource.read(snapshot, verifyVersion10: true);
      } on SqliteException {
        throw const FormatException(
          '旧小説アプリ候補のSQLiteを検査できません。破損または対応外の構造を確認してください。',
        );
      }
      return await use(
        DirectLegacyImport._(source),
        File.fromUri(scratch.uri.resolve('bridge.sqlite')),
      );
    } finally {
      await scratch.delete(recursive: true);
    }
  }

  DirectLegacySummary get summary => (
    hash: source.hash,
    works: source.works.length,
    documents: source.items.length,
    metadata: source.metadata.length,
    warnings: List.unmodifiable(source.warnings),
  );

  String _id(String kind, [int old = 0, int position = 0]) => const Uuid().v5(
    _namespace,
    'novel-v10/${source.hash}/$kind/$old/$position',
  );

  String get operation => _id('operation');
  String get library => _id('library');
  String get _request => _id('request');
  Set<String> get workIds => {
    for (final work in source.works) _id('work', work['id'] as int),
  };

  void convert(File bridge, {void Function()? beforeCommit}) {
    final store = Store.open(bridge.path, create: true);
    try {
      if (store.db.select('PRAGMA journal_mode=DELETE').single.values.single !=
          'delete') {
        throw const FormatException('単独で検査できる中間SQLiteを作成できません。');
      }
      LegacyImporter(store).run(
        source,
        _request,
        stableId: _id,
        // Stable initial revision marker. The old timestamps and version are
        // consulted as raw provenance, without parsing or timezone assumptions.
        initialRevisionCreated: '1970-01-01T00:00:00.000Z',
        beforeCommit: beforeCommit,
      );
    } finally {
      store.close();
    }
  }

  Future<void> verify(
    Directory destination,
    Map<String, String> projects,
  ) async {
    final catalog = await rebuildSyntheticCatalog(destination);
    final published = catalog.projects.where((p) => p.operation == operation);
    if (!catalog.passed ||
        published.length != source.works.length ||
        published.any((p) => projects[p.work] != p.project)) {
      _mismatch('作品ID・移行来歴');
    }
    final itemsByWork = <int, List<Map<String, Object?>>>{};
    for (final row in source.items) {
      itemsByWork.putIfAbsent(row['parent_id'] as int, () => []).add(row);
    }

    final single = source.works.length == 1;
    var checked = 0;
    for (final (position, work) in source.works.indexed) {
      final old = work['id'] as int;
      final workId = _id('work', old);
      final db = _open(editorProjectDatabase(destination, projects[workId]!));
      try {
        final works = db.select(
          'SELECT id, position, CAST(name AS BLOB) AS name FROM works',
        );
        if (works.length != 1 ||
            works.single['id'] != workId ||
            works.single['position'] != position ||
            !_sameText(works.single['name'], work['title'])) {
          _mismatch('作品・表示順');
        }
        final expected = <(String, int), (String?, String)>{
          ('novel', old): (workId, legacyRowJson(work)),
          if (single) ..._metadata,
        };
        final items = itemsByWork[old] ?? const [];
        final groups = <Object?, List<Map<String, Object?>>>{};
        for (final item in items) {
          groups.putIfAbsent(item['category'], () => []).add(item);
        }
        final folders = db.select(
          "SELECT id, work, parent, position FROM nodes WHERE kind='folder' ORDER BY position",
        );
        if (folders.length != groups.length) _mismatch('旧分類');
        final documents = {
          for (final row in db.select('''
            SELECT n.id, n.work, n.parent, n.position, CAST(n.name AS BLOB) AS name,
                   d.head, CAST(r.body AS BLOB) AS body
            FROM documents d JOIN nodes n USING(id)
            JOIN revisions r ON r.doc=d.id AND r.rev=d.head
          '''))
            row['id']: row,
        };
        if (documents.length != items.length) _mismatch('文書件数');
        for (final (groupIndex, group) in groups.values.indexed) {
          final folder = folders[groupIndex];
          final folderId = _id('folder', old, groupIndex);
          if (folder['id'] != folderId ||
              folder['work'] != workId ||
              folder['parent'] != null ||
              folder['position'] != groupIndex) {
            _mismatch('旧分類・表示順');
          }
          for (final (index, item) in group.indexed) {
            final id = item['id'] as int;
            final documentId = _id('document', id);
            final row = documents[documentId];
            if (row == null ||
                row['work'] != workId ||
                row['parent'] != folderId ||
                row['head'] != 0 ||
                row['position'] != index ||
                !_sameText(row['name'], item['name']) ||
                !_sameText(row['body'], item['body'])) {
              _mismatch('文書・本文・所属・表示順');
            }
            expected[('chapter', id)] = (documentId, legacyRowJson(item));
          }
        }
        _verifyRaw(db, expected);
        checked += items.length;
      } finally {
        db.close();
      }
    }
    if (checked != source.items.length) _mismatch('全件数');
    if (!single) {
      final db = _open(
        File.fromUri(destination.uri.resolve(published.first.provenancePath)),
      );
      try {
        _verifyRaw(db, _metadata);
      } finally {
        db.close();
      }
    }
  }

  Map<(String, int), (String?, String)> get _metadata => {
    for (final (index, row) in source.metadata.indexed)
      ('android_metadata', index): (null, legacyRowJson(row)),
  };

  void _verifyRaw(Database db, Map<(String, int), (String?, String)> expected) {
    final rows = db.select('SELECT * FROM legacy_raw');
    if (rows.length != expected.length ||
        rows.any(
          (row) =>
              row['request'] != _request ||
              expected[(row['source_table'], row['legacy_id'])] !=
                  (row['target'], row['data']),
        )) {
      _mismatch('旧ID・分類・版番号・日時・追加列・共有来歴');
    }
  }

  static bool _sameText(Object? bytes, Object? value) {
    if (bytes == null || value == null) return bytes == value;
    return sha256.convert(bytes as List<int>) ==
        sha256.convert(utf8.encode(value as String));
  }

  static Database _open(File file) =>
      openSqliteDatabase(file.path, mode: OpenMode.readOnly);

  static Never _mismatch(String scope) =>
      throw FormatException('旧小説アプリからの全件照合に失敗しました（$scope）。');
}
