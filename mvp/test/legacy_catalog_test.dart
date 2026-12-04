import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';

import 'fixtures/process_checkpoint.dart';
import 'fixtures/sqlite_audit_fixture.dart';

File member(Directory root, String name) =>
    File.fromUri(root.uri.resolve(Uri.encodeComponent(name)));

void main() {
  late Directory root;
  late File index;
  late File recovered;
  late File first;
  late File second;
  final badIndex = [4, 7, 11, 21];
  setUp(() {
    root = Directory.systemTemp.createTempSync('catalog-recovery-');
    index = member(root, 'catalog.sqlite')..writeAsBytesSync(badIndex);
    recovered = member(root, 'catalog.recovered.sqlite');
    // Deliberately equal stored work and document IDs in separate DB files.
    first = syntheticDatabase(root, Uri.encodeComponent(defaultLibraryName));
    second = syntheticDatabase(root, 'other.db');
    changeDatabase(second, (db) {
      db.execute("UPDATE revisions SET body='明示選択' WHERE doc='d1' AND rev=2");
    });
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('破損台帳を保持し、同じ作品IDを持つ候補から明示選択を再登録', () async {
    final original = first.readAsBytesSync();
    final chosen = second.readAsBytesSync();
    await expectLater(
      Library.start(root),
      throwsA(isA<LibraryCatalogFailure>()),
    );
    expect(recovered.existsSync(), false);
    final library = await Library.recoverCatalog(root, 'other.db');
    try {
      expect(library.filename, 'other.db');
      expect(library.store.document('d1')['body'], '明示選択');
    } finally {
      library.close();
    }
    final reopened = await Library.start(root);
    try {
      expect(reopened.filename, 'other.db');
      await reopened.open(defaultLibraryName);
      expect(reopened.store.document('d1')['body'], firstBody);
    } finally {
      reopened.close();
    }
    expect(index.readAsBytesSync(), badIndex);
    expect(first.readAsBytesSync(), original);
    expect(second.readAsBytesSync(), chosen);
  });

  for (final missingFile in [true, false]) {
    test('選択欠落時は既定DBがあっても候補が複数なら明示選択する ($missingFile)', () async {
      index.deleteSync();
      if (!missingFile) {
        final db = sqlite3.open(index.path);
        try {
          db.execute(
            'CREATE TABLE active(slot INTEGER PRIMARY KEY CHECK(slot=1), name TEXT NOT NULL)',
          );
        } finally {
          db.close();
        }
      }
      await expectLater(
        Library.start(root),
        throwsA(isA<LibraryStartupFailure>()),
      );
      final library = await Library.start(root, recoverName: 'other.db');
      expect(library.filename, 'other.db');
      expect(recovered.existsSync(), false);
      library.close();
    });
  }

  test('整合性がある異種SQLiteを台帳と誤認せず、検査に失敗した候補も登録しない', () async {
    index.deleteSync();
    final db = sqlite3.open(index.path);
    db.execute('CREATE TABLE alien(id INTEGER PRIMARY KEY)');
    db.close();
    final bytes = index.readAsBytesSync();
    changeDatabase(second, (db) {
      db.execute("PRAGMA foreign_keys=OFF; DELETE FROM works WHERE id='w1'");
    });
    expect(Store.inspectLibrary(first), 3);
    await expectLater(
      Library.start(root),
      throwsA(isA<LibraryCatalogFailure>()),
    );
    await expectLater(
      Library.recoverCatalog(root, 'other.db'),
      throwsFormatException,
    );
    expect(recovered.existsSync(), false);
    expect(index.readAsBytesSync(), bytes);
  });

  test('復旧の確定直前に同名台帳が出現しても上書きしない', () async {
    await expectLater(
      Library.recoverCatalog(
        root,
        'other.db',
        checkpoint: (point) {
          if (point == LibraryWritePoint.beforeCatalogPublish) {
            recovered.writeAsStringSync('競合した候補');
          }
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(recovered.readAsStringSync(), '競合した候補');
    expect(index.readAsBytesSync(), badIndex);
  });

  test('大小文字だけ違う候補名を明示しても曖昧な場合は拒否', () async {
    second.copySync(member(root, 'OTHER.db').path);
    await expectLater(
      Library.recoverCatalog(root, 'other.db'),
      throwsFormatException,
    );
    expect(recovered.existsSync(), false);
    expect(index.readAsBytesSync(), badIndex);
  }, skip: Platform.isWindows);

  for (final point in [
    LibraryWritePoint.beforeCatalogPublish,
    LibraryWritePoint.afterCatalogPublish,
  ]) {
    test(
      '復旧台帳 ${point.name} で子プロセスを強制終了して再起動',
      () async {
        final original = first.readAsBytesSync();
        final chosen = second.readAsBytesSync();
        await stopWorker(
          root,
          ['catalog', root.path, point.name],
          script: 'test/fixtures/legacy_library_worker.dart',
          extra: ['other.db'],
        );
        expect(index.readAsBytesSync(), badIndex);
        expect(first.readAsBytesSync(), original);
        expect(second.readAsBytesSync(), chosen);
        if (point == LibraryWritePoint.beforeCatalogPublish) {
          expect(recovered.existsSync(), false);
          await expectLater(
            Library.start(root),
            throwsA(isA<LibraryCatalogFailure>()),
          );
          (await Library.recoverCatalog(root, 'other.db')).close();
        }
        final library = await Library.start(root);
        expect(library.filename, 'other.db');
        expect(library.store.document('d1')['body'], '明示選択');
        library.close();
      },
      skip: !Platform.isWindows,
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
