import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/legacy.dart';
import 'package:mvp/library.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory temp;
  late String database;
  late Store store;

  setUp(() async {
    final root = await Directory('test-output').create();
    temp = await root.createTemp('sqlite-');
    database = File.fromUri(temp.uri.resolve('workspace.db')).path;
    store = Store.open(database, create: true);
  });

  tearDown(() async {
    store.close();
    await temp.delete(recursive: true);
  });

  test(
    'works, folders, template independence, tree, reorder, trash and restore',
    () {
      final work = store.createWork('試験作品');
      expect(store.nodes(work).map((x) => x['name']), standardFolders);
      store.setTemplate(['新しい分類']);
      final other = store.createWork('第二');
      expect(store.nodes(other).single['name'], '新しい分類');
      expect(store.nodes(work).map((x) => x['name']), standardFolders);
      final parent = store.createNode(work, null, '資料', true);
      final folder = store.createNode(work, parent, '世界', true);
      final first = store.createNode(work, folder, '前', false);
      final second = store.createNode(work, folder, '後', false);
      store.renameWork(work, '改名作品');
      store.renameNode(folder, '世界観');
      store.renameNode(first, '改名文書');
      store.reorder(second, -1);
      expect(
        store
            .nodes(work)
            .where((x) => x['parent'] == folder)
            .map((x) => x['id']),
        [second, first],
      );
      expect(() => store.move(parent, folder), throwsStateError);
      expect(() => store.move(folder, first), throwsStateError);
      expect(
        () => store.move(first, store.nodes(other).single['id'] as String),
        throwsStateError,
      );
      store.move(folder, null);
      store.move(first, parent);
      store.trashNode(second, true);
      store.trashNode(folder, true);
      expect(() => store.trashNode(second, false), throwsStateError);
      store.trashNode(folder, false);
      expect(
        store.nodes(work).firstWhere((x) => x['id'] == second)['deleted'],
        1,
      );
      store.trashNode(second, false);
      store.trashWork(work, true);
      store.trashWork(work, false);
      final reopen = Store.open(database);
      try {
        expect(reopen.works().first['name'], '改名作品');
        expect(
          reopen.nodes(work).firstWhere((x) => x['id'] == folder)['name'],
          '世界観',
        );
        expect(
          reopen.nodes(work).firstWhere((x) => x['id'] == first)['parent'],
          parent,
        );
        expect(
          reopen.nodes(work).firstWhere((x) => x['id'] == second)['deleted'],
          0,
        );
        Store.integrity(reopen.db);
      } finally {
        reopen.close();
      }
    },
  );

  test('long Unicode, optimistic save, SQL rollback, recovered drafts and standalone backup', () async {
    final work = store.createWork('作品');
    final doc = store.createNode(work, null, '長文', false);
    final body = List.filled(20000, '日本語😀か\u3099\r\n').join();
    expect(body.runes.length, greaterThan(100000));
    final contender = Store.open(database);
    try {
      final stale = contender.document(doc)['rev'] as int;
      expect(store.save('manual', doc, 0, body), 1);
      expect(
        () => contender.save('auto', doc, stale, '古い下書き'),
        throwsA(isA<SaveConflict>()),
      );
      expect(
        () => store.save(
          'injected',
          doc,
          1,
          '失敗原稿',
          afterRevision: () =>
              store.db.execute('INSERT INTO nodes(id) VALUES(NULL)'),
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(store.document(doc)['body'], body);
      expect(
        store.db.select('SELECT count(*) AS n FROM revisions WHERE doc=?', [
          doc,
        ]).single['n'],
        2,
      );
      expect(
        contender.drafts().map((row) => row['body']),
        containsAll(['古い下書き', '失敗原稿']),
      );
      Store.integrity(store.db);
    } finally {
      contender.close();
    }
    final file = File.fromUri(temp.uri.resolve('snapshot.db.bak'));
    await store.export(file);
    await expectLater(store.export(file), throwsStateError);
    expect(File('${file.path}-wal').existsSync(), false);
    final snapshot = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      expect(
        snapshot.select('SELECT body FROM revisions WHERE doc=? AND rev=1', [
          doc,
        ]).single['body'],
        body,
      );
    } finally {
      snapshot.close();
    }
    final library = await Library.start(
      Directory.fromUri(temp.uri.resolve('other/')),
    );
    final name = await library.restore(file);
    expect(library.store.document(doc)['body'], body);
    expect(library.store.drafts(), hasLength(2));
    library.close();
    final reopened = await Library.start(
      Directory.fromUri(temp.uri.resolve('other/')),
    );
    try {
      expect(reopened.filename, name);
      expect(reopened.store.document(doc)['body'], body);
    } finally {
      reopened.close();
    }
  });

  test('synthetic legacy backup preserves text, empty and duplicate names, and source fields', () async {
    final input = File.fromUri(temp.uri.resolve('legacy.db.bak'));
    final legacy = sqlite3.open(input.path);
    try {
      legacy.execute('''
        CREATE TABLE novel(id INTEGER PRIMARY KEY,title,number,lwt,ct);
        CREATE TABLE chapter(id INTEGER PRIMARY KEY,name,category,number,version,committime,parent_id,body);
        INSERT INTO novel VALUES (5,'合成作品A',0,'date','date'), (12,'合成作品B',1,'date','date');
      ''');
      const bodies = ['日本語😀\r\n ', '', '\n  試験本文', ''];
      for (var index = 0; index < bodies.length; index++) {
        legacy.execute('INSERT INTO chapter VALUES (?,?,?,?,?,?,?,?)', [
          33 + index,
          '同名文書',
          'chapter',
          index % 2,
          2,
          '2024/01/01 00:00:00',
          index < 2 ? 5 : 12,
          bodies[index],
        ]);
      }
    } finally {
      legacy.close();
    }
    final fingerprint = await digest(input);
    final source = await LegacySource.read(input);
    final ids = LegacyImporter(store).run(source, 'original');
    expect(ids, hasLength(2));
    expect(source.items, hasLength(4));
    expect(source.items.where((row) => row['body'] == ''), hasLength(2));
    expect(
      store.db.select("SELECT 1 FROM works WHERE name='合成作品B'"),
      hasLength(1),
    );
    final rows = store.db.select(
      "SELECT * FROM legacy_raw WHERE source_table='chapter' ORDER BY legacy_id",
    );
    expect(rows, hasLength(4));
    final old = {for (final item in source.items) item['id']: item};
    for (final row in rows) {
      final item = old[row['legacy_id']]!;
      final saved = store.document(row['target'] as String)['body'];
      expect(saved, item['body']);
      expect(jsonDecode(row['data'] as String), item);
    }
    expect(
      store.db.select('''
      SELECT work,parent,name FROM nodes WHERE kind='document'
      GROUP BY work,parent,name HAVING count(*)>1
    '''),
      hasLength(2),
    );
    expect(await digest(input), fingerprint);
    Store.integrity(store.db);
  });

  test('durable identity after failure, copy, equal ranks, legacy metadata and restored order', () async {
    final path = temp.uri.resolve('legacy.db').toFilePath();
    final legacy = sqlite3.open(path);
    legacy.execute('''
      CREATE TABLE novel(id INTEGER PRIMARY KEY,title,number,lwt,ct);
      CREATE TABLE chapter(id INTEGER PRIMARY KEY,name,category,number,version,committime,parent_id,body,extra);
      INSERT INTO novel VALUES(1,'試験',4,'date','date');
      INSERT INTO chapter VALUES
        (8,'同名','chapter',3,0,'date',1,'',X'ff'),
        (2,'同名','chapter',3,1,'date',1,'前',NULL),
        (9,'未分類',NULL,4,1,'date',1,NULL,1.5);
    ''');
    legacy.close();
    final source = await LegacySource.read(File(path));
    final importer = LegacyImporter(store);
    expect(
      () => importer.run(
        source,
        'failed',
        beforeCommit: () => throw StateError('失敗'),
      ),
      throwsStateError,
    );
    expect(store.works(), isEmpty);
    final afterRestart = Store.open(database);
    try {
      final retry = LegacyImporter(afterRestart);
      expect(() => retry.run(source, 'failed', copy: true), throwsStateError);
      final ids = retry.run(source, 'failed');
      expect(retry.run(source, 'failed'), ids);
      expect(retry.run(source, 'new-normal'), ids);
      final copies = retry.run(source, 'copy', copy: true);
      expect(copies.single, isNot(ids.single));
      for (final work in [...ids, ...copies]) {
        final docs = afterRestart
            .nodes(work)
            .where((item) => item['kind'] == 'document');
        final known = docs.where((item) => item['name'] == '同名');
        expect(
          known.map((x) => afterRestart.document(x['id'] as String)['body']),
          ['前', ''],
        );
        final unknown = docs.firstWhere((item) => item['name'] == '未分類');
        expect(afterRestart.document(unknown['id'] as String)['body'], isNull);
      }
      final output = File.fromUri(temp.uri.resolve('order.db'));
      await afterRestart.export(output);
      final restored = File.fromUri(temp.uri.resolve('restored.db'));
      await Store.restore(output, restored);
      final reopened = Store.open(restored.path);
      try {
        for (final work in [...ids, ...copies]) {
          expect(reopened.nodes(work), afterRestart.nodes(work));
        }
      } finally {
        reopened.close();
      }
    } finally {
      afterRestart.close();
    }
  });

  test('legacy import preserves leading U+FEFF BOM even when verifyVersion10 is false', () async {
    final path = temp.uri.resolve('legacy-bom.db').toFilePath();
    final legacy = sqlite3.open(path);
    const bomBody = '\ufeff先頭にBOMを含む本文';
    try {
      legacy.execute('''
        CREATE TABLE novel(id INTEGER PRIMARY KEY,title,number,lwt,ct);
        CREATE TABLE chapter(id INTEGER PRIMARY KEY,name,category,number,version,committime,parent_id,body);
      ''');
      legacy.execute('INSERT INTO novel VALUES(1,?,0,?,?)', [
        '\ufeffBOM作品',
        '2024/01/01',
        '2024/01/01',
      ]);
      legacy.execute('INSERT INTO chapter VALUES(10,?,?,?,?,?,?,?)', [
        '\ufeffBOM文書',
        'chapter',
        0,
        1,
        '2024/01/01',
        1,
        bomBody,
      ]);
    } finally {
      legacy.close();
    }
    final source = await LegacySource.read(File(path));
    expect(source.works.single['title'], '\ufeffBOM作品');
    expect(source.items.single['name'], '\ufeffBOM文書');
    expect(source.items.single['body'], bomBody);
    final workIds = LegacyImporter(store).run(source, 'bom-import');
    final doc = store
        .nodes(workIds.single)
        .singleWhere((row) => row['kind'] == 'document');
    expect(store.document(doc['id'] as String)['body'], bomBody);
    final rawHex = store.db
        .select(
          'SELECT hex(CAST(body AS BLOB)) AS h FROM revisions WHERE doc=? AND rev=0',
          [doc['id']],
        )
        .single['h'];
    expect(rawHex, startsWith('EFBBBF'));
  });

  for (final encoding in ['UTF-16le', 'UTF-16be']) {
    test('legacy import preserves text and leading BOM from $encoding SQLite', () async {
      final path = temp.uri.resolve('legacy-$encoding.db').toFilePath();
      final legacy = sqlite3.open(path);
      const body = '\ufeffAB日本語本文';
      try {
        legacy.execute("PRAGMA encoding='$encoding'");
        legacy.execute('''
          CREATE TABLE novel(id INTEGER PRIMARY KEY,title,number,lwt,ct);
          CREATE TABLE chapter(id INTEGER PRIMARY KEY,name,category,number,version,committime,parent_id,body);
        ''');
        legacy.execute('INSERT INTO novel VALUES(1,?,0,?,?)', [
          '作品$encoding',
          '2024/01/01',
          '2024/01/01',
        ]);
        legacy.execute('INSERT INTO chapter VALUES(10,?,?,?,?,?,?,?)', [
          '文書$encoding',
          'chapter',
          0,
          1,
          '2024/01/01',
          1,
          body,
        ]);
      } finally {
        legacy.close();
      }
      final source = await LegacySource.read(File(path));
      expect(source.items.single['body'], body);
      final workIds = LegacyImporter(store).run(source, 'enc-$encoding');
      final doc = store
          .nodes(workIds.single)
          .singleWhere((row) => row['kind'] == 'document');
      expect(store.document(doc['id'] as String)['body'], body);
    });
  }
}
