import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store.dart';
import 'package:mvp/work_api.dart';
import 'package:mvp/work_cli.dart';
import 'package:sqlite3/sqlite3.dart';

Future<({int exitCode, Map<String, Object?> json})> _cli(
  List<String> args,
) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await runWorkCli(args, out: out, err: err);
  expect(err.toString(), isEmpty);
  return (exitCode: code, json: jsonDecode(out.toString()) as Map<String, Object?>);
}

void main() {
  testWidgets('GUI and CLI coexist safely over live WAL database', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('st22-gui-coexist-');
    final library = await Library.start(root);
    final dbPath = library.at(library.filename).path;
    final store = library.store;
    final workId = store.createWork('同時利用検証作品', useTemplate: false);
    final docId = store.createNode(workId, null, '第一章', false);
    store.save('seed', docId, 0, '保存済みの初稿本文。');
    store.setRecentDocument(workId, docId);

    try {
      await tester.pumpWidget(NovelApp(library));
      await tester.pumpAndSettle();

      final field = tester.widget<ManuscriptField>(find.byType(ManuscriptField));
      final manuscript = field.manuscript;
      expect(manuscript.controller.text, '保存済みの初稿本文。');

      // 1. CLI reads committed body while GUI is open on the same WAL DB.
      final r1 = await _cli([
        'read_document',
        '--target',
        dbPath,
        '--work',
        workId,
        '--doc',
        docId,
        '--full',
      ]);
      expect(r1.exitCode, 0);
      final m1 = r1.json['result'] as Map;
      expect(m1['body'], '保存済みの初稿本文。');
      expect(m1['source_kind'], 'committed_revision');
      expect(m1['gui_unsaved_state'], 'unknown');

      // 2a. During IME composition, GUI refuses commit save() and committed
      // body stays at rev 1, while CLI distinguishes committed vs persisted_draft
      // and always reports gui_unsaved_state=unknown.
      manuscript.controller.value = const TextEditingValue(
        text: '保存済みの初稿本文。かな',
        selection: TextSelection.collapsed(offset: 12),
        composing: TextRange(start: 10, end: 12),
      );
      await tester.pump();
      expect(manuscript.save(), isFalse);
      final rCommitted = await _cli([
        'read_document',
        '--target',
        dbPath,
        '--work',
        workId,
        '--doc',
        docId,
        '--source',
        'committed',
        '--full',
      ]);
      expect(rCommitted.exitCode, 0);
      final mCommitted = rCommitted.json['result'] as Map;
      expect(mCommitted['body'], '保存済みの初稿本文。');
      expect(mCommitted['source_kind'], 'committed_revision');
      expect(mCommitted['save_state'], 'committed_with_persisted_draft');
      expect(mCommitted['gui_unsaved_state'], 'unknown');

      // 2b. Once GUI commits an edit to SQLite draft, CLI observes persisted_draft.
      manuscript.controller.value = const TextEditingValue(
        text: 'GUIメモリから下書き書込み済み。',
        selection: TextSelection.collapsed(offset: 17),
      );
      await tester.pump();
      final r2 = await _cli([
        'read_document',
        '--target',
        dbPath,
        '--work',
        workId,
        '--doc',
        docId,
        '--full',
      ]);
      expect(r2.exitCode, 0);
      final m2 = r2.json['result'] as Map;
      expect(m2['body'], 'GUIメモリから下書き書込み済み。');
      expect(m2['source_kind'], 'persisted_draft');
      expect(m2['gui_unsaved_state'], 'unknown');

      // 3. GUI save succeeds without interference and CLI observes the new revision.
      expect(manuscript.save(), isTrue);
      await tester.pumpAndSettle();
      final r3 = await _cli([
        'read_document',
        '--target',
        dbPath,
        '--work',
        workId,
        '--doc',
        docId,
        '--full',
      ]);
      expect(r3.exitCode, 0);
      final m3 = r3.json['result'] as Map;
      expect(m3['body'], 'GUIメモリから下書き書込み済み。');
      expect(m3['source_kind'], 'committed_revision');
      expect(m3['committed_revision'], 2);

      // 4. GUI continues editing & saving normally after CLI reads.
      manuscript.controller.text = 'CLI終了後の継続執筆と保存。';
      await tester.pump();
      expect(manuscript.save(), isTrue);
      await tester.pumpAndSettle();
      expect(store.document(docId)['body'], 'CLI終了後の継続執筆と保存。');

      // 5. True exclusive lock on a separate DB causes CLI to fail safely with STORAGE_CONFLICT (22).
      final lockDbPath = File.fromUri(root.uri.resolve('locked.db')).path;
      final lockStore = Store.open(lockDbPath, create: true);
      lockStore.createWork('ロック試験作品', useTemplate: false);
      lockStore.db.execute('PRAGMA journal_mode=DELETE');
      lockStore.close();
      final locker = sqlite3.open(lockDbPath);
      try {
        locker.execute('BEGIN EXCLUSIVE');
        final conflict = await _cli([
          'list_works',
          '--target',
          lockDbPath,
        ]);
        expect(conflict.exitCode, WorkApiErrorCode.storageConflict.exitCode);
        expect((conflict.json['error'] as Map)['code'], 'STORAGE_CONFLICT');
      } finally {
        if (!locker.autocommit) locker.execute('ROLLBACK');
        locker.close();
      }
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      library.close();
      root.deleteSync(recursive: true);
    }
  });
}
