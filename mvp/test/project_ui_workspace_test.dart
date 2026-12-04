import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/project_ui_workspace.dart';
import '../tool/src/sqlite_audit.dart';
import 'fixtures/process_checkpoint.dart';
import 'fixtures/project_exchange_fixture.dart';
import 'fixtures/sqlite_audit_fixture.dart';

void main() {
  late Directory temp;
  late Directory root;
  late File source;
  late ProjectUiWorkspace workspace;
  var closed = false;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('project-ui-acceptance-');
    source = syntheticDatabase(temp, 'sample.sqlite');
    changeDatabase(source, useEditorDates);
    root = exchangeFolder(temp, 'workspace');
    workspace = ProjectUiWorkspace.open(root);
    closed = false;
  });

  tearDown(() async {
    if (!closed) workspace.close();
    await temp.delete(recursive: true);
  });

  test('プレビュー中は登録せず、確認後に変更された入力を拒否する', () async {
    final plan = await workspace.preview(source);
    expect(plan.plan.passed, isTrue);
    expect(plan.plan.workNames.values, unorderedEquals(['同名', '同名', '削除']));
    expect(plan.plan.crossProjectReferences, 2);
    expect(plan.plan.unresolvedReferences, 0);
    expect((await workspace.scan()).pending, 0);
    changeDatabase(source, (db) {
      db.execute("UPDATE works SET name='changed' WHERE id='w1'");
    });
    final changed = await source.readAsBytes();
    await expectLater(workspace.migrate(plan), throwsFormatException);
    expect((await workspace.scan()).projects, isEmpty);
    expect(await source.readAsBytes(), changed);
  });

  test('台帳消失と破損から再発見し、衝突したZIPと壊れた入力を拒否する', () async {
    final original = await source.readAsBytes();
    final preview = await workspace.preview(source);
    await workspace.migrate(preview);
    final id = preview.plan.projects['w1']!;
    final otherId = preview.plan.projects['w2']!;
    final catalog = await workspace.scan();
    expect(
      catalog.projects.keys,
      unorderedEquals(preview.plan.projects.values),
    );
    final project = catalog.projects[id]!;
    final preference = exchangeFile(root, 'active-project');
    final session = await workspace.openProject(id);
    final peer = session.store.resolveTargetStore((
      document: 'd2',
      anchor: 'anchor',
      project: otherId,
    ));
    expect(peer?.project, otherId);
    session.activateProject(peer!);
    session.close();
    expect((await workspace.scan()).active, otherId);

    final derived = exchangeFile(project.root, 'project-catalog.json');
    await derived.delete();
    expect((await workspace.scan()).projects.keys, contains(id));
    await derived.writeAsString('corrupt');
    expect((await workspace.scan()).projects.keys, contains(id));
    await preference.writeAsString('corrupt');
    expect((await workspace.scan()).active, isNull);
    expect((await workspace.scan()).rejected, contains('現在の選択'));

    final zip = exchangeFile(temp, 'saved.zip');
    final archive = await workspace.exportZip(id);
    await zip.writeAsBytes(archive.bytes);
    expect(await workspace.importZip(zip), isFalse);
    final receiver = ProjectUiWorkspace.open(exchangeFolder(temp, 'receiver'));
    try {
      expect(await receiver.importZip(zip), isTrue);
      final duplicateSource = await receiver.preview(source);
      await expectLater(
        receiver.migrate(duplicateSource),
        throwsFormatException,
      );
      final retained = await receiver.scan();
      expect(retained.projects.keys, [id]);
      expect(retained.pending, 0);
    } finally {
      receiver.close();
    }
    final modified = await workspace.openProject(id);
    modified.store.setTemplate(['変更内容']);
    modified.close();
    await expectLater(
      workspace.importZip(zip),
      throwsA(
        isA<ExchangeException>().having(
          (error) => error.code,
          'code',
          'exchange_uuid_collision',
        ),
      ),
    );
    final malformed = exchangeFile(temp, 'bad.zip');
    await malformed.writeAsBytes([80, 75, 3, 4, 1]);
    await expectLater(
      workspace.importZip(malformed),
      throwsA(isA<ExchangeException>()),
    );
    final badDb = exchangeFile(temp, 'bad.sqlite');
    await badDb.writeAsBytes(original.take(300).toList());
    expect((await workspace.preview(badDb)).plan.passed, isFalse);
    final old = await workspace.openLegacyCopy(source);
    expect(old.store.document('d1')['body'], firstBody);
    final scratch = old.directory;
    old.close();
    await scratch.delete(recursive: true);

    final dbFile = editorProjectDatabase(project.root, id);
    await dbFile.writeAsBytes([9, 8, 7]);
    final after = await workspace.scan();
    expect(after.projects.keys, isNot(contains(id)));
    expect(after.active, isNull);
    expect(after.rejected.values, contains('editor_sqlite_read_failed'));
    expect(await source.readAsBytes(), original);
  });

  for (final point in [
    PublicationCheckpoint.firstDatabase.name,
    WorkspaceMigrationPoint.beforeEditorRegistration.name,
    WorkspaceMigrationPoint.beforeVisibility.name,
  ]) {
    test(
      '強制終了後に非公開の段階から再試行する $point',
      () async {
        final original = await source.readAsBytes();
        workspace.close();
        closed = true;
        await stopWorker(temp, [
          root.path,
          source.path,
          point,
        ], script: 'test/fixtures/project_ui_worker.dart');
        workspace = ProjectUiWorkspace.open(root);
        closed = false;
        final before = await workspace.scan();
        expect(before.projects, isEmpty);
        expect(before.pending, 1);
        final preview = await workspace.preview(source);
        await workspace.migrate(preview);
        final after = await workspace.scan();
        expect(after.pending, 0);
        expect(
          after.projects.keys,
          unorderedEquals(preview.plan.projects.values),
        );
        expect(after.active, isNull);
        expect(await source.readAsBytes(), original);
      },
      skip: !Platform.isWindows,
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
