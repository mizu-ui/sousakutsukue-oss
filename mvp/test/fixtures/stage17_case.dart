import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/manuscript_reference_pane.dart';
import 'package:mvp/replacement_dialog.dart';

Future<void> checkLineNumbersAndReplacement(
  WidgetTester tester,
  Directory root, {
  required bool narrow,
  bool resize = false,
}) async {
  final library = await Library.start(root);
  final store = library.store;
  final work = store.createWork('合成の置換試験', useTemplate: false);
  final a = store.createNode(work, null, '第一章', false);
  final b = store.createNode(work, null, '第二章', false);
  final lines = ['試験文章' * 24, for (var i = 2; i <= 100; i++) '短文 $i'];
  final body = lines.join('\n');
  store.save('seed', a, 0, body);
  store.save('seed', b, 0, '短文 二章');
  store.setRecentDocument(work, a);

  final field = find.byType(ManuscriptField);
  final gutter = find.byKey(const ValueKey('manuscript-line-gutter'));
  final editable = find.descendant(
    of: field,
    matching: find.bySubtype<EditableText>(),
  );
  final dialog = find.byType(ReplacementDialog);
  final inputs = find.descendant(of: dialog, matching: find.byType(TextField));
  Finder node(String id) => find.byKey(ValueKey(('tree-node', id)));
  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  try {
    await tester.pumpWidget(NovelApp(library));
    await tester.pumpAndSettle();
    final session = tester.widget<ManuscriptField>(field).manuscript;
    final scroll = tester.widget<EditableText>(editable).scrollController!;
    final render = tester.state<EditableTextState>(editable).renderEditable;
    final tenth = lines.take(9).join('\n').length + 1;
    session.controller.selection = TextSelection.collapsed(offset: tenth);
    await tester.pump();
    expect(find.text('現在 10行目 / 全100行'), findsOneWidget);
    expect(
      tester.getRect(gutter).right,
      lessThanOrEqualTo(tester.getRect(editable).left),
    );
    final paint = tester.renderObject<RenderCustomPaint>(
      find.descendant(of: gutter, matching: find.byType(CustomPaint)).first,
    );
    final canvas = TestRecordingCanvas();
    paint.painter!.paint(canvas, paint.size);
    final labels = canvas.invocations
        .where((item) => item.invocation.memberName == #drawParagraph)
        .map((item) => item.invocation.positionalArguments[1] as Offset)
        .toList();
    expect(labels, isNotEmpty);
    expect(labels.length, lessThan(10));
    if (labels.length > 1) {
      final firstY = render
          .getLocalRectForCaret(const TextPosition(offset: 0))
          .center
          .dy;
      final tenthY = render
          .getLocalRectForCaret(TextPosition(offset: tenth))
          .center
          .dy;
      expect(labels[1].dy - labels.first.dy, closeTo(tenthY - firstY, 1));
    }
    if (resize && narrow) {
      tester.view.viewInsets = const FakeViewPadding(bottom: 400);
      try {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('現在 10行目 / 全100行'), findsOneWidget);
      } finally {
        tester.view.resetViewInsets();
      }
      await tester.pumpAndSettle();
    } else if (resize) {
      final originalSize = tester.view.physicalSize;
      final before = tester.getSize(editable);
      tester.view.physicalSize = Size(
        originalSize.width - 160,
        originalSize.height,
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(editable).width, lessThan(before.width));
      expect(find.text('現在 10行目 / 全100行'), findsOneWidget);
      tester.view.physicalSize = originalSize;
      await tester.pumpAndSettle();
    }
    scroll.jumpTo(scroll.position.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(find.text('現在 10行目 / 全100行'), findsOneWidget);

    session.controller.text = '$body\n';
    await tester.pump();
    expect(find.textContaining('全101行'), findsOneWidget);
    session.undoEdit();
    await tester.pump();
    expect(find.text('現在 10行目 / 全100行'), findsOneWidget);
    session.redoEdit();
    await tester.pump();
    expect(find.textContaining('全101行'), findsOneWidget);
    session.undoEdit();
    expect(session.save(), isTrue);
    await tester.pumpAndSettle();

    session.controller.value = session.controller.value.copyWith(
      composing: const TextRange(start: 0, end: 2),
    );
    await tester.pump();
    await tap(find.byTooltip('文字列を置換'));
    expect(dialog, findsNothing);
    expect(find.textContaining('日本語変換を確定'), findsOneWidget);
    session.controller.clearComposing();
    await tester.pumpAndSettle();

    store.db.execute('''
      CREATE TEMP TRIGGER stage17_reject_draft BEFORE INSERT ON drafts
      BEGIN SELECT RAISE(ABORT, 'synthetic draft failure'); END
    ''');
    session.controller.text = '未保存の合成追記\n$body';
    await tester.pump();
    await tap(find.byTooltip('文字列を置換'));
    await tester.enterText(inputs.at(0), '短文');
    await tap(find.text('プレビュー'));
    expect(find.text('対象の編集中の文書を保存してから操作してください。'), findsOneWidget);
    await tap(find.text('閉じる'));
    expect(session.controller.text, '未保存の合成追記\n$body');
    expect(store.document(a)['body'], body);
    store.db.execute('DROP TRIGGER stage17_reject_draft');
    session.undoEdit();
    expect(session.save(), isTrue);
    await tester.pumpAndSettle();

    if (!narrow) {
      await tap(
        find.descendant(
          of: node(b),
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await tap(find.text('参照に開く'));
      expect(gutter, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ManuscriptReferencePane),
          matching: gutter,
        ),
        findsNothing,
      );
    }

    await tap(find.byTooltip('文字列を置換'));
    await tap(find.text('プレビュー'));
    expect(find.text('検索文字列を入力してください。'), findsOneWidget);
    await tester.enterText(inputs.at(0), '短文');
    await tester.enterText(inputs.at(1), '改稿😀');
    await tap(find.text('プレビュー'));
    expect(find.textContaining('99件 / 1文書'), findsOneWidget);
    await tap(find.byType(DropdownButton<bool>));
    await tap(find.text('作品全体').last);
    await tap(find.text('プレビュー'));
    expect(find.textContaining('100件 / 2文書'), findsOneWidget);
    expect(find.textContaining('第一章 · 99件'), findsOneWidget);
    await tap(find.text('置換を確認'));
    expect(store.document(a)['body'], body);
    await tap(find.text('置換を実行'));
    expect(session.controller.text, body.replaceAll('短文', '改稿😀'));
    expect(session.dirty, isFalse);
    expect(find.text('2文書の100件を変更しました。'), findsOneWidget);
    if (!narrow) {
      final ref = tester.state<ManuscriptReferencePaneState>(
        find.byType(ManuscriptReferencePane),
      );
      expect(ref.body, '改稿😀 二章');
    }
    expect(store.document(b)['body'], '改稿😀 二章');
    expect(store.drafts(), isEmpty);

    await tap(find.byTooltip('ファイルと設定'));
    await tap(find.text('本文の履歴'));
    await tap(find.text('第1版'));
    expect(find.byType(SelectableText), findsOneWidget);
    await tap(find.text('この版を新しい版として復元'));
    expect(store.document(a)['body'], body);
    expect(session.controller.text, body);
    expect(store.document(b)['body'], '改稿😀 二章');

    if (narrow) await tap(find.byTooltip('文書一覧'));
    await tap(node(b));
    expect(find.text('現在 1行目 / 全1行'), findsOneWidget);
    await close();
    final reopened = await Library.start(root);
    await tester.pumpWidget(NovelApp(reopened));
    await tester.pumpAndSettle();
    expect(reopened.store.document(a)['body'], body);
    expect(reopened.store.document(b)['body'], '改稿😀 二章');
  } finally {
    await close();
  }
}
