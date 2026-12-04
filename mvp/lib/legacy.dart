import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'sqlite_open.dart';
import 'store.dart';

const categories = {
  'chapter': '本文（旧 chapter）',
  'character': '登場人物（旧 character）',
  'idea': 'メモ・アイデア（旧 idea）',
  'plusone': '旧 plusone',
};

Future<String> digest(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();
String textDigest(String text) => sha256.convert(utf8.encode(text)).toString();

void requireStandalone(File file) {
  for (final suffix in ['-wal', '-journal']) {
    if (File('${file.path}$suffix').existsSync()) {
      throw const FormatException('使用中のSQLiteです。単独で開けるバックアップを選んでください。');
    }
  }
}

Object? encodable(Object? value) =>
    value is Uint8List ? {'blob': base64Encode(value)} : value;

String legacyRowJson(Map<String, Object?> row) =>
    jsonEncode(row.map((key, value) => MapEntry(key, encodable(value))));

class LegacySource {
  LegacySource(this.hash, this.works, this.items, this.metadata, this.warnings);
  final String hash;
  final List<Map<String, Object?>> works;
  final List<Map<String, Object?>> items;
  final List<Map<String, Object?>> metadata;
  final List<String> warnings;

  static Future<LegacySource> read(
    File file, {
    bool verifyVersion10 = false,
  }) async {
    requireStandalone(file);
    final hash = await digest(file);
    final db = openSqliteDatabase(file.path, mode: OpenMode.readOnly);
    late final List<Map<String, Object?>> works;
    late final List<Map<String, Object?>> items;
    List<Map<String, Object?>> metadata = [];
    final warnings = <String>[];
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('PRAGMA query_only=ON');
      db.execute('BEGIN');
      Store.integrity(db);
      if (verifyVersion10 &&
          (db.select('PRAGMA application_id').single.values.single != 0 ||
              db.select('PRAGMA user_version').single.values.single != 10 ||
              db.select('PRAGMA encoding').single.values.single != 'UTF-8')) {
        throw const FormatException('対応する旧小説アプリのSQLite版10（UTF-8）を確認できません。');
      }
      final objects = db.select(
        "SELECT name,type FROM sqlite_schema WHERE name NOT LIKE 'sqlite_%'",
      );
      final tables = objects
          .where((row) => row['type'] == 'table')
          .map((row) => row['name'])
          .toSet();
      if (!tables.containsAll(['novel', 'chapter']) ||
          tables.difference({
            'novel',
            'chapter',
            'android_metadata',
          }).isNotEmpty) {
        throw FormatException('旧形式の対応外テーブルがあります: ${tables.join(', ')}');
      }
      if (verifyVersion10 &&
          (objects.any(
                (row) => !const ['table', 'index'].contains(row['type']),
              ) ||
              db
                  .select('PRAGMA table_list')
                  .any(
                    (row) =>
                        row['schema'] == 'main' &&
                        row['name'] != 'sqlite_schema' &&
                        (row['type'] != 'table' ||
                            !tables.contains(row['name'])),
                  ))) {
        throw const FormatException('未対応のビュー、トリガー、内部テーブルまたは仮想テーブルがあります。');
      }
      const known = {
        'novel': {
          'id': 'INTEGER',
          'title': 'TEXT',
          'number': 'INTEGER',
          'lwt': 'TEXT',
          'ct': 'TEXT',
        },
        'chapter': {
          'id': 'INTEGER',
          'name': 'TEXT',
          'category': 'TEXT',
          'number': 'INTEGER',
          'version': 'INTEGER',
          'committime': 'TEXT',
          'parent_id': 'INTEGER',
          'body': 'TEXT',
        },
        'android_metadata': {'locale': 'TEXT'},
      };
      final fields = <String, List<String>>{};
      for (final table in known.keys.where(tables.contains)) {
        final columns = {
          for (final row in db.select('PRAGMA table_xinfo($table)'))
            row['name'] as String: row,
        };
        final expected = known[table]!;
        if (!columns.keys.toSet().containsAll(expected.keys)) {
          throw FormatException('必要列が不足しています: $table');
        }
        if (verifyVersion10) {
          if (columns.values.any(
            (row) =>
                row['hidden'] != 0 ||
                row['pk'] !=
                    (row['name'] == 'id' && table != 'android_metadata'
                        ? 1
                        : 0) ||
                (expected.containsKey(row['name']) &&
                    (row['type'] as String).toUpperCase() !=
                        expected[row['name']]),
          )) {
            throw FormatException('必要列の型、主キーまたは列の構造が対応形式と異なります: $table');
          }
        }
        fields[table] = columns.keys.toList();
        final extra = columns.keys.toSet().difference(expected.keys.toSet());
        if (extra.isNotEmpty)
          warnings.add('$table の追加列を原値として保存: ${extra.join(', ')}');
      }
      final encoding =
          db.select('PRAGMA encoding').single.values.single as String;
      List<Map<String, Object?>> read(String table, String order) =>
          encoding == 'UTF-8'
          ? _readRows(db, table, fields[table]!, order)
          : _readNonUtf8Rows(db, table, fields[table]!, order);
      works = read('novel', 'ORDER BY number,id');
      items = read('chapter', 'ORDER BY number,id');
      if (tables.contains('android_metadata')) {
        metadata = read(
          'android_metadata',
          verifyVersion10 ? 'ORDER BY rowid' : '',
        );
      }
      final ids = <int>{};
      for (final row in works) {
        if (row['id'] is! int ||
            row['number'] is! int ||
            row['title'] is! String ||
            !ids.add(row['id'] as int))
          throw const FormatException('作品の識別子・順位・名称に未対応の値があります。');
      }
      final itemIds = <int>{};
      var unknown = 0;
      var nullBodies = 0;
      for (final row in items) {
        if (row['id'] is! int ||
            row['number'] is! int ||
            row['name'] is! String ||
            !ids.contains(row['parent_id']) ||
            !itemIds.add(row['id'] as int) ||
            (row['body'] != null && row['body'] is! String)) {
          throw const FormatException('文書の識別子・所属・順位・名称・本文に未対応の値があります。');
        }
        if (verifyVersion10 &&
            row['category'] is! String &&
            row['category'] != null) {
          throw const FormatException('旧分類に未対応のSQLite型があります。');
        }
        if (!categories.containsKey(row['category'])) unknown++;
        if (row['body'] == null) nullBodies++;
      }
      if (unknown > 0) warnings.add('未知・空・NULLの分類 $unknown 件を原分類付きで保管');
      if (nullBodies > 0) warnings.add('NULL本文 $nullBodies 件を空文字と区別して保管');
      db.execute('COMMIT');
    } finally {
      db.close();
    }
    requireStandalone(file);
    if (await digest(file) != hash) throw StateError('読み込み中に元ファイルが変わりました。');
    return LegacySource(hash, works, items, metadata, warnings);
  }

  static List<Map<String, Object?>> _readNonUtf8Rows(
    Database db,
    String table,
    List<String> fields,
    String order,
  ) {
    final columns = [
      for (final column in fields) '"${column.replaceAll('"', '""')}"',
    ];
    final select = columns.map(
      (name) =>
          "typeof($name), CASE WHEN typeof($name)='text' THEN char(1)||$name ELSE $name END",
    );
    return [
      for (final row in db.select(
        'SELECT ${select.join(', ')} FROM $table $order',
      ))
        {
          for (final (index, name) in fields.indexed)
            name: row.columnAt(index * 2) == 'text'
                ? (row.columnAt(index * 2 + 1) as String).substring(1)
                : row.columnAt(index * 2 + 1),
        },
    ];
  }

  static List<Map<String, Object?>> _readRows(
    Database db,
    String table,
    List<String> fields,
    String order,
  ) {
    final columns = [
      for (final column in fields) '"${column.replaceAll('"', '""')}"',
    ];
    final select = columns.map(
      (name) =>
          "typeof($name), CASE WHEN typeof($name)='text' THEN CAST($name AS BLOB) ELSE $name END",
    );
    return [
      for (final row in db.select(
        'SELECT ${select.join(', ')} FROM $table $order',
      ))
        {
          for (final (index, name) in fields.indexed)
            name: row.columnAt(index * 2) == 'text'
                ? _legacyUtf8(row.columnAt(index * 2 + 1) as Uint8List)
                : row.columnAt(index * 2 + 1),
        },
    ];
  }

  static String _legacyUtf8(Uint8List bytes) {
    try {
      final decoded = utf8.decode(bytes);
      // SQLite stores the BOM as part of the value.
      if (bytes.length >= 3 &&
          bytes[0] == 0xef &&
          bytes[1] == 0xbb &&
          bytes[2] == 0xbf) {
        return '\ufeff$decoded';
      }
      return decoded;
    } on FormatException {
      throw const FormatException('旧データに不正なUTF-8テキストがあります。');
    }
  }
}

