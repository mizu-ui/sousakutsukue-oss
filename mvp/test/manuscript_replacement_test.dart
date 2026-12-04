import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/editor_project_format.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_reference.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';

import '../tool/src/sqlite_audit.dart';
import 'fixtures/project_exchange_fixture.dart';

void main() {
  late Directory temp;
  late File file;
  late Store store;
  late String work;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('stage17-replacement-');
    file = File.fromUri(temp.uri.resolve('synthetic.sqlite'));
    store = Store.open(file.path, create: true);
    work = store.createWork('合成作品', useTemplate: false);
  });

  tearDown(() {
    store.close();
    temp.deleteSync(recursive: true);
  });

  String seed(String name, String body, {String? parent, String? workId}) {
    final id = store.createNode(workId ?? work, parent, name, false);
    store.save('seed', id, 0, body);
    return id;
  }

  test('105文書、30万字超・1050件を置換し、別作品・ごみ箱・不一致を保持', () {
    final body = 'ABCあ' * 750 + '合成😀\n' * 10;
    final docs = [for (var i = 0; i < 105; i++) seed('章$i', body)];
    final folder = store.createNode(work, null, '削除フォルダ', true);
    final child = seed('配下', body, parent: folder);
    store.trashNode(folder, true);
    final trash = seed('削除', body);
    store.trashNode(trash, true);
    final other = store.createWork('別作品', useTemplate: false);
    final outside = seed('別作品文書', body, workId: other);
    final unmatched = seed('対象外', 'そのまま');

    final watch = Stopwatch()..start();
    final plan = store.previewReplacement(work, '合成😀\n', '改稿𠮷\r\n');
    final previewUs = watch.elapsedMicroseconds;
    expect(plan.count, 1050);
    expect(plan.changes.length, 105);
    expect(plan.changes.first.before, body);
    expect(plan.changes.first.after, endsWith('改稿𠮷\r\n'));
    watch.reset();
    final result = store.applyReplacement(plan);
    final commitUs = watch.elapsedMicroseconds;
    expect(result.length, 105);
    final expected = body.replaceAll('合成😀\n', '改稿𠮷\r\n');
    for (final id in docs) {
      expect(store.document(id), {'rev': 2, 'body': expected});
      expect(store.manuscriptVersion(id, 1).body, body);
    }
    for (final id in [child, trash, outside, unmatched]) {
      expect(store.document(id)['rev'], 1);
    }
    expect(store.drafts(), isEmpty);
    store.checkIntegrity();
    final reopened = Store.open(file.path);
    try {
      expect(reopened.document(docs.last)['body'], expected);
      expect(
        reopened.manuscriptHistory(docs.last).map((entry) => entry.revision),
        [2, 1, 0],
      );
    } finally {
      reopened.close();
    }
    stdout.writeln(
      'STAGE17_REPLACE docs=105 matches=1050 runes=${105 * body.runes.length} preview_us=$previewUs commit_us=$commitUs',
    );
  });

  test('文書限定、空文字削除、空検索、UTF-16境界を照合', () {
    final doc = seed('文書', '𠮷\nabc e\u0301😀');
    final another = seed('他の文書', '𠮷\n');
    expect(
      () => store.previewReplacement(work, '', 'x'),
      throwsA(isA<ReplacementBlocked>()),
    );
    expect(
      () => store.previewReplacement(work, 'abc', 'abc', document: doc),
      throwsA(isA<ReplacementBlocked>()),
    );
    expect(
      () => store.previewReplacement(work, 'e', 'a', document: doc),
      throwsA(isA<ReplacementBlocked>()),
    );
    final plan = store.previewReplacement(work, '𠮷\n', '', document: doc);
    expect(plan.count, 1);
    store.applyReplacement(plan);
    expect(store.document(doc)['body'], 'abc e\u0301😀');
    expect(store.document(another)['body'], '𠮷\n');
  });

  test('本文と読みと傍点の中を置換し、閉じ忘れは警告して原文どおり保存', () {
    const body = '前｜青い猫《ねこ》《《視線》》後';
    final ids = [seed('第一章', body), seed('第二章', body)];
    for (final (from, to) in [('猫', '犬'), ('ねこ', 'いぬ'), ('視線', '動作')]) {
      final plan = store.previewReplacement(work, from, to);
      expect(plan.count, 2);
      expect(plan.notationWarnings, isEmpty);
      expect(store.applyReplacement(plan).keys, unorderedEquals(ids));
    }
    final plan = store.previewReplacement(work, 'いぬ》', 'いぬ');
    expect(plan.changes.first.before, '前｜青い犬《いぬ》《《動作》》後');
    expect(plan.changes.first.after, '前｜青い犬《いぬ《《動作》》後');
    expect(plan.notationWarnings.keys, unorderedEquals(ids));
    store.applyReplacement(plan);
    for (final id in ids) {
      expect(store.document(id)['body'], '前｜青い犬《いぬ《《動作》》後');
      expect(store.manuscriptVersion(id, 1).body, body);
    }
  });

  test('リンクの前後を置換し、重なりは拒否し、旧版を復元', () {
    const original = '\uFEFF前😀\n猫 参照 後😀\n';
    final doc = store.createNode(work, null, '装飾あり', false);
    final position = original.indexOf('猫');
    final linkStart = original.indexOf('参照');
    final refs = <ManuscriptReference>[
      (
        id: 'a',
        name: '合成目印',
        target: null,
        range: (
          start: position,
          end: position + 1,
          anchor: '猫',
          status: DecorationStatus.active,
        ),
      ),
      (
        id: 'l',
        name: null,
        target: (document: doc, anchor: 'a', project: null),
        range: (
          start: linkStart,
          end: linkStart + 2,
          anchor: '参照',
          status: DecorationStatus.active,
        ),
      ),
    ];
    store.save('seed', doc, 0, original, manuscriptReferences: refs);
    for (final search in ['猫', '参']) {
      expect(
        () => store.previewReplacement(work, search, ''),
        throwsA(isA<ReplacementBlocked>()),
      );
    }
    final plan = store.previewReplacement(work, '😀\n', '大きい😀\r\n');
    final next = store.applyReplacement(plan)[doc]!;
    expect(next.body, original.replaceAll('😀\n', '大きい😀\r\n'));
    expect(next.references.last.target, refs.last.target);
    expect(next.references.last.range.start, linkStart + 4);
    expect(store.manuscriptVersion(doc, 1).references, refs);
    final restored = store.restoreManuscriptVersion(work, doc, 2, 1);
    expect(restored.revision, 3);
    expect(restored.body, original);
    expect(restored.references, refs);
    store.checkIntegrity();
  });

  test('他接続が作った旧版下書きと、プレビュー後の本文・対象変更を検知', () {
    final a = seed('第一', '語句');
    final b = seed('第二', '語句');
    final plan = store.previewReplacement(work, '語句', '置換');
    final competing = Store.open(file.path);
    try {
      competing.keepDraft('competing', b, 0, '未保存の別稿');
      expect(
        () => store.applyReplacement(plan),
        throwsA(isA<ReplacementBlocked>()),
      );
      expect(competing.pendingDraft(b, 0)!['body'], '未保存の別稿');
      competing.save('competing', b, 1, '別稿として確定');
      expect(
        () => store.applyReplacement(plan),
        throwsA(isA<ReplacementBlocked>()),
      );
      final next = store.previewReplacement(work, '語句', '置換');
      seed('新しい対象', '語句');
      expect(
        () => store.applyReplacement(next),
        throwsA(isA<ReplacementBlocked>()),
      );
      expect(store.document(a), {'rev': 1, 'body': '語句'});
    } finally {
      competing.close();
    }
  });

  test('作品別SQLiteで2文書目の書込みを失敗させ全変更をロールバック', () async {
    final input = await exchangeFolder(temp, 'input').create();
    final root = await exchangeFolder(temp, 'workspace').create();
    final seed = await seedExchange(
      input,
      configure: (db) {
        db.execute('DELETE FROM draft_reference');
        db.execute('DELETE FROM draft_decoration');
        db.execute('DELETE FROM drafts');
      },
    );
    final project = await provisionSyntheticEditorProject(root, seed.archive);
    var writes = 0;
    var reject = false;
    late final Store projectStore;
    projectStore = openSyntheticEditorProject(
      root,
      project.project,
      checkpoint: (point) {
        if (reject &&
            point == ProjectWritePoint.revisionBody &&
            ++writes == 2) {
          // SQLite error inside the revision transaction, after one complete write.
          projectStore.db.execute(
            'INSERT INTO revisions SELECT * FROM revisions LIMIT 1',
          );
        }
      },
    );
    try {
      final id = projectStore.createNode(project.work, null, '追加章', false);
      final second = projectStore.createNode(project.work, null, '別章', false);
      for (final doc in [id, second]) {
        projectStore.save('seed', doc, 0, '試験語句');
      }
      final prior = verifiedEditorTicket(projectStore.db);
      final plan = projectStore.previewReplacement(
        project.work,
        '試験語句',
        '新しい語句',
      );
      reject = true;
      expect(
        () => projectStore.applyReplacement(plan),
        throwsA(isA<SqliteException>()),
      );
      expect(writes, 2);
      expect(verifiedEditorTicket(projectStore.db), prior);
      expect(projectStore.drafts(), isEmpty);
      for (final doc in [id, second]) {
        expect(projectStore.document(doc), {'rev': 1, 'body': '試験語句'});
        expect(
          projectStore.manuscriptHistory(doc).map((entry) => entry.revision),
          [1, 0],
        );
      }
      reject = false;
      expect(projectStore.applyReplacement(plan).length, 2);
      expect(verifiedEditorTicket(projectStore.db), prior + 1);
      projectStore.checkIntegrity();
    } finally {
      projectStore.close();
    }
  });
}
