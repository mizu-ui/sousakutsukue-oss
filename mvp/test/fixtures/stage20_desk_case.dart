import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/bookmarks.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/manuscript_reference_pane.dart';

Future<void> checkWritingNavigation(
  WidgetTester tester,
  Directory root, {
  required bool narrow,
}) async {
  final library = await Library.start(root);
  final store = library.store;
  final work = store.createWork('合成の作品', useTemplate: false);
  final folder = store.createNode(work, null, '設定の棚', true);
  final first = store.createNode(work, null, '執筆章', false);
  final second = store.createNode(work, folder, '参照章ABC', false);
  final hidden = store.createNode(work, null, '削除章', false);
  final body = '前😀本文\n${List.filled(85, '架空の章の行').join('\n')}';
  store.save('seed', first, 0, body);
  store.save('seed', second, 0, body);
  store.trashNode(hidden, true);
  store.setRecentDocument(work, first);
  final dbName = library.filename;

  final field = find.byType(ManuscriptField);
  final toggle = find.byKey(const ValueKey('toggle-reference'));
  final query = find.byKey(const ValueKey('title-palette-query'));
  final secondHit = find.byKey(ValueKey(('title-hit', second)));
  final bookmark = find.byKey(const ValueKey('bookmark-name'));
  ManuscriptField writing() => tester.widget<ManuscriptField>(field);
  EditableText writingEditable() => tester.widget<EditableText>(
    find.descendant(of: field, matching: find.bySubtype<EditableText>()),
  );

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> menu(String label) async {
    await tap(find.byTooltip('ファイルと設定'));
    await tap(find.text(label));
  }

  Future<void> key(
    LogicalKeyboardKey value, {
    bool control = false,
    bool shift = false,
  }) async {
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(value);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  Future<void> insertPrefix(String text) async {
    final session = writing().manuscript;
    final value = TextEditingValue(
      text: '$text${session.controller.text}',
      selection: TextSelection.collapsed(offset: text.length),
    );
    session.applyTrackedInput(value, [
      (
        operation: (start: 0, end: 0, inserted: text),
        composingBefore: TextRange.empty,
      ),
    ], () => session.controller.value = value);
    await tester.pumpAndSettle();
  }

  Future<void> titlePanel() async {
    if (narrow) {
      await menu('文書タイトル検索');
    } else {
      await key(LogicalKeyboardKey.keyP, control: true);
    }
    expect(query, findsOneWidget);
  }

  Future<void> closeReferenceIfNarrow() async {
    if (narrow) await tap(toggle);
  }

  try {
    await tester.pumpWidget(NovelApp(library));
    await tester.pumpAndSettle();
    final session = writing().manuscript;
    final controller = session.controller;
    controller.selection = const TextSelection.collapsed(offset: 1);
    await menu('しおりを追加');
    await tester.enterText(bookmark, '合成しおり');
    await tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, '保存'),
      ),
    );
    final marks = BookmarkShelf(root, dbName, work);
    final id = marks.items.single.id;
    expect(store.document(first)['rev'], 1);
    expect(store.drafts(), isEmpty);
    expect(marks.items.single.position.offset, 1);

    await insertPrefix('追記');
    await tester.pump(const Duration(milliseconds: 550));
    expect(BookmarkShelf(root, dbName, work)[id]!.position.offset, 3);
    session.undoEdit();
    await tester.pump(const Duration(milliseconds: 550));
    expect(BookmarkShelf(root, dbName, work)[id]!.position.offset, 1);
    session.redoEdit();
    await tester.pump(const Duration(milliseconds: 550));
    expect(
      BookmarkShelf(root, dbName, work)[id]!.position.matches('追記$body'),
      isTrue,
    );
    await menu('最近の編集位置');
    expect(find.byKey(const ValueKey(('recent-edit', 0))), findsOneWidget);
    expect(find.byKey(const ValueKey(('recent-edit', 1))), findsNothing);
    await tap(find.text('閉じる'));

    controller.selection = const TextSelection(baseOffset: 3, extentOffset: 5);
    writingEditable().scrollController!.jumpTo(152);
    await titlePanel();
    final titleInput = tester.widget<TextField>(query).controller!;
    titleInput.value = const TextEditingValue(
      text: '削除',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    );
    await tester.pumpAndSettle();
    expect(secondHit, findsOneWidget);
    await key(LogicalKeyboardKey.enter);
    expect(query, findsOneWidget);
    titleInput.value = TextEditingValue.empty;
    await tester.enterText(query, 'abc');
    await tester.pumpAndSettle();
    expect(find.text('設定の棚'), findsWidgets);
    expect(secondHit, findsOneWidget);
    if (narrow) {
      await tap(find.byTooltip('参照で開く · 参照章ABC'));
    } else {
      await key(LogicalKeyboardKey.enter, shift: true);
    }
    final ref = find.byType(ManuscriptReferencePane);
    expect(ref, findsOneWidget);
    await closeReferenceIfNarrow();
    expect(writing().manuscript, same(session));
    expect(
      controller.selection,
      const TextSelection(baseOffset: 3, extentOffset: 5),
    );
    expect(writingEditable().scrollController!.offset, closeTo(152, 1));
    expect(controller.text, '追記$body');
    expect(session.canUndo, isTrue);

    await titlePanel();
    await tester.enterText(query, 'abc');
    await tester.pumpAndSettle();
    if (narrow) {
      await tap(secondHit);
    } else {
      await key(LogicalKeyboardKey.arrowDown);
      await key(LogicalKeyboardKey.enter);
    }
    expect(writing().manuscript.id, second);
    await insertPrefix('記録');
    await menu('前の編集位置へ戻る');
    expect(writing().manuscript.id, second);
    await key(LogicalKeyboardKey.f7, control: true, shift: true);
    expect(writing().manuscript.id, first);
    await key(LogicalKeyboardKey.f8, control: true, shift: true);
    expect(writing().manuscript.id, second);

    await menu('しおり一覧');
    await tap(find.byTooltip('しおり操作 · 合成しおり'));
    await tap(find.text('参照で開く'));
    expect(tester.widget<ManuscriptReferencePane>(ref).title, '執筆章');
    await closeReferenceIfNarrow();
    expect(writing().manuscript.id, second);
    await menu('しおり一覧');
    await tap(find.byTooltip('しおり操作 · 合成しおり'));
    await tap(find.text('名前を変更'));
    await tester.enterText(bookmark, '変更済み');
    await tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, '保存'),
      ),
    );
    await menu('しおり一覧');
    await tap(find.text('変更済み'));
    expect(writing().manuscript.id, first);
    expect(writing().manuscript.controller.selection.extentOffset, 3);
    expect(writing().manuscript.save(), isTrue);
    await tester.pump(const Duration(milliseconds: 550));
    await close();
    final reopened = await Library.start(root);
    await tester.pumpWidget(NovelApp(reopened));
    await tester.pumpAndSettle();
    await menu('しおり一覧');
    await tap(find.byTooltip('しおり操作 · 変更済み'));
    await tap(find.text('削除'));
    expect(BookmarkShelf(root, dbName, work).items, isEmpty);
  } finally {
    await close();
  }
}
