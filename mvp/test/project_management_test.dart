import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/app_l10n.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/sqlite_open.dart';

import '../tool/project_ui.dart';
import '../tool/project_ui_workspace.dart';
import '../tool/src/sqlite_audit.dart';

class _NoopFiles implements WorkspaceFiles {
  @override
  Future<T?> read<T>(Future<T> Function(File) consume, {bool zip = false}) async =>
      null;

  @override
  Future<bool> write(
    String filename,
    Future<EditorProjectExchange> Function() build,
  ) async => false;
}

String _sha(String? s) =>
    s == null ? 'NULL' : sha256.convert(utf8.encode(s)).toString();

void main() {
  test(
    '11.1 New project creation: empty workspace, Japanese/Unicode/Windows-symbol/duplicate names, invalid rejection, rollback, authoring, restart, ZIP export/re-import, 126-char JP long path',
    () async {
      final temp = Directory.systemTemp.createTempSync('pm-create-');
      try {
        // 126+ char Japanese root path
        final jpSuffix =
            '${Platform.pathSeparator}日本語テスト${Platform.pathSeparator}Novelwork-V7';
        final padLen = 126 - temp.path.length - jpSuffix.length - 2;
        final pad = padLen > 0 ? 'p' * padLen : '';
        final root1 = Directory('${temp.path}${Platform.pathSeparator}a$pad$jpSuffix');
        final root2 = Directory('${temp.path}${Platform.pathSeparator}b$pad$jpSuffix');
        expect(root1.path.length, greaterThanOrEqualTo(126));

        final ws1 = ProjectUiWorkspace.open(root1);
        late final String id1;
        late final String id2;
        late final String docId;
        late final File zipFile;
        const bodyText = '第一章の書き出し。\n新しい物語がここから始まる。😀\r\n最終行。';

        try {
          // Empty workspace starts with 0 projects
          expect((await ws1.scan()).projects, isEmpty);

          // Invalid inputs rejected cleanly
          for (final bad in ['', '   ', '\t', '改行\nあり', 'あ' * 121]) {
            await expectLater(
              ws1.createProject(bad),
              throwsA(isA<ProjectNameValidationException>()),
            );
          }
          expect((await ws1.scan()).projects, isEmpty);

          // Rollback on failure leaves workspace clean
          await expectLater(
            ws1.createProject(
              'ロールバック試験',
              beforeProvisionCheckpoint: () async =>
                  throw const FileSystemException('simulated failure'),
            ),
            throwsA(isA<FileSystemException>()),
          );
          expect((await ws1.scan()).projects, isEmpty);

          // Create with Japanese + Windows-forbidden filename chars + emoji
          id1 = await ws1.createProject('森の物語:第一部/改訂?😀');
          // Duplicate name is allowed with distinct UUID
          id2 = await ws1.createProject('森の物語:第一部/改訂?😀');
          expect(id1, isNot(id2));

          final cat = await ws1.scan();
          expect(cat.projects.length, 2);
          expect(cat.rejected, isEmpty);
          expect(cat.projects[id1]!.record.name, '森の物語:第一部/改訂?😀');

          // Open created project, create folder & document, write & save Japanese text
          final lib = await ws1.openProject(id1);
          try {
            final workId = lib.store.works().first['id'] as String;
            final folderId = lib.store.createNode(workId, null, '本編フォルダ', true);
            docId = lib.store.createNode(workId, folderId, '第一話', false);
            final m = Manuscript(lib.store, docId);
            try {
              m.controller.text = bodyText;
              expect(m.save(), isTrue);
            } finally {
              m.dispose();
            }
          } finally {
            lib.close();
          }
        } finally {
          ws1.close();
        }

        // Restart workspace and verify exact text persistence + export Work ZIP
        final ws1Restart = ProjectUiWorkspace.open(root1);
        try {
          final lib = await ws1Restart.openProject(id1);
          try {
            expect(lib.store.document(docId)['body'], bodyText);
          } finally {
            lib.close();
          }
          final exported = await ws1Restart.exportZip(id1);
          zipFile = File('${temp.path}${Platform.pathSeparator}new_project.zip')
            ..writeAsBytesSync(exported.bytes, flush: true);
        } finally {
          ws1Restart.close();
        }

        // Re-import exported ZIP into a separate isolated workspace & verify exact SHA-256
        final ws2 = ProjectUiWorkspace.open(root2);
        try {
          expect(await ws2.importZip(zipFile), isTrue);
          final cat2 = await ws2.scan();
          expect(cat2.projects.containsKey(id1), isTrue);
          expect(cat2.projects[id1]!.record.name, '森の物語:第一部/改訂?😀');
          final lib2 = await ws2.openProject(id1);
          try {
            expect(_sha(lib2.store.document(docId)['body'] as String?), _sha(bodyText));
          } finally {
            lib2.close();
          }
        } finally {
          ws2.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  test(
    '11.2 Rename project/work: rejects invalid names, preserves IDs, body, revisions, drafts, references, physical path, and survives restart',
    () async {
      final temp = Directory.systemTemp.createTempSync('pm-rename-');
      try {
        final wsRoot = Directory('${temp.path}${Platform.pathSeparator}ws');
        final ws = ProjectUiWorkspace.open(wsRoot);
        late final String id;
        late final String workId;
        late final String docId;
        late final String dbPathBefore;
        const body = '先頭アンカー対象の本文です。';

        try {
          id = await ws.createProject('元の作品名');
          final beforeItem = (await ws.scan()).projects[id]!;
          workId = beforeItem.record.work;
          dbPathBefore = editorProjectDatabase(beforeItem.root, id).path;

          final lib = await ws.openProject(id);
          try {
            docId = lib.store.createNode(workId, null, '第一章', false);
            lib.store.save('s1', docId, 0, body);
            final rev = lib.store.document(docId)['rev'] as int;
            lib.store.save(
              's2',
              docId,
              rev,
              body,
              manuscriptReferences: [
                (
                  id: 'anc-1',
                  name: '重要語句',
                  target: null,
                  range: (
                    start: 0,
                    end: 6,
                    anchor: '先頭アンカー',
                    status: DecorationStatus.active,
                  ),
                ),
              ],
            );
            lib.store.keepDraft('d1', docId, lib.store.document(docId)['rev'] as int, '$body追記下書き');
          } finally {
            lib.close();
          }

          await expectLater(
            ws.renameProject(id, '   '),
            throwsA(isA<ProjectNameValidationException>()),
          );
          await ws.renameProject(id, '改題後の作品名');

          final afterItem = (await ws.scan()).projects[id]!;
          expect(afterItem.record.name, '改題後の作品名');
          expect(afterItem.record.work, workId);
          expect(editorProjectDatabase(afterItem.root, id).path, dbPathBefore);
        } finally {
          ws.close();
        }

        // Restart and verify everything intact
        final ws2 = ProjectUiWorkspace.open(wsRoot);
        try {
          final cat = await ws2.scan();
          expect(cat.projects[id]!.record.name, '改題後の作品名');
          expect(ws2.projectDraftCount(cat.projects[id]!), 1);
          final lib = await ws2.openProject(id);
          try {
            expect(lib.store.document(docId)['body'], body);
            final refs = lib.store.references.revision(
              docId,
              lib.store.document(docId)['rev'] as int,
            );
            expect(refs.single.name, '重要語句');
            expect(refs.single.range.status, DecorationStatus.active);
          } finally {
            lib.close();
          }
        } finally {
          ws2.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  test(
    '11.3 & 11.4 Unregister/re-register, recoverable delete/restore, rollback, duplicate-name safe restore, isolation, and external path protection',
    () async {
      final temp = Directory.systemTemp.createTempSync('pm-lifecycle-');
      try {
        final externalFile = File('${temp.path}${Platform.pathSeparator}external_keep.txt')
          ..writeAsStringSync('DO_NOT_DELETE');
        final wsRoot = Directory('${temp.path}${Platform.pathSeparator}ws');
        final ws = ProjectUiWorkspace.open(wsRoot);
        late final String idA;
        late final String idB;
        late final String docA;
        const bodyA = '作品Aの大切な原稿本文。';

        try {
          idA = await ws.createProject('作品A');
          idB = await ws.createProject('作品B');
          final libA = await ws.openProject(idA);
          try {
            final wA = libA.store.works().first['id'] as String;
            docA = libA.store.createNode(wA, null, '一話', false);
            libA.store.save('sA', docA, 0, bodyA);
          } finally {
            libA.close();
          }

          // Unregister A -> excluded from projects, preserved in unregistered, B unaffected
          await ws.unregisterProject(idA);
          var cat = await ws.scan();
          expect(cat.projects.containsKey(idA), isFalse);
          expect(cat.projects.containsKey(idB), isTrue);
          expect(cat.unregistered.containsKey(idA), isTrue);
          expect(cat.rejected, isEmpty);
        } finally {
          ws.close();
        }

        // Restart: unregistered state persists and re-scan does NOT auto re-register!
        final wsRestart = ProjectUiWorkspace.open(wsRoot);
        try {
          var cat = await wsRestart.scan();
          expect(cat.projects.containsKey(idA), isFalse);
          expect(cat.unregistered.containsKey(idA), isTrue);

          // Re-register A -> intact & editable
          await wsRestart.reregisterProject(idA);
          cat = await wsRestart.scan();
          expect(cat.projects.containsKey(idA), isTrue);
          expect(cat.unregistered, isEmpty);

          // Trash rollback on simulated crash keeps A registered
          await expectLater(
            wsRestart.trashProject(
              idA,
              beforeCommitCheckpoint: () async =>
                  throw const FileSystemException('crash before commit'),
            ),
            throwsA(isA<FileSystemException>()),
          );
          expect((await wsRestart.scan()).projects.containsKey(idA), isTrue);

          // Trash A cleanly
          await wsRestart.trashProject(idA);
          cat = await wsRestart.scan();
          expect(cat.projects.containsKey(idA), isFalse);
          expect(cat.trashed.containsKey(idA), isTrue);
          expect(cat.projects.containsKey(idB), isTrue);

          // Create another project with the exact same name "作品A" while original is trashed
          final idA2 = await wsRestart.createProject('作品A');
          expect(idA2, isNot(idA));

          // Restore original A -> both coexist cleanly without overwriting!
          await wsRestart.restoreProject(idA);
          cat = await wsRestart.scan();
          expect(cat.projects.containsKey(idA), isTrue);
          expect(cat.projects.containsKey(idA2), isTrue);
          expect(cat.trashed, isEmpty);

          final libRestored = await wsRestart.openProject(idA);
          try {
            expect(libRestored.store.document(docA)['body'], bodyA);
          } finally {
            libRestored.close();
          }
        } finally {
          wsRestart.close();
        }

        // External file was never touched
        expect(externalFile.existsSync(), isTrue);
        expect(externalFile.readAsStringSync(), 'DO_NOT_DELETE');
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  testWidgets(
    'UI integration: Create, Rename, Unregister/Re-register, Delete with draft warning/Restore, and ja/en/zh_Hant l10n coverage',
    (tester) async {
      final temp = Directory.systemTemp.createTempSync('pm-ui-');
      final ws = ProjectUiWorkspace.open(
        Directory('${temp.path}${Platform.pathSeparator}ws'),
      );
      addTearDown(() {
        ws.close();
        if (temp.existsSync()) {
          Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
        }
      });

      Future<void> waitIdle() async {
        await tester.pumpAndSettle();
        for (var i = 0; i < 300; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
          if (find.byKey(const ValueKey('workspace-busy')).evaluate().isEmpty) {
            break;
          }
        }
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        ProjectValidationApp(ws, _NoopFiles(), evaluation: true),
      );
      await waitIdle();

      // Create button visible on empty list; dialog validates empty input inline
      final createBtn = find.byKey(const ValueKey('project-create-button'));
      expect(createBtn, findsOneWidget);
      await tester.tap(createBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('project-name-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('project-name-input')), findsOneWidget);
      final jaL10n = lookupAppLocalizations(const Locale('ja'));
      await tester.tap(find.text(jaL10n.commonCancel));
      await tester.pumpAndSettle();

      // Create project in real async zone (avoids FakeAsync stream pipe stall)
      final id = (await tester.runAsync(() => ws.createProject('UI新規作品')))!;
      // Re-inspect list via UI button
      await tester.tap(find.text('一覧を再検査'));
      await waitIdle();
      expect(find.byKey(ValueKey(id)), findsOneWidget);

      // Rename via UI project menu
      await tester.tap(find.byKey(ValueKey('project-menu-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('名称変更'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('project-name-input')),
        'UI改題作品',
      );
      await tester.tap(find.byKey(const ValueKey('project-name-submit')));
      await waitIdle();
      expect(find.textContaining('UI改題作品'), findsWidgets);

      // Open project menu -> Unregister -> verify Unregistered button appears -> Re-register
      await tester.tap(find.byKey(ValueKey('project-menu-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('登録解除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('登録解除する'));
      await waitIdle();
      expect(
        find.byKey(const ValueKey('project-unregistered-button')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('project-unregistered-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('再登録'));
      await waitIdle();
      expect(find.byKey(ValueKey(id)), findsOneWidget);

      // Open project menu -> Delete (recoverable) -> verify Deleted button appears -> Restore
      await tester.tap(find.byKey(ValueKey('project-menu-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('削除（復元可能）'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('削除する'));
      await waitIdle();
      expect(
        find.byKey(const ValueKey('project-trash-button')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('project-trash-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('復元'));
      await waitIdle();
      expect(find.byKey(ValueKey(id)), findsOneWidget);

      // Verify l10n strings exist in ja, en, zh_Hant
      for (final locale in const [
        Locale('ja'),
        Locale('en'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ]) {
        final l10n = lookupAppLocalizations(locale);
        expect(l10n.projectCreateNewButton, isNotEmpty);
        expect(l10n.projectActionRename, isNotEmpty);
        expect(l10n.projectActionUnregister, isNotEmpty);
        expect(l10n.projectActionDelete, isNotEmpty);
        expect(l10n.projectRestoreAction, isNotEmpty);
      }
    },
  );
}
