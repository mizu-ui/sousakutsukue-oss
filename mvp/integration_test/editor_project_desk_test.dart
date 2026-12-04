import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/project_exchange_fixture.dart';
import '../test/fixtures/sqlite_audit_fixture.dart';
import '../test/test_text_input.dart';
import '../tool/src/sqlite_audit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('隔離したSQLiteで実エディタを操作し、参照を開いて再起動', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final temp = await base.createTemp('editor-project-ui-');
    final input = await exchangeFolder(temp, 'input').create();
    final root = await exchangeFolder(temp, 'workspace').create();
    final seed = await seedExchange(input, configure: useEditorDates);
    final a = await provisionSyntheticEditorProject(root, seed.archive);
    final from = await rebuildSyntheticCatalog(seed.root);
    final bPackage = await buildMigratedProjectExchange(
      seed.root,
      operation: exchangeOperation,
      project: from.projects.singleWhere((item) => item.work == 'w2').project,
    );
    final b = await provisionSyntheticEditorProject(root, bPackage);
    final scope = ProjectStoreScope();
    final source = openSyntheticEditorProject(root, a.project);
    final target = openSyntheticEditorProject(root, b.project);
    scope.register(source);
    var targetAttached = false;
    source.setSetting('work', a.work);
    source.setSetting('document', 'd1');

    final field = find.byType(ManuscriptField);
    final editable = find.bySubtype<EditableText>();
    current() => tester.widget<ManuscriptField>(field).manuscript;

    Future<void> tap(String label) async {
      final item = find.text(label).last;
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '操作「$label」後の画面');
    }

    Future<void> reference(String action) async {
      await tap('参照');
      await tap(action);
    }

    Future<void> close() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }

    try {
      await tester.pumpWidget(
        NovelApp(Library.editorProject(root, scope, a.project)),
      );
      await tester.pumpAndSettle();
      expect(current().controller.text, firstBody);
      await reference('内部リンク一覧');
      expect(find.text('宛先のプロジェクトは未登録です。'), findsOneWidget);
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      scope.register(target);
      targetAttached = true;

      await showEditorKeyboard(tester, editable);
      final client =
          tester.state<EditableTextState>(editable) as DeltaTextInputClient;
      client.updateEditingValueWithDeltas(const [
        TextEditingDeltaInsertion(
          oldText: firstBody,
          textInserted: '😀',
          insertionOffset: 0,
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange.empty,
        ),
      ]);
      await tester.pump();
      expect(current().controller.text, '😀$firstBody');
      expect(source.pendingDraft('d1', 2)!['body'], '😀$firstBody');
      expect(source.document('d1')['body'], firstBody);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      expect(current().controller.text, firstBody);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pump();
      expect(current().controller.text, '😀$firstBody');

      const cat = TextSelection(baseOffset: 2, extentOffset: 3);
      current().controller.selection = cat;
      await reference('アンカーを作成');
      await tester.enterText(find.byType(TextField), '統合目印');
      await tap('確定');
      await tap('保存');
      expect(source.document('d1')['body'], '😀$firstBody');
      final head = source.document('d1')['rev'] as int;
      expect(head, greaterThan(2));
      expect(
        source.references
            .revision('d1', head)
            .where((ref) => ref.name == '統合目印')
            .single
            .range
            .start,
        2,
      );

      current().controller.selection = cat;
      await reference('リンクを開く');
      expect(current().store.project, b.project);
      expect(current().id, 'd2');
      expect(current().revealedRange?.anchor, '同じ');
      expect(target.document('d2')['rev'], 0);
      await tap('参照元 1件');
      await tap('同名 / 同名');
      expect(current().store.project, a.project);
      expect(current().id, 'd1');
      expect(current().controller.text, '😀$firstBody');

      await close();
      await exchangeFile(root, 'editor-catalog.json').delete();
      final discovered = await rebuildEditorProjectCatalog(root);
      expect(
        discovered.projects.map((p) => p.project),
        unorderedEquals([a.project, b.project]),
      );
      final reopened = ProjectStoreScope()
        ..register(openSyntheticEditorProject(root, a.project))
        ..register(openSyntheticEditorProject(root, b.project));
      await tester.pumpWidget(
        NovelApp(Library.editorProject(root, reopened, a.project)),
      );
      await tester.pumpAndSettle();
      expect(current().id, 'd1');
      expect(current().controller.text, '😀$firstBody');
      expect(
        current().references.where((item) => item.target?.project == b.project),
        hasLength(1),
      );
    } finally {
      await close();
      if (!targetAttached) target.close();
      await temp.delete(recursive: true);
    }
  });
}
