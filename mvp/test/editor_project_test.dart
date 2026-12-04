import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/editor_project_format.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';

import '../tool/src/sqlite_audit.dart';
import 'fixtures/editor_project_worker.dart';
import 'fixtures/process_checkpoint.dart';
import 'fixtures/project_exchange_fixture.dart';
import 'fixtures/sqlite_audit_fixture.dart';

void main() {
  late Directory seedRoot;
  late Directory sourceRoot;
  late Directory temp;
  late Directory root;
  late ProjectExchangeArchive archive;
  late ProjectExchangeArchive targetArchive;
  late File sourceProof;

  setUpAll(() async {
    seedRoot = await Directory.systemTemp.createTemp('editor-baseline-');
    final fixture = await seedExchange(seedRoot, configure: useEditorDates);
    archive = fixture.archive;
    sourceRoot = fixture.root;
    sourceProof = exchangeFile(fixture.published, 'complete.json');
    final catalog = await rebuildSyntheticCatalog(sourceRoot);
    final target = catalog.projects.singleWhere((item) => item.work == 'w2');
    targetArchive = await buildMigratedProjectExchange(
      sourceRoot,
      operation: exchangeOperation,
      project: target.project,
    );
  });
  tearDownAll(() => seedRoot.delete(recursive: true));
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('project-editor-');
    root = await exchangeFolder(temp, 'workspace').create();
  });
  tearDown(() => temp.delete(recursive: true));

  Future<EditorProjectLocation> prepare() =>
      provisionSyntheticEditorProject(root, archive);

  test('実Manuscriptで編集・範囲追従・Undo/Redo・下書き・確定保存を復元', () async {
    final init = await prepare();
    final before = await sourceProof.readAsBytes();
    expect(init.ticket, 0);
    final store = openSyntheticEditorProject(root, init.project);
    final manuscript = Manuscript(store, 'd1');
    final originalLink = manuscript.references.single;
    try {
      const range = TextRange(start: 0, end: 1);
      manuscript.setReference(name: '編集位置', selection: range);
      final id = manuscript.references.last.id;
      edit(manuscript, start: 0, end: 0, replacement: '😀');
      edit(manuscript, start: 3, end: 3, replacement: '後');
      edit(manuscript, start: 3, end: 4, replacement: '');
      expect(manuscript.reference(id)!.range.start, 2);
      expect(manuscript.reference(id)!.range.end, 3);
      expect(manuscript.reference(id)!.range.anchor, '猫');
      manuscript.undoEdit();
      expect(manuscript.controller.text, startsWith('😀猫後'));
      manuscript.redoEdit();
      expect(manuscript.controller.text, '😀$firstBody');
      expect(manuscript.reference(id)!.range.status, DecorationStatus.active);
      expect(
        manuscript.reference(originalLink.id)!.target,
        originalLink.target,
      );
      edit(manuscript, start: 0, end: 2, replacement: '');
      expect(manuscript.reference(id)!.range.start, 0);
      manuscript.undoEdit();
      expect(manuscript.reference(id)!.range.start, 2);
      manuscript.setReference(
        target: (document: 'd1', anchor: id, project: init.project),
        selection: const TextRange(start: 3, end: 5),
      );
      final local = manuscript.references.last;
      expect(manuscript.keep(), isTrue);
      expect(store.document('d1')['rev'], 2);
      expect(store.pendingDraft('d1', 2)!['body'], '😀$firstBody');
      expect(
        store.references
            .forOpen('d1')
            .where((item) => item.id == id)
            .single
            .range
            .start,
        2,
      );
      expect(manuscript.save(), isTrue);
      expect(store.document('d1')['rev'], 3);
      expect(
        store.references
            .revision('d1', 3)
            .singleWhere((ref) => ref.id == local.id)
            .target,
        local.target,
      );
      expect(store.drafts().map((row) => row['id']), contains('old'));
      expect(
        store.db
            .select("SELECT body FROM revisions WHERE doc='d1' ORDER BY rev")
            .map((row) => row['body']),
        [null, '', firstBody, '😀$firstBody'],
      );
    } finally {
      manuscript.dispose();
      store.close();
    }
    final index = exchangeFile(root, 'editor-catalog.json');
    await index.delete();
    final found = (await rebuildEditorProjectCatalog(root)).projects.single;
    expect(found.project, init.project);
    expect(found.ticket, greaterThan(0));
    expect(found.originSeal, init.originSeal);
    await index.writeAsString('壊れた台帳');
    expect((await rebuildEditorProjectCatalog(root)).projects.single, found);
    final reopened = openSyntheticEditorProject(root, found.project);
    final restored = Manuscript(reopened, 'd1');
    try {
      expect(restored.controller.text, '😀$firstBody');
      expect(
        restored.references
            .where((item) => item.target == null)
            .single
            .range
            .start,
        2,
      );
      expect(await sourceProof.readAsBytes(), before);
    } finally {
      restored.dispose();
      reopened.close();
    }
  });

  test('明示UUIDで作品間参照を解決し、同名・同一旧IDへ付け替えない', () async {
    final a = await prepare();
    final b = await provisionSyntheticEditorProject(root, targetArchive);
    final sameSeed = await exchangeFolder(temp, 'same-identifiers').create();
    final duplicate = await seedExchange(
      sameSeed,
      library: 'f34266a6-e954-4927-9920-f455e1e78206',
    );
    final c = await provisionSyntheticEditorProject(root, duplicate.archive);
    final first = openSyntheticEditorProject(root, a.project);
    final second = openSyntheticEditorProject(root, b.project);
    final unrelated = openSyntheticEditorProject(root, c.project);
    final scope = ProjectStoreScope()
      ..register(first)
      ..register(unrelated);
    final editor = Manuscript(first, 'd1');
    final target = Manuscript(second, 'd2');
    try {
      final link = editor.references.single;
      expect(link.target!.project, b.project);
      expect(first.resolveTargetStore(link.target!), isNull);
      expect(
        first.resolveTargetStore((
          document: 'd1',
          anchor: null,
          project: c.project,
        )),
        same(unrelated),
      );
      expect(
        first.resolveTargetStore((document: 'd1', anchor: null, project: null)),
        isNull,
      );
      scope.register(second);
      expect(first.resolveTargetStore(link.target!), same(second));
      expect(second.references.locate('d2')?.node['id'], 'd2');
      expect(second.backlinksTo('d2').single.project, a.project);
      expect(unrelated.backlinksTo('d1'), isEmpty);
      expect(target.reference(link.target!.anchor!)?.name, '項目');
      target.removeReference(link.target!.anchor!);
      expect(target.save(), isTrue);
      expect(
        second.references
            .forOpen('d2')
            .where((ref) => ref.id == link.target!.anchor),
        isEmpty,
      );
      expect(second.backlinksTo('d2').single.link.target, link.target);
      expect(editor.reference(link.id)!.target, link.target);

      editor.setReference(
        id: link.id,
        target: (document: 'd1', anchor: null, project: c.project),
      );
      expect(editor.save(), isTrue);
      expect(second.backlinksTo('d2'), isEmpty);
      expect(unrelated.backlinksTo('d1').single.project, a.project);
      expect(unrelated.document('d1')['rev'], 2);
      expect(first.document('d1')['rev'], 3);
      expect(
        () => first.keepDraft('wrong', 'd2', 0, 'wrong'),
        throwsA(isA<SqliteException>()),
      );
      expect(first.drafts().any((row) => row['id'] == 'wrong'), isFalse);
      expect(() => scope.register(first), throwsStateError);
    } finally {
      editor.dispose();
      target.dispose();
      for (final store in [first, second, unrelated]) {
        store.close();
      }
    }
  });

  test('別接続の同時編集で先の確定版と後続の競合下書きを保全', () async {
    final init = await prepare();
    final a = openSyntheticEditorProject(root, init.project);
    final b = openSyntheticEditorProject(root, init.project);
    final first = Manuscript(a, 'd1');
    final second = Manuscript(b, 'd1');
    try {
      edit(first, start: 0, end: 0, replacement: '一');
      edit(second, start: 0, end: 0, replacement: '二');
      expect(first.save(), isTrue);
      expect(second.save(), isFalse);
      expect(second.failed, isTrue);
      expect(a.document('d1')['body'], '一$firstBody');
      expect(
        b.pendingDraft('d1', 3, recovery: second.key)!['body'],
        '二$firstBody',
      );
    } finally {
      first.dispose();
      second.dispose();
      a.close();
      b.close();
    }
    final reopened = openSyntheticEditorProject(root, init.project);
    try {
      expect(reopened.document('d1')['body'], '一$firstBody');
      expect(reopened.pendingDraft('d1', 3), isNull);
      expect(
        reopened.drafts().any((row) => row['body'] == '二$firstBody'),
        isTrue,
      );
    } finally {
      reopened.close();
    }
  });

  test('1023回を超える確定保存でもDB一式の複製を作らない', () async {
    final init = await prepare();
    final store = openSyntheticEditorProject(root, init.project);
    try {
      var revision = 2;
      for (var index = 0; index < 1030; index++) {
        revision = store.save(
          'sequence',
          'd1',
          revision,
          '版 $index',
          manuscriptReferences: const [],
        );
      }
      expect(revision, 1032);
      expect(verifiedEditorTicket(store.db), greaterThan(2048));
    } finally {
      store.close();
    }
    final files = root
        .listSync(recursive: true)
        .whereType<File>()
        .map((file) => file.uri.pathSegments.last);
    expect(files.where((name) => name.endsWith('.sqlite')), ['project.sqlite']);
    expect(
      (await rebuildEditorProjectCatalog(root)).projects.single.ticket,
      greaterThan(2048),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  for (final point in ProjectWritePoint.values) {
    test('保存トランザクション中の強制終了 ${point.name}', () async {
      final project = (await prepare()).project;
      final draftPhase = point.name.startsWith('draft');
      await stopWorker(temp, [
        draftPhase ? 'draft' : 'revision',
        root.path,
        project,
        point.name,
      ]);
      final reopened = openSyntheticEditorProject(root, project);
      Manuscript? recovery;
      try {
        expect(reopened.document('d1')['rev'], 2);
        expect(reopened.document('d1')['body'], firstBody);
        expect(
          reopened.db.select(
            "SELECT rev FROM revisions WHERE doc='d1' AND rev=3",
          ),
          isEmpty,
        );
        expect(verifiedEditorTicket(reopened.db), draftPhase ? 0 : 1);
        reopened.checkIntegrity();
        expect(reopened.references.revision('d1', 3), isEmpty);
        if (draftPhase) {
          expect(reopened.pendingDraft('d1', 2, recovery: 'forced'), isNull);
          expect(reopened.references.draft('forced'), isEmpty);
        } else {
          expect(
            reopened.pendingDraft('d1', 2, recovery: 'forced')!['body'],
            interruptedBody,
          );
          expect(reopened.references.draft('forced'), stopReferences(project));
          recovery = Manuscript(reopened, 'd1', recovery: 'forced');
          expect(recovery.save(), isTrue);
          expect(reopened.document('d1')['body'], interruptedBody);
          expect(
            reopened.references.revision('d1', 3),
            stopReferences(project),
          );
        }
        expect(verifiedEditorTicket(reopened.db), draftPhase ? 0 : 3);
      } finally {
        recovery?.dispose();
        reopened.close();
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  for (final mode in ['after-save', 'after-draft', 'memory-only']) {
    test('強制終了後に永続化に成功した本文と付随データを照合する $mode', () async {
      final project = (await prepare()).project;
      await stopWorker(temp, [mode, root.path, project, 'after']);
      final store = openSyntheticEditorProject(root, project);
      final manuscript = Manuscript(store, 'd1');
      try {
        store.checkIntegrity();
        final committed = mode == 'after-save';
        final head = store.document('d1');
        expect(head['rev'], committed ? 3 : 2);
        expect(
          _bodyHash(head['body'] as String),
          _bodyHash(committed ? interruptedBody : firstBody),
        );
        expect(
          _bodyHash(manuscript.controller.text),
          _bodyHash(interruptedBody),
        );
        expect(manuscript.references, stopReferences(project));
        expect(manuscript.dirty, !committed);
        expect(
          store.pendingDraft('d1', head['rev'] as int)?['id'],
          committed ? null : 'forced',
        );
        expect(
          store.db.select("SELECT rev FROM revisions WHERE doc='d1' AND rev>2"),
          hasLength(committed ? 1 : 0),
        );
      } finally {
        manuscript.dispose();
        store.close();
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  test('SQLite FULLで保存を拒否し、以前の下書きを保ってから再試行する', () async {
    final project = (await prepare()).project;
    final store = openSyntheticEditorProject(root, project);
    final editor = Manuscript(store, 'd1');
    try {
      editor.controller.text = interruptedBody;
      expect(editor.keep(), isTrue);
      final pageLimit = store.db
          .select('PRAGMA max_page_count')
          .single
          .values
          .single;
      final pages = store.db.select('PRAGMA page_count').single.values.single;
      store.db.execute('PRAGMA max_page_count=$pages');
      final oversized = List.filled(512 * 1024, 'あ').join();
      expect(
        () => store.keepDraft(editor.key, 'd1', 2, oversized),
        throwsA(
          isA<SqliteException>().having(
            (error) => error.resultCode,
            'SQLite result code',
            SqlError.SQLITE_FULL,
          ),
        ),
      );
      editor.controller.text = oversized;
      expect(editor.save(), isFalse);
      expect(_bodyHash(editor.controller.text), _bodyHash(oversized));
      expect(
        _bodyHash(store.document('d1')['body'] as String),
        _bodyHash(firstBody),
      );
      expect(store.document('d1')['rev'], 2);
      expect(
        _bodyHash(store.pendingDraft('d1', 2)!['body'] as String),
        _bodyHash(interruptedBody),
      );
      expect(store.db.autocommit, isTrue);
      store.checkIntegrity();
      store.db.execute('PRAGMA max_page_count=$pageLimit');
      expect(editor.save(), isTrue);
      expect(store.document('d1')['rev'], 3);
      expect(
        _bodyHash(store.document('d1')['body'] as String),
        _bodyHash(oversized),
      );
      expect(store.pendingDraft('d1', 2), isNull);
    } finally {
      editor.dispose();
      store.close();
    }
  });

  test('確定保存失敗は履歴と装飾・参照をロールバックし下書きから再試行できる', () async {
    final project = (await prepare()).project;
    var fault = true;
    final store = openSyntheticEditorProject(
      root,
      project,
      checkpoint: (point) {
        if (fault && point == ProjectWritePoint.revisionLink) {
          throw StateError('合成のトランザクション障害');
        }
      },
    );
    final editor = Manuscript(store, 'd1');
    try {
      edit(editor, start: 0, end: 0, replacement: '《《追記》》');
      expect(editor.save(), isFalse);
      final expected = _bodyHash(editor.controller.text);
      final refs = editor.references;
      expect(store.document('d1')['rev'], 2);
      expect(
        _bodyHash(store.document('d1')['body'] as String),
        _bodyHash(firstBody),
      );
      expect(
        store.db.select("SELECT rev FROM revisions WHERE doc='d1' AND rev=3"),
        isEmpty,
      );
      expect(store.references.revision('d1', 3), isEmpty);
      expect(
        _bodyHash(store.pendingDraft('d1', 2)!['body'] as String),
        expected,
      );
      expect(store.references.draft(editor.key), refs);
      store.checkIntegrity();
      fault = false;
      expect(editor.save(), isTrue);
      expect(store.document('d1')['rev'], 3);
      expect(_bodyHash(store.document('d1')['body'] as String), expected);
      expect(store.references.revision('d1', 3), refs);
      expect(store.pendingDraft('d1', 2), isNull);
    } finally {
      editor.dispose();
      store.close();
    }
  });

  test('複数の下書きから新しい同一リビジョンを開き、古い候補は保持する', () async {
    final project = (await prepare()).project;
    final store = openSyntheticEditorProject(root, project);
    final initial = store.drafts().map((row) => row['id']).toList();
    try {
      store.keepDraft('audit-older', 'd1', 2, '旧候補$firstBody');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      store.keepDraft('audit-newest', 'd1', 2, '新候補$firstBody');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      store.keepDraft('audit-stale', 'd1', 1, '別の旧リビジョン$firstBody');
    } finally {
      store.close();
    }
    final reopened = openSyntheticEditorProject(root, project);
    final manuscript = Manuscript(reopened, 'd1');
    try {
      expect(manuscript.recoveredDraft?.$1, 'audit-newest');
      expect(
        _bodyHash(reopened.document('d1')['body'] as String),
        _bodyHash(firstBody),
      );
      expect(manuscript.save(), isTrue);
      expect(reopened.document('d1')['rev'], 3);
      expect(
        _bodyHash(reopened.document('d1')['body'] as String),
        _bodyHash('新候補$firstBody'),
      );
      expect(
        reopened.drafts().map((row) => row['id']),
        unorderedEquals([...initial, 'audit-older', 'audit-stale']),
      );
    } finally {
      manuscript.dispose();
      reopened.close();
    }
  });

  for (final point in EditorRegistrationPoint.values) {
    test('管理台帳登録の前後で強制終了 ${point.name}', () async {
      final project = archive.project.project;
      await stopWorker(
        temp,
        ['register', root.path, project, point.name],
        extra: [sourceRoot.path],
      );
      expect(
        exchangeFile(root, 'editor-catalog.json').existsSync(),
        point == EditorRegistrationPoint.afterCatalog,
      );
      final rebuilt = await rebuildEditorProjectCatalog(root);
      expect(rebuilt.projects.single.project, project);
      expect(rebuilt.rejected, isEmpty);
      final reopened = openSyntheticEditorProject(root, project);
      try {
        expect(reopened.document('d1')['body'], firstBody);
      } finally {
        reopened.close();
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  test('直接変更と壊れたDBを再登録せず原状を維持', () async {
    final a = await prepare();
    final b = await provisionSyntheticEditorProject(root, targetArchive);
    final first = editorProjectDatabase(root, a.project);
    final second = editorProjectDatabase(root, b.project);
    changeDatabase(
      first,
      (db) => db.execute(
        "UPDATE revisions SET body='外部で書換' WHERE doc='d1' AND rev=2",
      ),
    );
    await second.writeAsString('破損したSQLite', flush: true);
    final verdict = await rebuildEditorProjectCatalog(root);
    expect(verdict.projects, isEmpty);
    expect(verdict.rejected[a.project], 'unverified_editor_database');
    expect(verdict.rejected[b.project], 'editor_sqlite_read_failed');
    expect(
      () => openSyntheticEditorProject(root, a.project),
      throwsA(isA<ExchangeException>()),
    );
    expect(await second.readAsString(), '破損したSQLite');
    final raw = sqlite3.open(first.path, mode: OpenMode.readOnly);
    try {
      expect(
        raw
            .select("SELECT body FROM revisions WHERE doc='d1' AND rev=2")
            .single['body'],
        '外部で書換',
      );
    } finally {
      raw.close();
    }
  });
}

void edit(
  Manuscript editor, {
  required int start,
  required int end,
  required String replacement,
}) {
  final value = TextEditingValue(
    text: editor.controller.text.replaceRange(start, end, replacement),
    selection: TextSelection.collapsed(offset: start + replacement.length),
  );
  editor.applyTrackedInput(value, [
    (
      operation: (start: start, end: end, inserted: replacement),
      composingBefore: TextRange.empty,
    ),
  ], () => editor.controller.value = value);
}

Digest _bodyHash(String body) => sha256.convert(utf8.encode(body));
