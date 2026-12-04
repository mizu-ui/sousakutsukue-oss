import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/manuscript_reference_pane.dart';
import 'package:mvp/manuscript_viewport.dart';

Future<void> checkSplitEditor(
  WidgetTester tester,
  Directory temp, {
  required bool narrow,
  bool resize = false,
}) async {
  final library = await Library.start(temp);
  final store = library.store;
  final work = store.createWork('合成作品', useTemplate: false);
  final first = store.createNode(work, null, '第一章', false);
  final second = store.createNode(work, null, '第二章', false);
  final third = store.createNode(work, null, '第三章', false);
  store.createWork('別の合成作品', useTemplate: false);
  final body = List.generate(100, (i) => '架空の冒頭と末尾 ${i + 1}').join('\n');
  store.save('seed', first, 0, body);
  store.save('seed', second, 0, '設定資料\n$body');
  store.save('seed', third, 0, '登場人物\n$body');
  store.setRecentDocument(work, first);

  final writing = find.byType(ManuscriptField);
  final reference = find.byType(ManuscriptReferencePane);
  final writingField = find.descendant(
    of: writing,
    matching: find.bySubtype<EditableText>(),
  );
  final toggle = find.byKey(const ValueKey('toggle-reference'));
  final original = () => tester.widget<ManuscriptField>(writing).manuscript;
  Finder tree(String id) => find.byKey(ValueKey(('tree-node', id)));
  Finder tab(String id) => find.byKey(ValueKey(('editor-tab', id)));
  Finder refTab(String id) => find.byKey(ValueKey(('reference-tab', id)));
  Finder closeRef(String name) => find.byTooltip('参照タブを閉じる · $name');
  ManuscriptReferencePaneState refPane() =>
      tester.state<ManuscriptReferencePaneState>(reference);
  ScrollController scroll(Finder field) => field == reference
      ? refPane().scrollController
      : tester.widget<EditableText>(field).scrollController!;

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> documentMenu(String id, String action) async {
    if (narrow && tree(id).evaluate().isEmpty) {
      await tap(find.byTooltip('文書一覧'));
    }
    await tap(
      find.descendant(
        of: tree(id),
        matching: find.byType(PopupMenuButton<String>),
      ),
    );
    await tap(find.text(action));
  }

  Future<void> openReference(String id) => documentMenu(id, '参照に開く');

  try {
    await tester.pumpWidget(NovelApp(library));
    await tester.pumpAndSettle();
    final manuscript = original();
    await tap(toggle);
    expect(reference, findsOneWidget);
    expect(
      find.descendant(of: reference, matching: find.bySubtype<EditableText>()),
      findsNothing,
    );
    if (narrow) {
      expect(writing, findsNothing);
      expect(find.byKey(const ValueKey('editor-divider')), findsNothing);
      expect(find.byTooltip('執筆に戻る'), findsOneWidget);
      await openReference(second);
      await openReference(third);
      expect(refTab(first), findsOneWidget);
      expect(refTab(second), findsOneWidget);
      expect(refTab(third), findsOneWidget);
      await tap(refTab(first));
      expect(refPane().body, body);
      await tap(toggle);
      expect(find.byTooltip('参照を表示'), findsOneWidget);
      expect(original(), same(manuscript));
      await tap(find.byTooltip('文書一覧'));
      await tap(tree(second));
      await tap(tab(first));
      expect(original(), same(manuscript));
      await tap(toggle);
      expect(refPane().body, body);
      expect(tester.takeException(), isNull);
      return;
    }
    expect(find.text('編集'), findsOneWidget);
    expect(find.byKey(const ValueKey(('pane-heading', '参照'))), findsOneWidget);
    expect(
      tester.getRect(writing).right,
      lessThan(tester.getRect(reference).left),
    );
    expect(find.byType(ManuscriptViewport), findsNWidgets(2));
    expect(find.byType(RawScrollbar), findsNWidgets(2));
    for (final (pane, content) in [
      (
        writing,
        find.descendant(of: writing, matching: find.bySubtype<EditableText>()),
      ),
      (
        reference,
        find.descendant(of: reference, matching: find.byType(ListView)),
      ),
    ]) {
      final bar = find.descendant(
        of: pane,
        matching: find.byType(RawScrollbar),
      );
      expect(tester.getSize(bar).width, 24);
      expect(
        tester.getRect(content).right,
        lessThanOrEqualTo(tester.getRect(bar).left),
      );
    }
    final divider = find.byKey(const ValueKey('editor-divider'));
    expect(divider, findsOneWidget);
    final before = tester.getCenter(divider).dx;
    await tester.drag(divider, const Offset(50, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(divider).dx, greaterThan(before));
    await tester.drag(divider, const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(reference).width, closeTo(300, .01));
    await tester.drag(divider, const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('writing-pane'))).width,
      closeTo(300, .01),
    );
    await tester.drag(divider, const Offset(240, 0));
    await tester.pumpAndSettle();

    final readingScroll = scroll(reference);
    final writingScroll = scroll(writingField);
    expect(readingScroll, isNot(same(writingScroll)));
    readingScroll.jumpTo(130);
    await tester.pump();
    expect(writingScroll.offset, 0);
    writingScroll.jumpTo(writingScroll.position.maxScrollExtent);
    await tester.pump();
    expect(readingScroll.offset, 130);
    final writingOffset = writingScroll.offset;
    final ref = refPane();
    expect(ref.notationController, isNot(same(manuscript.controller)));
    ref.setSelection(TextSelection(baseOffset: 0, extentOffset: body.length));
    await tester.pump();
    Map<Object?, Object?>? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData')
          clipboard = call.arguments as Map;
        return null;
      },
    );
    try {
      await ref.copySelection();
      await tester.pump();
      expect(clipboard?['text'], body);
      expect(ref.body, body);
      expect(manuscript.controller.text, body);
    } finally {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    }
    expect(writingScroll.offset, writingOffset);

    await tap(tree(second));
    expect(original().id, second);
    expect(scroll(reference), same(readingScroll));
    expect(readingScroll.offset, 130);
    await tap(tab(first));
    expect(original(), same(manuscript));
    expect(scroll(writingField).offset, writingOffset);
    expect(readingScroll.offset, 130);
    expect(find.byKey(ValueKey(('editor-tab', first))), findsOneWidget);

    final savedSelection = ref.selection;
    await openReference(second);
    const secondSelection = TextSelection(baseOffset: 6, extentOffset: 13);
    scroll(reference).jumpTo(240);
    refPane().setSelection(secondSelection);
    await tester.pump();
    await openReference(third);
    expect(refPane().body, startsWith('登場人物'));
    await openReference(second);
    expect(refTab(first), findsOneWidget);
    expect(refTab(second), findsOneWidget);
    expect(refTab(third), findsOneWidget);
    expect(reference, findsOneWidget);
    expect(scroll(reference).offset, 240);
    expect(refPane().selection, secondSelection);
    expect(store.document(third)['rev'], 1);
    expect(store.pendingDraft(third, 1), isNull);
    expect(tab(third), findsNothing);
    await tap(refTab(first));
    expect(refPane().selection, savedSelection);
    expect(scroll(reference).offset, 130);

    final changed = '$body\n架空の追記';
    manuscript.controller.value = TextEditingValue(
      text: changed,
      selection: const TextSelection.collapsed(offset: 4),
    );
    final editValue = manuscript.controller.value;
    await tester.pump(const Duration(milliseconds: 50));
    expect(refPane().body, body);
    // Switch while the update is queued; only this document may receive it.
    await tap(refTab(second));
    await tester.pump(const Duration(milliseconds: 400));
    expect(refPane().body, '設定資料\n$body');
    expect(original(), same(manuscript));
    expect(manuscript.controller.value, editValue);
    expect(manuscript.canUndo, isTrue);
    expect(scroll(writingField).offset, writingOffset);
    await tap(refTab(first));
    expect(refPane().body, changed);
    expect(scroll(reference).offset, 130);

    if (resize) {
      tester.view.physicalSize = const Size(390, 740);
      await tester.pumpAndSettle();
      expect(writing, findsNothing);
      expect(divider, findsNothing);
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(1280, 740);
      await tester.pumpAndSettle();
      expect(divider, findsOneWidget);
      expect(original(), same(manuscript));
    }

    manuscript.undoEdit();
    expect(manuscript.controller.text, body);
    await tester.pump(const Duration(milliseconds: 400));
    expect(refPane().body, body);
    manuscript.redoEdit();
    expect(manuscript.controller.text, changed);
    await tester.pump(const Duration(milliseconds: 150));
    expect(refPane().body, body);
    await tester.pump(const Duration(milliseconds: 250));
    expect(refPane().body, changed);
    expect(manuscript.save(), isTrue);
    expect(manuscript.save(), isTrue);
    expect(store.document(first)['rev'], 2);
    expect(store.document(first)['body'], changed);

    final more = '$changed\n合成の下書き';
    manuscript.controller.text = more;
    await tester.pump();
    await tap(find.byTooltip('タブを閉じる · 第一章'));
    expect(tab(first), findsNothing);
    expect(store.pendingDraft(first, 2)?['body'], more);
    expect(refPane().body, more);
    await tap(tree(first));
    expect(original().controller.text, more);

    // Close while a refresh is waiting, then delete the next active reference.
    original().controller.text = '$more\n保留中の追記';
    await tester.pump(const Duration(milliseconds: 50));
    await tap(closeRef('第一章'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(refPane().body, '設定資料\n$body');
    await documentMenu(second, 'ごみ箱へ');
    expect(refTab(second), findsNothing);
    expect(refPane().body, '登場人物\n$body');
    await tap(closeRef('第三章'));
    expect(reference, findsNothing);
    expect(divider, findsNothing);
    expect(original().controller.text, '$more\n保留中の追記');

    await openReference(third);
    await tap(find.byType(DropdownButton<String>).first);
    await tap(find.text('別の合成作品').last);
    expect(refTab(third), findsNothing);
    expect(reference, findsNothing);
    expect(tester.takeException(), isNull);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }
}
