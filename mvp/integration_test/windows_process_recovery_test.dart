import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store.dart';
import 'package:mvp/workspace_preferences.dart';

import '../tool/project_ui_workspace.dart';

const _saved = '合成本文・確定済み《《原文》》\r\n😀';
const _draft = '下書き保存済み\n$_saved';
const _marker = '.novel-stage16-crash';

String _digest(String text) => sha256.convert(utf8.encode(text)).toString();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final pass = Platform.environment['NOVEL_NATIVE_CRASH_PHASE'];
  testWidgets('Windows強制終了から作品DBと編集画面を復旧する', (tester) async {
    final evidence = File(Platform.environment['NOVEL_NATIVE_CRASH_MARKER']!);
    final tempRoot = Directory.systemTemp.resolveSymbolicLinksSync();
    final Directory root;
    final String token;
    final String project;
    if (pass == 'prepare') {
      root = Directory(tempRoot).createTempSync('novel-stage16-crash-');
      token = newId();
      File.fromUri(root.uri.resolve(_marker))
          .writeAsStringSync(token, flush: true);
      final seed = File.fromUri(root.uri.resolve('seed.sqlite'));
      final store = Store.open(seed.path, create: true);
      try {
        store.db.execute('PRAGMA journal_mode=DELETE');
        final work = store.createWork('合成の復旧作品', useTemplate: false);
        final doc = store.createNode(work, null, '試験文書', false);
        final other = store.createNode(work, null, '参照用の試験文書', false);
        store.save('seed', doc, 0, '初期本文');
        store.save('seed', other, 0, '合成資料');
      } finally {
        store.close();
      }
      final workspace = ProjectUiWorkspace.open(
        Directory.fromUri(root.uri.resolve('isolated/')),
      );
      try {
        await workspace.migrate(await workspace.preview(seed));
        project = (await workspace.scan()).projects.keys.single;
      } finally {
        workspace.close();
      }
    } else {
      expect(pass, 'verify');
      final marker =
          jsonDecode(evidence.readAsStringSync()) as Map<String, dynamic>;
      root = Directory(marker['root'] as String);
      token = marker['token'] as String;
      project = marker['project'] as String;
      final resolved = Directory(root.resolveSymbolicLinksSync());
      expect(resolved.parent.path.toLowerCase(), tempRoot.toLowerCase());
      expect(
        resolved.uri.pathSegments.where((part) => part.isNotEmpty).last,
        startsWith('novel-stage16-crash-'),
      );
      expect(
        File.fromUri(resolved.uri.resolve(_marker)).readAsStringSync(),
        token,
      );
    }

    final workspace = ProjectUiWorkspace.open(
      Directory.fromUri(root.uri.resolve('isolated/')),
    );
    try {
      final library = await workspace.openProject(project);
      await tester.pumpWidget(NovelApp(library));
      await tester.pumpAndSettle();
      if (pass == 'prepare') {
        await tester.tap(find.widgetWithText(ListTile, '参照用の試験文書'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('toggle-reference')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, '試験文書'));
        await tester.pumpAndSettle();
      }
      final manuscript = tester
          .widget<ManuscriptField>(find.byType(ManuscriptField))
          .manuscript;
      if (pass == 'prepare') {
        manuscript.controller.text = _saved;
        manuscript.setReference(
          name: '合成アンカー',
          selection: const TextRange(start: 0, end: 2),
        );
        final anchorId = manuscript.references.single.id;
        manuscript.setReference(
          target: (document: manuscript.id, anchor: anchorId, project: project),
          selection: const TextRange(start: 2, end: 4),
        );
        expect(manuscript.save(), isTrue);
        const insertion = '下書き保存済み\n';
        const next = TextEditingValue(
          text: _draft,
          selection: TextSelection.collapsed(offset: 8),
        );
        manuscript.applyTrackedInput(next, [
          (
            operation: (start: 0, end: 0, inserted: insertion),
            composingBefore: TextRange.empty,
          ),
        ], () => manuscript.controller.value = next);
        expect(manuscript.keep(), isTrue);
        // Every accepted text change attempts to persist a draft synchronously.
        // Make this final change genuinely memory-only on this connection.
        library.store.db.execute(
          "CREATE TEMP TRIGGER stage16_block_draft BEFORE INSERT ON drafts "
          "BEGIN SELECT RAISE(ABORT, 'synthetic unavailable write'); END",
        );
        manuscript.controller.text = '$_draft\nメモリ上のみ';
        manuscript.controller.selection = const TextSelection.collapsed(
          offset: 8,
        );
        await tester.pump(const Duration(milliseconds: 550));
        final workId = library.store.node(manuscript.id)!['work'] as String;
        final desk = WorkspacePreferences(
          library.directory,
          library.filename,
          workId,
        );
        expect(desk.read()!.editors, hasLength(2));
        expect(desk.read()!.activeEditor, manuscript.id);
        // A partially written staging file must never be treated as the published snapshot.
        final abandoned = library.directory.createTempSync('.desk-');
        File.fromUri(abandoned.uri.resolve('state'))
            .writeAsStringSync('{"version":1,', flush: true);
        // Publish the child PID only after the durable save and draft checks.
        expect(manuscript.dirty, isTrue);
        expect(manuscript.failed, isTrue);
        expect(
          _digest(
            library.store.pendingDraft(manuscript.id, 2)!['body'] as String,
          ),
          _digest(_draft),
        );
        final checkpoint = File('${evidence.path}.pending');
        checkpoint.writeAsStringSync(
          jsonEncode({
            'pid': pid,
            'root': root.path,
            'token': token,
            'project': project,
          }),
          flush: true,
        );
        checkpoint.renameSync(evidence.path);
        sleep(const Duration(seconds: 40));
        fail('The dedicated test process was not stopped');
      } else {
        final store = library.store;
        final head = store.document(manuscript.id);
        store.checkIntegrity();
        expect(head['rev'], 2);
        expect(_digest(head['body'] as String), _digest(_saved));
        expect(_digest(manuscript.controller.text), _digest(_draft));
        expect(manuscript.controller.selection.extentOffset, 8);
        expect(find.byTooltip('タブを閉じる · 参照用の試験文書'), findsOneWidget);
        expect(find.text('参照（読み取り専用） · 参照用の試験文書'), findsOneWidget);
        expect(manuscript.references, hasLength(2));
        final anchor = manuscript.references.singleWhere(
          (ref) => ref.target == null,
        );
        expect(
          manuscript.references
              .singleWhere((ref) => ref.target != null)
              .target!
              .anchor,
          anchor.id,
        );
        expect(manuscript.save(), isTrue);
        expect(store.document(manuscript.id)['rev'], 3);
        expect(
          _digest(store.document(manuscript.id)['body'] as String),
          _digest(_draft),
        );
        expect(store.pendingDraft(manuscript.id, 3), isNull);
        store.checkIntegrity();
      }
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      workspace.close();
      await root.delete(recursive: true);
    }
  }, skip: pass == null);
}
