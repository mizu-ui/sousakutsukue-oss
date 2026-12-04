import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/manuscript_reference_pane.dart';
import 'package:mvp/workspace_preferences.dart';

class _DeskTest {
  _DeskTest(this.tester);
  final WidgetTester tester;
  final writing = find.byType(ManuscriptField);
  final reference = find.byType(ManuscriptReferencePane);
  final toggle = find.byKey(const ValueKey('toggle-reference'));
  Finder textIn(Finder pane) =>
      find.descendant(of: pane, matching: find.bySubtype<EditableText>());
  Finder editorTab(String id) => find.byKey(ValueKey(('editor-tab', id)));
  Finder refTab(String id) => find.byKey(ValueKey(('reference-tab', id)));
  Finder treeNode(String id) => find.byKey(ValueKey(('tree-node', id)));
  ManuscriptField get field => tester.widget<ManuscriptField>(writing);
  ScrollController scroll(Finder pane) => pane == reference
      ? tester.state<ManuscriptReferencePaneState>(reference).scrollController
      : tester.widget<EditableText>(textIn(pane)).scrollController!;

  Future<void> tap(Finder item) async {
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  Future<void> chord(
    LogicalKeyboardKey key, {
    bool control = false,
    bool shift = false,
  }) async {
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }
}

Future<void> checkSearchDesk(
  WidgetTester tester,
  Directory root, {
  required bool narrow,
  bool simulateKeyboard = false,
}) async {
  final ui = _DeskTest(tester);
  final library = await Library.start(root);
  final store = library.store;
  final work = store.createWork('合成作品', useTemplate: false);
  final left = store.createNode(work, null, '執筆章', false);
  final right = store.createNode(work, null, '参照章', false);
  const marker = '探し語';
  const phrase = '😀猫《ねこ》';
  final lines = List.filled(68, '合成の行').join('\n');
  final original = '$phrase\n$lines\n$phrase\n《《語》》\n$phrase';
  final rightBody = '$lines\n$marker';
  store.save('seed', left, 0, original);
  store.save('seed', right, 0, rightBody);
  store.setRecentDocument(work, left);
  final localQuery = find.byKey(const ValueKey('document-find-query'));
  final crossQuery = find.byKey(const ValueKey('work-find-query'));
  final leftEditable = ui.textIn(ui.writing);
  String progress() => tester
      .widget<Text>(find.byKey(const ValueKey('document-find-count')))
      .data!;
  try {
    await tester.pumpWidget(NovelApp(library));
    await tester.pumpAndSettle();
    final manuscript = ui.field.manuscript;
    final controller = manuscript.controller;
    final state = tester.state<EditableTextState>(leftEditable);
    state.requestKeyboard();
    await tester.pumpAndSettle();
    const selected = TextSelection(baseOffset: 0, extentOffset: 2);
    controller.selection = selected;
    controller.value = controller.value.copyWith(
      composing: const TextRange(start: 2, end: 3),
    );
    await ui.chord(LogicalKeyboardKey.keyF, control: true);
    expect(localQuery, findsNothing);
    expect(controller.value.composing, const TextRange(start: 2, end: 3));
    controller.clearComposing();
    controller.selection = const TextSelection.collapsed(offset: 0);
    await ui.chord(LogicalKeyboardKey.keyF, control: true);
    expect(localQuery, findsOneWidget);
    if (simulateKeyboard) {
      tester.view.viewInsets = FakeViewPadding(
        bottom: tester.getSize(ui.writing).height - 49,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
    }
    await tester.enterText(localQuery, '$phrase\n');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(progress(), '1 / 2');
    await ui.chord(LogicalKeyboardKey.enter);
    expect(progress(), '2 / 2');
    await ui.chord(LogicalKeyboardKey.enter, shift: true);
    expect(progress(), '1 / 2');
    await ui.chord(LogicalKeyboardKey.f3);
    expect(progress(), '2 / 2');
    await ui.chord(LogicalKeyboardKey.f3, shift: true);
    expect(progress(), '1 / 2');
    await tester.enterText(localQuery, '一致なし');
    await tester.pump(const Duration(milliseconds: 150));
    expect(progress(), '0件');
    await ui.chord(LogicalKeyboardKey.escape);
    expect(localQuery, findsNothing);
    expect(controller.selection.extentOffset, 0);
    expect(controller.text, original);
    expect(manuscript.dirty, isFalse);

    controller.text = '$original\n変更中';
    controller.selection = selected;
    await tester.pumpAndSettle();
    ui.scroll(ui.writing).jumpTo(175);
    await ui.tap(find.byTooltip('作品全体を検索'));
    await tester.enterText(crossQuery, marker);
    await tester.pump();
    await ui.tap(find.byTooltip('作品を検索'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    final oldHit = find.byKey(
      ValueKey(('work-find-hit', right, rightBody.indexOf(marker))),
    );
    expect(oldHit, findsOneWidget);
    final revised = '変更後\n$rightBody';
    store.save('seed', right, 1, revised);
    await ui.tap(oldHit);
    expect(find.text('検索後に本文が変わりました。もう一度検索してください。'), findsOneWidget);
    expect(ui.reference, findsNothing);
    await ui.tap(find.byTooltip('作品を検索'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    final hit = find.byKey(
      ValueKey(('work-find-hit', right, revised.indexOf(marker))),
    );
    await ui.tap(hit);
    expect(ui.refTab(right), findsOneWidget);
    expect(ui.scroll(ui.reference).offset, greaterThan(0));
    final refState = tester.state<ManuscriptReferencePaneState>(ui.reference);
    expect(refState.body, revised);
    final hitRect = refState.characterRectInGlobal(revised.indexOf(marker));
    final vpRect = refState.viewportRectInGlobal();
    expect(hitRect, isNotNull);
    expect(vpRect, isNotNull);
    expect(hitRect!.overlaps(vpRect!), isTrue);
    if (narrow) await ui.tap(ui.toggle);
    expect(ui.field.manuscript, same(manuscript));
    expect(controller.selection, selected);
    expect(controller.text, '$original\n変更中');
    expect(ui.scroll(ui.writing).offset, closeTo(175, 1));
    await ui.tap(find.byTooltip('作品全体を検索'));
    await ui.tap(hit);
    expect(ui.refTab(right), findsOneWidget);
    if (narrow) await ui.tap(ui.toggle);
    manuscript.undoEdit();
    expect(controller.text, original);
    manuscript.redoEdit();
    expect(controller.text, '$original\n変更中');
  } finally {
    await ui.close();
  }
}

Future<void> checkWorkspaceDesk(
  WidgetTester tester,
  Directory root, {
  required bool narrow,
}) async {
  final ui = _DeskTest(tester);
  final library = await Library.start(root);
  final store = library.store;
  final work = store.createWork('合成作品', useTemplate: false);
  final folder = store.createNode(work, null, 'フォルダ', true);
  final first = store.createNode(work, null, '第一章', false);
  final second = store.createNode(work, folder, '第二章', false);
  final stale = store.createNode(work, null, '削除予定', false);
  final text = List.generate(90, (i) => '😀合成行 ${i + 1}').join('\n');
  for (final id in [first, second, stale]) {
    store.save('seed', id, 0, text);
  }
  store.setRecentDocument(work, first);
  final prefs = WorkspacePreferences(root, library.filename, work);
  // Invalid legacy input and a tab which no longer exists at startup.
  prefs.write(
    WorkspaceState(
      editors: [
        (id: first, cursor: 1, scroll: 120),
        (id: second, cursor: 7, scroll: 260),
        (id: stale, cursor: 0, scroll: 0),
      ],
      references: [
        (id: first, cursor: null, scroll: 230),
        (id: second, cursor: null, scroll: 310),
      ],
      activeEditor: first,
      activeReference: second,
      referenceVisible: !narrow,
      split: .44,
      expanded: {folder},
      showTree: false,
    ).encode(),
  );
  store.trashNode(stale, true);
  try {
    await tester.pumpWidget(NovelApp(library));
    await tester.pumpAndSettle();
    expect(ui.editorTab(stale), findsNothing);
    expect(ui.editorTab(first), findsOneWidget);
    expect(ui.editorTab(second), findsOneWidget);
    expect(ui.field.manuscript.controller.selection.extentOffset, 0);
    expect(ui.scroll(ui.writing).offset, closeTo(120, 1));
    if (narrow) await ui.tap(ui.toggle);
    expect(ui.refTab(first), findsOneWidget);
    expect(ui.refTab(second), findsOneWidget);
    expect(ui.scroll(ui.reference).offset, closeTo(310, 1));
    ui.scroll(ui.reference).jumpTo(380);
    if (narrow) await ui.tap(ui.toggle);
    await ui.tap(ui.editorTab(second));
    final manuscript = ui.field.manuscript;
    manuscript.controller.selection = const TextSelection.collapsed(offset: 5);
    ui.scroll(ui.writing).jumpTo(490);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(prefs.read()!.activeEditor, second);
    expect(prefs.read()!.editors.map((tab) => tab.id), [first, second]);
    expect(prefs.read()!.expanded, contains(folder));
    expect(prefs.read()!.references.last.scroll, closeTo(380, 1));
    expect(prefs.read()!.split, closeTo(.44, .001));
    await ui.close();

    final reopened = await Library.start(root);
    await tester.pumpWidget(NovelApp(reopened));
    await tester.pumpAndSettle();
    expect(ui.field.manuscript.id, second);
    expect(ui.field.manuscript.controller.selection.extentOffset, 5);
    expect(ui.scroll(ui.writing).offset, closeTo(490, 1));
    if (narrow) await ui.tap(ui.toggle);
    expect(ui.scroll(ui.reference).offset, closeTo(380, 1));
    expect(reopened.store.document(first)['rev'], 1);
    expect(reopened.store.document(second)['rev'], 1);
    expect(reopened.store.drafts(), isEmpty);
    await ui.close();

    prefs.file.writeAsStringSync('{"version":1,');
    final fallback = await Library.start(root);
    await tester.pumpWidget(NovelApp(fallback));
    await tester.pumpAndSettle();
    expect(ui.field.manuscript.id, second);
    expect(ui.editorTab(first), findsNothing);
  } finally {
    await ui.close();
  }
}
