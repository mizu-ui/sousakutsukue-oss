import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';

import 'test_text_input.dart';

void main() {
  testWidgets('Ctrl+K, Ctrl+click, hover, Esc and exact return to the source', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final temp = Directory.systemTemp.createTempSync('novel-reference-ui-');
    final library = await Library.start(temp);
    final store = library.store;
    final work = store.createWork('作品', useTemplate: false);
    final folder = store.createNode(work, null, '設定フォルダ', true);
    final inner = store.createNode(work, folder, '人物設定', true);
    final unrelated = store.createNode(work, null, '他の設定', true);
    final unrelatedChild = store.createNode(work, unrelated, '対象外の文書', false);
    final source = store.createNode(work, null, '物語本文', false);
    final destination = store.createNode(work, inner, '人物シート', false);
    final front = List.filled(130, '続き\n').join();
    final targetBody = front + '本来の姿';
    store.save('initial', source, 0, '猫猫の後の文章');
    store.save('initial', destination, 0, targetBody);
    store.setSetting('work', work);
    store.setSetting('document', destination);
    await tester.pumpWidget(NovelApp(library));
    final field = find.bySubtype<EditableText>();
    final manuscriptField = find.byType(ManuscriptField);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    Finder node(String id) => find.byKey(ValueKey(('tree-node', id)));
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    try {
      final first = tester.widget<ManuscriptField>(manuscriptField).manuscript;
      expect(first.id, destination);
      expect(node(destination), findsNothing);
      expect(node(inner), findsNothing);
      expect(node(unrelatedChild), findsNothing);
      first.controller.selection = TextSelection(
        baseOffset: front.length,
        extentOffset: targetBody.length,
      );
      await tap('参照');
      await tap('アンカーを作成');
      await tester.enterText(find.byType(TextField), '本来の姿');
      await tester.pump();
      await tap('確定');
      expect(first.references.single.name, '本来の姿');

      await tap('物語本文');
      await showEditorKeyboard(tester, field);
      final origin = tester.widget<ManuscriptField>(manuscriptField).manuscript;
      origin.controller.selection = const TextSelection(
        baseOffset: 1,
        extentOffset: 2,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('人物シート'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String>).last);
      await tester.pumpAndSettle();
      await tap('本来の姿');
      expect(origin.references.single.range.start, 1);
      expect(origin.references.single.target, (
        document: destination,
        anchor: first.references.single.id,
        project: null,
      ));
      expect(origin.controller.text, '猫猫の後の文章');

      final state = tester.state<EditableTextState>(field);
      final render = state.renderEditable;
      final box = render
          .getBoxesForSelection(
            const TextSelection(baseOffset: 1, extentOffset: 2),
          )
          .single;
      final point = render.localToGlobal(box.toRect().center);
      await mouse.addPointer(location: point);
      await mouse.down(point);
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        tester.widget<ManuscriptField>(manuscriptField).manuscript.id,
        source,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await mouse.down(point);
      await mouse.up();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      var current = tester.widget<ManuscriptField>(manuscriptField).manuscript;
      expect(current.id, destination);
      expect(current.revealedRange?.start, front.length);
      expect(current, same(first));
      expect(
        current.controller.selection,
        TextSelection(
          baseOffset: front.length,
          extentOffset: targetBody.length,
        ),
      );
      expect(node(inner), findsOneWidget);
      expect(node(destination), findsOneWidget);
      expect(node(unrelatedChild), findsNothing);
      expect(
        tester.state<EditableTextState>(field).renderEditable.offset.pixels,
        greaterThan(0),
      );
      expect(find.text('参照元 1件'), findsOneWidget);

      final popup = find.byKey(const ValueKey('backlinks-popover'));
      await mouse.moveTo(tester.getCenter(find.text('参照元 1件')));
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pumpAndSettle();
      expect(popup, findsOneWidget);
      final popupRect = tester.getRect(popup);
      final viewport = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(popupRect.left, greaterThanOrEqualTo(0));
      expect(popupRect.right, lessThanOrEqualTo(viewport.width));
      expect(popupRect.bottom, lessThanOrEqualTo(viewport.height));
      await mouse.moveTo(tester.getCenter(find.text('作品 / 物語本文')));
      await tester.pump(const Duration(milliseconds: 320));
      expect(popup, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(popup, findsNothing);
      await mouse.moveTo(tester.getCenter(find.text('参照元 1件')));
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pumpAndSettle();
      expect(popup, findsOneWidget);
      await mouse.moveTo(tester.getCenter(find.text('作品 / 物語本文')));
      await tester.pump(const Duration(milliseconds: 320));
      expect(popup, findsOneWidget);
      await mouse.down(tester.getCenter(find.text('作品 / 物語本文')));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(popup, findsNothing);
      current = tester.widget<ManuscriptField>(manuscriptField).manuscript;
      expect(current.id, source);
      expect(current.revealedRange?.start, 1);
      expect(current.revealedRange?.anchor, '猫');
    } finally {
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      temp.deleteSync(recursive: true);
    }
  });
}