class LegacyImporter {
  LegacyImporter(this.store);
  final Store store;

  String _payload(LegacySource source, bool copy) =>
      jsonEncode([1, source.hash.toLowerCase(), copy ? 'copy' : 'normal']);

  String? pendingRequest(LegacySource source, {required bool copy}) =>
      store.db
              .select(
                '''
        SELECT import_intent.id FROM import_intent
        LEFT JOIN import_receipt ON import_receipt.id=import_intent.id
        WHERE import_intent.payload=? AND import_receipt.id IS NULL
        ORDER BY import_intent.rowid DESC LIMIT 1
      ''',
                [_payload(source, copy)],
              )
              .firstOrNull?['id']
          as String?;

  List<String> run(
    LegacySource source,
    String request, {
    bool copy = false,
    void Function()? beforeCommit,
    String Function(String kind, int legacyId, int position)? stableId,
    String? initialRevisionCreated,
  }) {
    final db = store.db;
    final payload = _payload(source, copy);
    atomic(db, () {
      db.execute('INSERT OR IGNORE INTO import_intent VALUES(?,?)', [
        request,
        payload,
      ]);
      if (db.select('SELECT payload FROM import_intent WHERE id=?', [
            request,
          ]).single['payload'] !=
          payload) {
        throw StateError('同じ取込IDに異なる要求を割り当てられません。');
      }
    });
    return atomic(db, () {
      final receipt = db.select(
        'SELECT result FROM import_receipt WHERE id=?',
        [request],
      ).firstOrNull;
      if (receipt != null)
        return List<String>.from(
          jsonDecode(receipt['result'] as String) as List,
        );
      final prior = copy
          ? null
          : db
                .select(
                  '''
        SELECT result FROM normal_import JOIN import_receipt ON import_receipt.id=normal_import.request
        WHERE source=?
      ''',
                  [source.hash],
                )
                .firstOrNull;
      if (prior != null) {
        db.execute('INSERT INTO import_receipt VALUES(?,?)', [
          request,
          prior['result'],
        ]);
        return List<String>.from(jsonDecode(prior['result'] as String) as List);
      }
      final created = <String>[];
      void preserve(
        String table,
        int id,
        String? target,
        Map<String, Object?> row,
      ) {
        final data = legacyRowJson(row);
        db.execute('INSERT INTO legacy_raw VALUES(?,?,?,?,?)', [
          request,
          table,
          id,
          target,
          data,
        ]);
        final saved = db.select(
          'SELECT data FROM legacy_raw WHERE request=? AND source_table=? AND legacy_id=?',
          [request, table, id],
        ).single['data'];
        if (saved != data) throw StateError('旧データの照合に失敗しました。');
      }

      var itemCount = 0;
      for (final work in source.works) {
        final oldWork = work['id'] as int;
        final workId = store.insertWork(
          work['title'] as String,
          id: stableId?.call('work', oldWork, 0),
        );
        created.add(workId);
        preserve('novel', work['id'] as int, workId, work);
        final groups = <Object?, List<Map<String, Object?>>>{};
        for (final row in source.items.where(
          (row) => row['parent_id'] == work['id'],
        )) {
          groups.putIfAbsent(row['category'], () => []).add(row);
        }
        for (final (groupIndex, entry) in groups.entries.indexed) {
          final name = categories[entry.key] ?? '不明分類（${entry.key ?? 'NULL'}）';
          final folder = store.insertNode(
            workId,
            null,
            name,
            true,
            id: stableId?.call('folder', oldWork, groupIndex),
          );
          var position = 0;
          for (final row in entry.value) {
            final body = row['body'] as String?;
            final doc = store.insertNode(
              workId,
              folder,
              row['name'] as String,
              false,
              body: body,
              id: stableId?.call('document', row['id'] as int, 0),
              created: initialRevisionCreated,
            );
            preserve('chapter', row['id'] as int, doc, row);
            final saved = store.document(doc)['body'] as String?;
            final node = db.select(
              'SELECT work,parent,position FROM nodes WHERE id=?',
              [doc],
            ).single;
            if (saved != body ||
                (saved != null && textDigest(saved) != textDigest(body!)) ||
                node['work'] != workId ||
                node['parent'] != folder ||
                node['position'] != position++) {
              throw StateError('本文・所属・順序の照合に失敗しました。');
            }
            itemCount++;
          }
        }
      }
      for (final (index, row) in source.metadata.indexed) {
        preserve('android_metadata', index, null, row);
      }
      if (created.length != source.works.length ||
          itemCount != source.items.length ||
          db.select('PRAGMA foreign_key_check').isNotEmpty)
        throw StateError('移行件数または外部キーが一致しません。');
      if (source.warnings.isNotEmpty)
        store.setSetting(
          'legacy_warnings:$request',
          jsonEncode(source.warnings),
        );
      beforeCommit?.call();
      db.execute('INSERT INTO import_receipt VALUES(?,?)', [
        request,
        jsonEncode(created),
      ]);
      if (!copy)
        db.execute('INSERT INTO normal_import VALUES(?,?)', [
          source.hash,
          request,
        ]);
      return created;
    });
  }
}
