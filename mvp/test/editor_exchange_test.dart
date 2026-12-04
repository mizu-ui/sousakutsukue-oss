import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/bookmarks.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/manuscript_search.dart';
import 'package:mvp/writing_position.dart';

import '../tool/src/sqlite_audit.dart';
import 'fixtures/exchange_zip_mutation.dart';
import 'fixtures/process_checkpoint.dart';
import 'fixtures/project_exchange_fixture.dart';
import 'fixtures/sqlite_audit_fixture.dart';

void main() {
  late Directory fixtures;
  late Directory migration;
  late ProjectExchangeArchive original;
  late String destinationProject;
  late Directory temp;
  late Directory source;
  late Directory destination;

  setUpAll(() async {
    fixtures = await Directory.systemTemp.createTemp(
      'editor-exchange-fixture-',
    );
    final seed = await seedExchange(fixtures, configure: useEditorDates);
    migration = seed.root;
    original = seed.archive;
    destinationProject = (await rebuildSyntheticCatalog(migration)).projects
        .singleWhere((row) => row.work == 'w2')
        .project;
  });
  tearDownAll(() => fixtures.delete(recursive: true));
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('editor-exchange-test-');
    source = await exchangeFolder(temp, 'source').create();
    destination = await exchangeFolder(temp, 'destination').create();
  });
  tearDown(() => temp.delete(recursive: true));

  String getId() => original.project.project;
  Future<EditorExchangeReceipt> restore(Directory root, ExchangeZip zip) =>
      importEditorProjectExchangeStream(root, Stream.value(zip.bytes));

  test('実Manuscriptで複数版・装飾・アンカー・リンクを編集し、全行を復元', () async {
    expect(
      (await restore(source, original)).status,
      ExchangeImportStatus.imported,
    );
    expect(
      (await restore(source, original)).status,
      ExchangeImportStatus.alreadyImported,
    );
    final id = getId();
    final store = openSyntheticEditorProject(source, id);
    final document = Manuscript(store, 'd1');
    try {
      store.renameWork('w1', '改名した作品');
      store.setTemplate(['本文', '人物']);
      store.setSetting('document', 'd1');
      insert(document, '海《うみ》《《試験》》');
      const first = TextRange(start: 0, end: 1);
      document.setReference(name: '新規の目印', selection: first);
      final anchor = document.references.last.id;
      document.setReference(
        target: (document: 'd1', project: id, anchor: anchor),
        selection: first,
      );
      document.setReference(
        target: (document: 'd2', project: destinationProject, anchor: 'anchor'),
        selection: first,
      );
      final newLink = document.references.last.id;
      expect(document.save(), isTrue);
      document.setReference(
        id: newLink,
        target: (document: 'd2', project: destinationProject, anchor: null),
      );
      insert(document, '夜');
      expect(document.save(), isTrue);
      insert(
        document,
        '稿',
      ); // The most recent draft is deliberately uncommitted.
      expect(document.keep(), isTrue);

      final before = inventorySyntheticEditorProject(source, id);
      final sidecar = BookmarkShelf(source, id, 'w1');
      final bookmarkBody = document.controller.text;
      sidecar.change('bookmark', (
        id: 'bookmark',
        name: '合成しおり',
        position: WritingPosition.at(
          'd1',
          bookmarkBody,
          0,
          searchFingerprint(bookmarkBody),
        ),
      ));
      expect(inventorySyntheticEditorProject(source, id).sha256, before.sha256);
      final zip = await buildEditedProjectExchange(source, id);
      expect(zip.project, before.project);
      expect(zip.inventorySha256, before.sha256);
      expect(
        utf8.decode(zip.bytes, allowMalformed: true),
        isNot(contains(privateOtherText)),
      );
      expect(
        utf8.decode(zip.bytes, allowMalformed: true),
        isNot(contains(privateSharedWarning)),
      );
      expect(
        utf8.decode(zip.bytes, allowMalformed: true),
        isNot(contains(privateSharedRaw)),
      );

      await expectLater(
        importProjectExchangeStream(destination, Stream.value(zip.bytes)),
        fails('unsupported_exchange_version'),
      );
      final EditorExchangeReceipt receipt;
      if (Platform.isWindows) {
        final output = exchangeFile(temp, Uri.encodeComponent('編集済み・交換.zip'));
        await writeWindowsProjectExchange(zip, output);
        receipt = await importWindowsEditorProjectExchange(destination, output);
        expect(
          sha256.convert(await output.readAsBytes()),
          sha256.convert(zip.bytes),
        );
      } else {
        receipt = await restore(destination, zip);
      }
      expect(receipt.status, ExchangeImportStatus.imported);
      expect(BookmarkShelf(destination, id, 'w1').items, isEmpty);
      expect(
        BookmarkShelf(
          source,
          id,
          'w1',
        )['bookmark']!.position.matches(bookmarkBody),
        isTrue,
      );
      expect(
        receipt.omissions.single.omitted,
        containsAll([
          'complete_receipt',
          'other_works',
          'shared_warnings',
          'shared_raw',
        ]),
      );
      expect(
        inventorySyntheticEditorProject(destination, id).sha256,
        before.sha256,
      );
      expect(
        inventorySyntheticEditorProject(destination, id).counts,
        before.counts,
      );
      expect(
        (await restore(destination, zip)).status,
        ExchangeImportStatus.alreadyImported,
      );
      final reopened = openSyntheticEditorProject(destination, id);
      final continued = Manuscript(reopened, 'd1');
      try {
        expect(reopened.template, ['本文', '人物']);
        expect(reopened.document('d1')['body'], '夜海《うみ》《《試験》》$firstBody');
        expect(continued.controller.text, '稿夜海《うみ》《《試験》》$firstBody');
        expect(
          continued.references.where((ref) => ref.target?.project == id),
          hasLength(1),
        );
        expect(continued.reference(newLink)!.target!.anchor, isNull);
        expect(
          reopened.resolveTargetStore(continued.reference(newLink)!.target!),
          isNull,
        );
        final historicDraft = reopened.pendingDraft('d1', 4, recovery: 'old');
        expect(historicDraft?['base'], 1);
        expect(historicDraft?['base'], isNot(reopened.document('d1')['rev']));
        expect(reopened.drafts().map((row) => row['id']), contains('old'));
        insert(continued, '続');
        expect(continued.save(), isTrue);
        await expectLater(
          restore(destination, zip),
          fails('exchange_uuid_collision'),
        );
      } finally {
        continued.dispose();
        reopened.close();
      }
      expect(inventorySyntheticEditorProject(source, id).sha256, before.sha256);
      expect(exchangeFolder(source, '.staging').listSync(), isEmpty);
    } finally {
      document.dispose();
      store.close();
    }
  });

  test('スナップショット固定中も別接続で確定保存でき、書き出しは元の単一時点', () async {
    await restore(source, original);
    final id = getId();
    final store = openSyntheticEditorProject(source, id);
    try {
      final before = inventorySyntheticEditorProject(source, id);
      var saved = false;
      final zip = await buildEditedProjectExchange(
        source,
        id,
        checkpoint: (point) async {
          if (point != EditorExportPoint.snapshotPinned) return;
          store.save(
            'concurrent',
            'd1',
            2,
            '編集中の新しい版',
            manuscriptReferences: const [],
          );
          saved = true;
        },
      );
      expect(saved, isTrue);
      expect(store.document('d1')['body'], '編集中の新しい版');
      expect(zip.project.ticket, before.project.ticket);
      expect(zip.inventorySha256, before.sha256);
      expect(
        (await restore(destination, zip)).status,
        ExchangeImportStatus.imported,
      );
      final restored = openSyntheticEditorProject(destination, id);
      try {
        expect(restored.document('d1')['body'], firstBody);
        expect(restored.document('d1')['rev'], 2);
      } finally {
        restored.close();
      }
      expect(
        inventorySyntheticEditorProject(source, id).sha256,
        isNot(before.sha256),
      );
    } finally {
      store.close();
    }
  });

  test('同じUUIDかつ同じ更新番号でも別内容のZIPを上書きしない', () async {
    await restore(source, original);
    await restore(destination, original);
    final id = getId();
    for (final (index, root) in [source, destination].indexed) {
      final store = openSyntheticEditorProject(root, id);
      try {
        store.save(
          'distinct',
          'd1',
          2,
          '別内容 $index',
          manuscriptReferences: const [],
        );
      } finally {
        store.close();
      }
    }
    final incoming = await buildEditedProjectExchange(source, id);
    final existing = inventorySyntheticEditorProject(destination, id);
    expect(incoming.project.ticket, existing.project.ticket);
    expect(incoming.inventorySha256, isNot(existing.sha256));
    await expectLater(
      restore(destination, incoming),
      fails('exchange_uuid_collision'),
    );
    expect(
      inventorySyntheticEditorProject(destination, id).sha256,
      existing.sha256,
    );
  });

  test('移行・交換・編集を再発見し、改名とアクティブ選択を台帳再構築後も保持', () async {
    final root = await exchangeFolder(temp, 'combined').create();
    final seedRoot = await exchangeFolder(temp, 'local-fixture').create();
    final local = await seedExchange(seedRoot, configure: useEditorDates);
    await publishSyntheticMigration(
      local.source,
      root,
      operation: exchangeOperation,
      library: exchangeLibrary,
    );
    final before = await rebuildUnifiedProjectCatalog(root);
    final id = before.projects.singleWhere((row) => row.work == 'w1').project;
    final baseline = await buildMigratedProjectExchange(
      root,
      operation: exchangeOperation,
      project: id,
    );
    await provisionSyntheticEditorProject(root, baseline);

    final otherRoot = await exchangeFolder(temp, 'other-fixture').create();
    final other = await seedExchange(
      otherRoot,
      library: 'f34266a6-e954-4927-9920-f455e1e78206',
    );
    expect(
      (await importProjectExchangeStream(
        root,
        Stream.value(other.archive.bytes),
      )).status,
      ExchangeImportStatus.imported,
    );
    final selected = await selectUnifiedEditorProject(root, id);
    expect(selected.activeProject, id);
    expect(
      selected.projects.map((row) => row.kind).toSet(),
      UnifiedProjectKind.values.toSet(),
    );
    expect(
      selected.projects.where((row) => row.project == id).single.kind,
      UnifiedProjectKind.editor,
    );

    final store = openSyntheticEditorProject(root, id);
    try {
      store.renameWork('w1', '再発見のため改名');
      store.save('first', 'd1', 2, '台帳の外にある原稿');
    } finally {
      store.close();
    }
    final index = exchangeFile(root, 'project-catalog.json');
    await index.delete();
    final rebuilt = await rebuildUnifiedProjectCatalog(root);
    expect(rebuilt.activeProject, id);
    final active = rebuilt.projects.singleWhere((row) => row.project == id);
    expect(active.name, '再発見のため改名');
    expect(active.ticket, greaterThan(0));
    expect(active.relativePath, 'editor-projects/$id/project.sqlite');
    await index.writeAsString('破損');
    expect(
      (await rebuildUnifiedProjectCatalog(root)).projects,
      rebuilt.projects,
    );

    changeDatabase(
      editorProjectDatabase(root, id),
      (db) => db.execute(
        "UPDATE revisions SET body='未承認' WHERE doc='d1' AND rev=3",
      ),
    );
    final rejected = await rebuildUnifiedProjectCatalog(root);
    expect(rejected.rejected[id], 'unverified_editor_database');
    expect(rejected.activeProject, isNull);
    expect(rejected.projects.any((row) => row.project == id), isFalse);
  });

  test('ローカルの交換枝が分岐した場合は旧証拠へ戻さず競合として扱う', () async {
    final id = getId();
    final initial = await importProjectExchangeStream(
      source,
      Stream.value(original.bytes),
    );
    expect(initial.status, ExchangeImportStatus.imported);
    await provisionSyntheticEditorProject(source, original);
    expect(
      (await rebuildUnifiedProjectCatalog(source)).projects.single.kind,
      UnifiedProjectKind.editor,
    );
    final edited = inventorySyntheticEditorProject(source, id);
    await saveSyntheticExchangeRevision(
      source,
      id,
      document: 'd1',
      body: '別分岐',
      created: 'when',
    );
    final conflicted = await rebuildUnifiedProjectCatalog(source);
    expect(conflicted.rejected[id], 'unified_project_collision');
    expect(conflicted.projects, isEmpty);
    expect(inventorySyntheticEditorProject(source, id).sha256, edited.sha256);
  });

  test('取り込み確定後の登録中断を再発見し、改変したDBは書き出さない', () async {
    await restore(source, original);
    final id = getId();
    final zip = await buildEditedProjectExchange(source, id);
    await expectLater(
      importEditorProjectExchangeStream(
        destination,
        Stream.value(zip.bytes),
        onCheckpoint: (phase) async {
          if (phase == ExchangeCheckpoint.installed)
            throw const FileSystemException('injected');
        },
      ),
      fails('editor_exchange_install_failed'),
    );
    expect(
      (await rebuildUnifiedProjectCatalog(destination)).projects.single.project,
      id,
    );
    expect(
      (await restore(destination, zip)).status,
      ExchangeImportStatus.alreadyImported,
    );
    changeDatabase(
      editorProjectDatabase(source, id),
      (db) => db.execute("UPDATE works SET name='外部変更'"),
    );
    await expectLater(
      buildEditedProjectExchange(source, id),
      fails('unverified_editor_database'),
    );
    expect(exchangeFolder(source, '.staging').listSync(), isEmpty);
  });

  test('64 MiB超の作業DBはコピー前に拒否する', () async {
    await restore(source, original);
    final file = editorProjectDatabase(source, getId());
    changeDatabase(
      file,
      (db) => db.execute('''
      CREATE TABLE size_probe(value BLOB);
      INSERT INTO size_probe VALUES (zeroblob($exchangeMaxBytes));
      DROP TABLE size_probe;
    '''),
    );
    expect(await file.length(), greaterThan(exchangeMaxBytes));
    await expectLater(
      buildEditedProjectExchange(source, getId()),
      fails('exchange_size_exceeded'),
    );
    expect(exchangeFolder(source, '.staging').listSync(), isEmpty);
  });

  for (final corruption in [
    'path',
    'truncated',
    'ticket',
    'version',
    'database',
    'reference',
    'provenance',
  ]) {
    test('形式2の改変を拒否 $corruption', () async {
      await restore(source, original);
      final edited = await buildEditedProjectExchange(source, getId());
      final zip = ZipMutation(edited.bytes);
      String expected;
      Uint8List bytes = zip.bytes;
      switch (corruption) {
        case 'path':
          zip.rename('manifest.json', '../target.dat');
          expected = 'unsafe_zip_path';
        case 'truncated':
          bytes = bytes.sublist(0, bytes.length ~/ 2);
          expected = 'invalid_zip_directory';
        case 'ticket':
          zip.editManifest((manifest) => manifest['ticket'] = 1);
          expected = 'editor_exchange_inventory_mismatch';
        case 'version':
          zip.editManifest((manifest) => manifest['format'] = 9);
          expected = 'unsupported_exchange_version';
        case 'database':
          final payload = zip.data('project.sqlite')..[0] = 0;
          zip.replace('project.sqlite', payload);
          zip.editManifest(
            (m) => m['files']['project.sqlite']['sha256'] = sha256
                .convert(payload)
                .toString(),
          );
          expected = 'invalid_sqlite_header';
        case 'reference':
          zip.replaceJsonPayload(
            'references.json',
            'external_project_not_loaded',
            'unexpected_project_not_seed',
          );
          expected = 'exchange_reference_mismatch';
        default:
          zip.replaceJsonPayload(
            'provenance.json',
            'project_projection',
            'complete_receipt__',
          );
          expected = 'editor_project_origin_mismatch';
      }
      await expectLater(
        importEditorProjectExchangeStream(destination, Stream.value(bytes)),
        fails(expected),
      );
      expect(
        (await rebuildUnifiedProjectCatalog(destination)).projects,
        isEmpty,
      );
    });
  }

  test(
    '出力スナップショット中と展開中の強制終了から既存状態を保護',
    () async {
      await restore(source, original);
      final id = getId();
      final before = inventorySyntheticEditorProject(source, id);
      final work = await exchangeFolder(temp, 'signals-export').create();
      const script = 'test/fixtures/editor_exchange_worker.dart';
      await stopWorker(work, ['export', source.path, id], script: script);
      expect(inventorySyntheticEditorProject(source, id).sha256, before.sha256);
      final archive = await buildEditedProjectExchange(source, id);
      final file = exchangeFile(temp, 'after-stop.zip');
      await file.writeAsBytes(archive.bytes, flush: true);
      final signals = await exchangeFolder(temp, 'signals-import').create();
      await stopWorker(signals, [
        'import',
        destination.path,
        file.path,
      ], script: script);
      expect(
        (await rebuildUnifiedProjectCatalog(destination)).projects,
        isEmpty,
      );
      expect(
        (await restore(destination, archive)).status,
        ExchangeImportStatus.imported,
      );
    },
    skip: !Platform.isWindows,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('旧ライブラリの不正な切替と空の既定DBを原本を変えずに拒否', () async {
    final executable = dartSdkExecutable();
    final result = await Process.run(executable, [
      'run',
      'test/fixtures/editor_exchange_worker.dart',
      'legacy',
      source.path,
    ]);
    expect(result.exitCode, 0, reason: result.stderr as String);
    expect(jsonDecode((result.stdout as String).trim()), {
      'switchRejected': true,
      'version': 2,
      'emptyRejected': true,
    });
  }, timeout: const Timeout(Duration(minutes: 1)));
}

Matcher fails(String code) => throwsA(
  isA<ExchangeException>().having((error) => error.code, 'code', code),
);

void insert(Manuscript manuscript, String text) {
  final next = TextEditingValue(
    text: text + manuscript.controller.text,
    selection: TextSelection.collapsed(offset: text.length),
  );
  manuscript.applyTrackedInput(next, [
    (
      operation: (start: 0, end: 0, inserted: text),
      composingBefore: TextRange.empty,
    ),
  ], () => manuscript.controller.value = next);
}
