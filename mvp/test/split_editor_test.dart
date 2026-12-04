import 'dart:io';
import 'dart:ui' show AppExitResponse;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';

import 'fixtures/split_editor_case.dart';

void main() {
  for (final width in [1280.0, 390.0]) {
    testWidgets('画面幅 $width で参照表示とタブを操作する', (tester) async {
      tester.view.physicalSize = Size(width, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final temp = Directory.systemTemp.createTempSync('split-editor-');
      try {
        await checkSplitEditor(
          tester,
          temp,
          narrow: width < 740,
          resize: width == 1280,
        );
      } finally {
        temp.deleteSync(recursive: true);
      }
    });
  }

  testWidgets('初期折りたたみと下書き失敗時の切替保護', (tester) async {
    final temp = Directory.systemTemp.createTempSync('split-draft-');
    final library = await Library.start(temp);
    final store = library.store;
    final work = store.createWork('最初の作品', useTemplate: false);
    final root = store.createNode(work, null, '一階層', true);
    final inner = store.createNode(work, root, '二階層', true);
    final doc = store.createNode(work, inner, '開き直す文書', false);
    final alt = store.createNode(work, null, '別の文書', false);
    final other = store.createWork('切替先', useTemplate: false);
    final closed = store.createNode(other, null, '切替先のフォルダ', true);
    final child = store.createNode(other, closed, '切替先の子', false);
    store.setRecentDocument(work, doc);
    Finder node(String id) => find.byKey(ValueKey(('tree-node', id)));
    Finder tab(String id) => find.byKey(ValueKey(('editor-tab', id)));
    Finder arrow(String id) =>
        find.descendant(of: node(id), matching: find.byTooltip('開閉'));
    final editor = find.byType(ManuscriptField);
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    try {
      await tester.pumpWidget(NovelApp(library));
      await tester.pumpAndSettle();
      expect(node(root), findsOneWidget);
      expect(node(inner), findsNothing);
      expect(node(doc), findsNothing);
      final manuscript = tester.widget<ManuscriptField>(editor).manuscript;
      expect(manuscript.id, doc);
      await tap(arrow(root));
      expect(node(inner), findsOneWidget);
      expect(node(doc), findsNothing);
      await tap(arrow(inner));
      expect(node(doc), findsOneWidget);

      manuscript.controller.value = const TextEditingValue(
        text: 'かな',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      await tester.pump();
      await tap(node(alt));
      expect(tab(alt), findsNothing);
      expect(manuscript.composing, isTrue);
      expect(
        await tester.binding.handleRequestAppExit(),
        AppExitResponse.cancel,
      );
      manuscript.controller.clearComposing();
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .clearSnackBars();
      await tester.pumpAndSettle();

      store.db.execute(
        "CREATE TRIGGER reject_synthetic_draft BEFORE INSERT ON drafts BEGIN SELECT RAISE(ABORT,'synthetic I/O failure'); END",
      );
      manuscript.controller.text = '保持する合成下書き';
      await tester.pump();
      await tap(node(alt));
      expect(
        tester.widget<ManuscriptField>(editor).manuscript,
        same(manuscript),
      );
      expect(tab(alt), findsNothing);
      expect(manuscript.controller.text, '保持する合成下書き');
      expect(find.textContaining('下書きを書き込めません'), findsOneWidget);
      await tap(find.byTooltip('タブを閉じる · 開き直す文書'));
      expect(tab(doc), findsOneWidget);
      await tap(find.byType(DropdownButton<String>).first);
      await tap(find.text('切替先').last);
      expect(node(closed), findsNothing);
      expect(
        tester.widget<ManuscriptField>(editor).manuscript,
        same(manuscript),
      );
      expect(
        await tester.binding.handleRequestAppExit(),
        AppExitResponse.cancel,
      );
      store.db.execute('DROP TRIGGER reject_synthetic_draft');
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);

      await tap(node(alt));
      expect(tab(doc), findsOneWidget);
      expect(node(doc), findsOneWidget);
      await tap(find.byType(DropdownButton<String>).first);
      await tap(find.text('切替先').last);
      expect(node(closed), findsOneWidget);
      expect(node(child), findsNothing);
      expect(tab(doc), findsNothing);
      final saved = store.document(doc);
      expect(
        store.pendingDraft(doc, saved['rev'] as int)?['body'] ?? saved['body'],
        '保持する合成下書き',
      );
      await tap(find.byType(DropdownButton<String>).first);
      await tap(find.text('最初の作品').last);
      expect(node(root), findsOneWidget);
      // The workspace remembers the expansion after leaving this work.
      expect(node(inner), findsOneWidget);
      expect(node(doc), findsOneWidget);
      expect(tab(doc), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      temp.deleteSync(recursive: true);
    }
  });
}
