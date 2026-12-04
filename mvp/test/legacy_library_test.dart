import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';

import 'fixtures/process_checkpoint.dart';
import 'fixtures/project_exchange_fixture.dart';
import 'fixtures/sqlite_audit_fixture.dart';

File member(Directory root, String name) =>
    File.fromUri(root.uri.resolve(Uri.encodeComponent(name)));

String hash(File file) => sha256.convert(file.readAsBytesSync()).toString();

Object? active(Directory root) {
  final db = sqlite3.open(
    member(root, 'catalog.sqlite').path,
    mode: OpenMode.readOnly,
  );
  try {
    return db
        .select('SELECT name FROM active WHERE slot=1')
        .firstOrNull?['name'];
  } finally {
    db.close();
  }
}

Map<String, List<List<Object?>>> rows(Database db, {Set<String>? tables}) => {
  for (final table
      in db
          .select(
            "SELECT name FROM sqlite_schema WHERE type='table' ORDER BY name",
          )
          .map((row) => row['name'] as String)
          .where((table) => tables == null || tables.contains(table)))
    table: db
        .select('SELECT rowid,* FROM "$table" ORDER BY rowid')
        .map((row) => row.values.toList())
        .toList(),
};

Map<String, List<List<Object?>>> snapshot(File file) {
  final reader = sqlite3.open(file.path, mode: OpenMode.readOnly);
  try {
    return rows(reader);
  } finally {
    reader.close();
  }
}

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('legacy-library-'));
  tearDown(() => root.deleteSync(recursive: true));

  for (final version in [1, 2, 3]) {
    test('版$version の起動・切替・復元で既存行を保持', () async {
      final startup = syntheticDatabase(
        root,
        Uri.encodeComponent(defaultLibraryName),
        version: version,
      );
      final alternate = syntheticDatabase(
        root,
        'alternate.db',
        version: version,
      );
      final original = hash(startup);
      final alternateHash = hash(alternate);
      final baseline = snapshot(startup);
      final catalog = sqlite3.open(member(root, 'catalog.sqlite').path);
      try {
        catalog.execute(
          'CREATE TABLE active(slot INTEGER PRIMARY KEY CHECK(slot=1), name TEXT NOT NULL)',
        );
        catalog.execute('INSERT INTO active VALUES(1, ?)', [
          defaultLibraryName,
        ]);
      } finally {
        catalog.close();
      }

      final library = await Library.start(root);
      late String selected;
      try {
        expect(Store.verifySchema(library.store.db), 3);
        expect(rows(library.store.db, tables: baseline.keys.toSet()), baseline);
        expect(library.filename == defaultLibraryName, version == 3);
        expect(active(root), library.filename);
        await library.open('alternate.db');
        expect(Store.verifySchema(library.store.db), 3);
        expect(rows(library.store.db, tables: baseline.keys.toSet()), baseline);
        expect(library.filename == 'alternate.db', version == 3);
        selected = await library.restore(startup);
        expect(rows(library.store.db, tables: baseline.keys.toSet()), baseline);
      } finally {
        library.close();
      }
      expect(hash(startup), original);
      expect(hash(alternate), alternateHash);
      expect(Store.inspectLibrary(startup), version);
      expect(Store.inspectLibrary(alternate), version);
      final restarted = await Library.start(root);
      try {
        expect(restarted.filename, selected);
        expect(
          rows(restarted.store.db, tables: baseline.keys.toSet()),
          baseline,
        );
      } finally {
        restarted.close();
      }
    });
  }

  test('外部キー違反・破損・想定外スキーマのある候補を拒否し選択を維持', () async {
    final library = await Library.start(root);
    final badFk = syntheticDatabase(root, 'foreign.db', version: 2);
    changeDatabase(
      badFk,
      (db) => db.execute('''
      PRAGMA foreign_keys=OFF;
      INSERT INTO nodes VALUES ('orphan','missing',NULL,'invalid','folder',0,0);
    '''),
    );
    final damaged = syntheticDatabase(root, 'damaged.db')
      ..writeAsBytesSync([0, 1, 2, 3]);
    final schema = syntheticDatabase(root, 'schema.db', version: 1);
    changeDatabase(schema, (db) => db.execute('CREATE TABLE surprise(id)'));
    try {
      library.store.setSetting('proof', '元の選択');
      final store = library.store;
      for (final file in [badFk, damaged, schema]) {
        final original = hash(file);
        final name = file.uri.pathSegments.last;
        expect(() => Store.open(file.path), throwsFormatException);
        await expectLater(library.open(name), throwsFormatException);
        await expectLater(library.restore(file), throwsFormatException);
        expect(hash(file), original);
        expect(library.store, same(store));
        expect(library.store.setting('proof'), '元の選択');
        expect(active(root), defaultLibraryName);
      }
      final db = sqlite3.open(badFk.path, mode: OpenMode.readOnly);
      try {
        expect(Store.verifySchema(db), 2);
      } finally {
        db.close();
      }
      expect(
        library.names,
        unorderedEquals([
          defaultLibraryName,
          'foreign.db',
          'damaged.db',
          'schema.db',
        ]),
      );
    } finally {
      library.close();
    }
  });

  test('空の既定DBは復旧を選ぶまで保全し、別名で起動を再開', () async {
    final empty = member(root, defaultLibraryName)..createSync();
    final before = hash(empty);
    await expectLater(
      Library.start(root),
      throwsA(
        isA<LibraryStartupFailure>()
            .having((error) => error.name, 'name', defaultLibraryName)
            .having((error) => '$error', 'message', contains('0バイト')),
      ),
    );
    expect(active(root), isNull);
    final recovered = await Library.start(root, createRecovery: true);
    final name = recovered.filename;
    expect(name, startsWith('執筆-復旧-'));
    recovered.close();
    expect(hash(empty), before);
    final restarted = await Library.start(root);
    expect(restarted.filename, name);
    restarted.close();
  });

  test('既定DBが欠落した既存領域で自動作成せず、復旧時にバックアップを選択', () async {
    final initial = await Library.start(root);
    initial.close();
    member(root, defaultLibraryName).deleteSync();
    final backup = syntheticDatabase(root, 'backup.db.bak', version: 2);
    final before = hash(backup);
    await expectLater(
      Library.start(root),
      throwsA(isA<LibraryStartupFailure>()),
    );
    expect(member(root, defaultLibraryName).existsSync(), false);
    final restored = await Library.start(root, recoverBackup: backup);
    expect(restored.store.document('d1')['body'], firstBody);
    expect(restored.filename, startsWith('復元-'));
    expect(active(root), restored.filename);
    restored.close();
    expect(hash(backup), before);
  });

  test('台帳未登録で既定DBがなく候補がある場合は候補を明示選択', () async {
    final candidate = syntheticDatabase(root, 'candidate.db', version: 3);
    final before = hash(candidate);
    await expectLater(
      Library.start(root),
      throwsA(isA<LibraryStartupFailure>()),
    );
    expect(member(root, defaultLibraryName).existsSync(), false);
    expect(active(root), isNull);
    final recovered = await Library.start(root, recoverName: 'candidate.db');
    expect(recovered.filename, 'candidate.db');
    recovered.close();
    expect(hash(candidate), before);
  });
  test('既存の同名DBと公開直前の競合を上書きしない', () async {
    final target = syntheticDatabase(root, 'dest.db', version: 3);
    final source = syntheticDatabase(root, 'input.db', version: 1);
    final before = hash(target);
    await expectLater(
      Store.restore(source, target),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      () => Store.open(target.path, create: true),
      throwsA(isA<FileSystemException>()),
    );
    expect(hash(target), before);
    final raced = member(root, 'raced.db');
    await expectLater(
      Store.restore(
        source,
        raced,
        checkpoint: (at) {
          if (at == LibraryWritePoint.beforePublish)
            raced.writeAsStringSync('競合');
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(raced.readAsStringSync(), '競合');
  });

  test('WALにある行を読み取り専用で固定し同時保存と混ぜない', () async {
    final source = syntheticDatabase(root, 'wal.db', version: 2);
    final output = member(root, 'retained.db');
    final writer = sqlite3.open(source.path);
    try {
      writer.execute('PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0');
      writer.execute("INSERT INTO settings VALUES('selected','固定前')");
      writer.execute('UPDATE revisions SET body=? WHERE doc=? AND rev=2', [
        firstBody * 100000,
        'd1',
      ]);
      final baseFileHash = hash(source);
      await Store.restore(
        source,
        output,
        checkpoint: (at) {
          if (at == LibraryWritePoint.copying) {
            writer.execute(
              "UPDATE settings SET value='同時保存' WHERE key='selected'",
            );
          }
        },
      );
      expect(hash(source), baseFileHash);
      expect(Store.inspectLibrary(source), 2);
      expect(
        writer
            .select("SELECT value FROM settings WHERE key='selected'")
            .single['value'],
        '同時保存',
      );
      final restored = Store.open(output.path);
      try {
        expect(restored.setting('selected'), '固定前');
        expect(restored.document('d1')['body'], firstBody * 100000);
      } finally {
        restored.close();
      }
    } finally {
      writer.close();
    }
  });

  test('別のセッションが切替えた選択を上書きしない', () async {
    final first = await Library.start(root);
    final second = await Library.start(root);
    final other = syntheticDatabase(root, 'new.db');
    final candidate = syntheticDatabase(root, 'candidate.db');
    final before = hash(candidate);
    try {
      await second.open(other.uri.pathSegments.last);
      await expectLater(
        first.open(candidate.uri.pathSegments.last),
        throwsStateError,
      );
      expect(active(root), 'new.db');
      expect(first.filename, defaultLibraryName);
      expect(hash(candidate), before);
    } finally {
      second.close();
      first.close();
    }
  });

  for (final (operation, point) in [
    ('start', LibraryWritePoint.creating),
    ('start', LibraryWritePoint.beforeActive),
    ('start', LibraryWritePoint.afterActive),
    ('switch', LibraryWritePoint.converting),
    ('switch', LibraryWritePoint.beforeActive),
    ('switch', LibraryWritePoint.afterActive),
    ('restore', LibraryWritePoint.copying),
    ('restore', LibraryWritePoint.beforeActive),
    ('restore', LibraryWritePoint.afterActive),
  ]) {
    test(
      '$operation の ${point.name} で子プロセスを強制終了して再開',
      () async {
        final extra = exchangeFolder(root, 'probe')..createSync();
        final candidate = syntheticDatabase(extra, 'source.db', version: 2);
        changeDatabase(
          candidate,
          (db) => db.execute(
            'UPDATE revisions SET body=? WHERE doc=? AND rev=2',
            [firstBody * 40000, 'd1'],
          ),
        );
        String? initialHash;
        if (operation != 'start') {
          final original = await Library.start(root);
          original.store.setSetting('marker', 'active-original');
          original.close();
          initialHash = hash(member(root, defaultLibraryName));
        }
        final source = operation == 'switch'
            ? candidate.copySync(member(root, 'source.db').path)
            : candidate;
        final before = hash(source);
        await stopWorker(
          root,
          [operation, root.path, point.name],
          script: 'test/fixtures/legacy_library_worker.dart',
          extra: [operation == 'switch' ? 'source.db' : source.path],
        );

        expect(hash(source), before);
        expect(Store.inspectLibrary(source), 2);
        if (operation == 'start') {
          expect(
            active(root),
            point == LibraryWritePoint.afterActive ? defaultLibraryName : null,
          );
          expect(
            member(root, defaultLibraryName).existsSync(),
            point != LibraryWritePoint.creating,
          );
        } else {
          expect(hash(member(root, defaultLibraryName)), initialHash);
          if (point == LibraryWritePoint.afterActive) {
            expect(
              active(root),
              startsWith(operation == 'switch' ? '変換-' : '復元-'),
            );
          } else {
            expect(active(root), defaultLibraryName);
          }
        }
        for (final name in Library.namesIn(root)) {
          expect(
            Store.inspectLibrary(member(root, name)),
            name == 'source.db' ? 2 : 3,
          );
        }

        final resumed = await Library.start(root);
        try {
          if (operation != 'start' && point == LibraryWritePoint.afterActive) {
            expect(resumed.store.document('d1')['body'], firstBody * 40000);
          } else {
            expect(resumed.filename, defaultLibraryName);
            if (operation != 'start')
              expect(resumed.store.setting('marker'), 'active-original');
            if (operation == 'switch') await resumed.open('source.db');
            if (operation == 'restore') await resumed.restore(source);
            if (operation != 'start')
              expect(resumed.store.document('d1')['body'], firstBody * 40000);
          }
        } finally {
          resumed.close();
        }
        expect(hash(source), before);
        expect(Store.inspectLibrary(source), 2);
      },
      skip: !Platform.isWindows,
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
