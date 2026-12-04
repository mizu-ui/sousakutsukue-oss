import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/legacy.dart';
import 'package:sqlite3/sqlite3.dart';

import '../tool/project_ui_workspace.dart';
import '../tool/src/sqlite_audit.dart';
import 'fixtures/direct_legacy_fixture.dart';
import 'fixtures/process_checkpoint.dart';
import 'fixtures/project_exchange_fixture.dart';
import 'fixtures/sqlite_audit_fixture.dart';

void main() {
  late Directory temp;
  late Directory root;
  late File source;
  late ProjectUiWorkspace workspace;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('legacy-direct-test-');
    source = createDirectLegacyFixture(exchangeFile(temp, 'source.bak'));
    root = exchangeFolder(temp, 'workspace');
    workspace = ProjectUiWorkspace.open(root);
  });

  tearDown(() async {
    workspace.close();
    await temp.delete(recursive: true);
  });

  test('全件保全、再取り込み、編集結果と来歴のZIP往復', () async {
    final hash = await digest(source);
    final preview = await workspace.preview(source);
    expect(preview.direct?.works, 2);
    expect(preview.direct?.documents, 45);
    expect(preview.direct?.hash, hash);
    expect(preview.direct?.metadata, 1);
    expect(preview.direct?.warnings, hasLength(3));
    expect((await workspace.scan()).pending, 0);
    await workspace.migrate(preview);
    final catalog = await workspace.scan();
    expect(catalog.projects, hasLength(2));

    final project = catalog.projects.values.singleWhere((entry) {
      final db = sqlite3.open(
        editorProjectDatabase(entry.root, entry.record.project).path,
        mode: OpenMode.readOnly,
      );
      try {
        return db
            .select(
              "SELECT 1 FROM legacy_raw WHERE source_table='novel' AND legacy_id=3",
            )
            .isNotEmpty;
      } finally {
        db.close();
      }
    });
    final id = project.record.project;
    final lib = await workspace.openProject(id);
    final raw = {
      for (final row in lib.store.db.select(
        "SELECT * FROM legacy_raw WHERE source_table='chapter'",
      ))
        row['legacy_id'] as int: row,
    };
    final bodyId = raw[6]!['target'] as String;
    final payload = jsonDecode(raw[6]!['data'] as String) as Map;
    expect(payload['body'], syntheticLegacyBody);
    expect(payload['version'], 123);
    expect(payload['committime'], '架空の日時表記');
    expect(payload['extra'], '追加列の架空の値');
    expect(jsonDecode(raw[72]!['data'] as String)['extra'], {'blob': 'CQA='});
    expect(lib.store.document(raw[12]!['target'] as String)['body'], isNull);
    expect(lib.store.document(raw[72]!['target'] as String)['body'], '');
    final savedBytes = lib.store.db
        .select(
          'SELECT CAST(body AS BLOB) FROM revisions WHERE doc=? AND rev=0',
          [bodyId],
        )
        .single
        .values
        .single;
    expect(savedBytes, utf8.encode(syntheticLegacyBody));
    expect(lib.store.document(bodyId)['body'], syntheticLegacyBody);
    const editedBody = '${syntheticLegacyBody}編集後の架空本文✅';
    expect(lib.store.save('edited-draft', bodyId, 0, editedBody), 1);
    lib.store.setSetting('template', '["編集済み"]');
    lib.close();

    await workspace.migrate(await workspace.preview(source));
    expect(
      (await workspace.scan()).projects.keys,
      unorderedEquals(catalog.projects.keys),
    );
    final reopened = await workspace.openProject(id);
    expect(reopened.store.template, ['編集済み']);
    expect(reopened.store.document(bodyId)['body'], editedBody);
    reopened.close();

    final edited = await workspace.exportZip(id);
    final zip = exchangeFile(temp, 'edited.zip');
    await zip.writeAsBytes(edited.bytes);
    final receiver = ProjectUiWorkspace.open(exchangeFolder(temp, 'receiver'));
    try {
      expect(await receiver.importZip(zip), isTrue);
      final received = await receiver.openProject(id);
      expect(received.store.template, ['編集済み']);
      expect(received.store.document(bodyId)['body'], editedBody);
      final preserved = received.store.db
          .select(
            "SELECT data FROM legacy_raw WHERE source_table='chapter' AND legacy_id=6",
          )
          .single['data'];
      expect(preserved, raw[6]!['data']);
      received.close();
    } finally {
      receiver.close();
    }
    expect(await digest(source), hash);

    changeDatabase(
      source,
      (db) => db.execute("UPDATE chapter SET body='別の架空本文' WHERE id=6"),
    );
    final changed = await workspace.preview(source);
    await expectLater(workspace.migrate(preview), throwsFormatException);
    await workspace.migrate(changed);
    expect((await workspace.scan()).projects, hasLength(4));
    final original = await workspace.openProject(id);
    expect(original.store.template, ['編集済み']);
    original.close();
  });

  for (final (label, sql) in [
    ('同じ識別子と版で異なるテーブル', 'CREATE TABLE unexpected (id)'),
    ('孤立した文書', 'UPDATE chapter SET parent_id=999 WHERE id=6'),
    ('本文の型不正', "UPDATE chapter SET body=X'42' WHERE id=6"),
    ('不正UTF-8', "UPDATE chapter SET body=CAST(X'80' AS TEXT) WHERE id=6"),
    ('トリガー', 'CREATE TRIGGER extra AFTER INSERT ON novel BEGIN SELECT 1; END'),
  ]) {
    test('未対応の入力を選択段階で拒否する $label', () async {
      changeDatabase(source, (db) => db.execute(sql));
      final hash = await digest(source);
      await expectLater(workspace.preview(source), throwsFormatException);
      expect((await workspace.scan()).pending, 0);
      expect(await digest(source), hash);
    });
  }

  test('補助ファイル付き入力を拒否する', () async {
    await File('${source.path}-wal').create();
    await expectLater(workspace.preview(source), throwsFormatException);
    expect((await workspace.scan()).pending, 0);
  });

  test('作品1件の共有メタデータを同じ作品DBに収める', () async {
    changeDatabase(
      source,
      (db) => db.execute(
        'DELETE FROM chapter WHERE parent_id=51; DELETE FROM novel WHERE id=51',
      ),
    );
    await workspace.migrate(await workspace.preview(source));
    final id = (await workspace.scan()).projects.keys.single;
    final project = await workspace.openProject(id);
    expect(
      project.store.db
          .select(
            "SELECT COUNT(*) FROM legacy_raw WHERE source_table='android_metadata'",
          )
          .single
          .values
          .single,
      1,
    );
    project.close();
  });

  for (final point in [
    'directConversion',
    PublicationCheckpoint.firstDatabase.name,
    PublicationCheckpoint.beforePublish.name,
    PublicationCheckpoint.afterPublish.name,
    WorkspaceMigrationPoint.beforeVisibility.name,
  ]) {
    test(
      '強制終了から同じ入力で復旧する $point',
      () async {
        final hash = await digest(source);
        workspace.close();
        try {
          await stopWorker(temp, [
            root.path,
            source.path,
            point,
          ], script: 'test/fixtures/project_ui_worker.dart');
        } finally {
          workspace = ProjectUiWorkspace.open(root);
        }
        expect((await workspace.scan()).projects, isEmpty);
        await workspace.migrate(await workspace.preview(source));
        expect((await workspace.scan()).projects, hasLength(2));
        expect((await workspace.scan()).pending, 0);
        expect(await digest(source), hash);
      },
      skip: !Platform.isWindows,
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
