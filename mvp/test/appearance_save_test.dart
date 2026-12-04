import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/theme_preferences.dart';

import 'test_text_input.dart';

Future<void> chooseTheme(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('外観の設定'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> saveWithKeyboard(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.keyS);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.keyS);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

void main() {
  late Directory temp;

  setUp(() {
    final root = Directory('test-output').absolute..createSync();
    temp = root.createTempSync('appearance-');
  });

  tearDown(() => temp.deleteSync(recursive: true));

  String makeDocument(Library library) {
    final store = library.store;
    final work = store.createWork('合成の作品');
    final doc = store.createNode(work, null, '試験の文書', false);
    store.setSetting('work', work);
    store.setSetting('document', doc);
    return doc;
  }

  final field = find.bySubtype<EditableText>();
  TextEditingController controller(WidgetTester tester) =>
      tester.widget<EditableText>(field).controller;

  Future<void> closeDesk(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  testWidgets(
    'appearance follows the system, persists, and tolerates invalid settings',
    (tester) async {
      final dispatcher = tester.binding.platformDispatcher;
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      final preferences = ThemePreferences(temp)..write(ThemeMode.light);
      Brightness brightness() =>
          Theme.of(tester.element(find.byType(Scaffold))).brightness;

      await tester.pumpWidget(NovelApp(await Library.start(temp)));
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light);
      await saveWithKeyboard(tester);
      expect(tester.takeException(), isNull);

      await chooseTheme(tester, 'ダーク');
      expect(brightness(), Brightness.dark);
      expect(preferences.read(), ThemeMode.dark);
      await closeDesk(tester);
      await tester.pumpWidget(NovelApp(await Library.start(temp)));
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.dark);

      await chooseTheme(tester, 'システム設定に従う');
      expect(preferences.read(), ThemeMode.system);
      dispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light);
      await closeDesk(tester);

      File.fromUri(temp.uri.resolve('appearance.mode')).writeAsBytesSync([255]);
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpWidget(NovelApp(await Library.start(temp)));
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.dark);
      expect(preferences.read(), ThemeMode.system);
      await closeDesk(tester);
    },
  );

  testWidgets(
    'switching appearance preserves the draft, selection, document and revision',
    (tester) async {
      final library = await Library.start(temp);
      final doc = makeDocument(library);
      final store = library.store;
      await tester.pumpWidget(NovelApp(library));
      await enterEditorText(tester, field, '先頭\n日本語😀か\u3099');
      final input = controller(tester);
      input.selection = const TextSelection(baseOffset: 1, extentOffset: 4);
      final before = input.value;
      final draft = store.drafts().single;
      final revision = store.document(doc);
      await chooseTheme(tester, 'ダーク');
      expect(controller(tester), same(input));
      expect(input.value, before);
      expect(find.text('試験の文書'), findsWidgets);
      expect(find.text('下書き保存済み・未保存'), findsOneWidget);
      expect(store.drafts().single, draft);
      expect(store.document(doc), revision);
      final context = tester.element(field);
      final foreground = tester.widget<EditableText>(field).style.color!;
      final background = Theme.of(context).scaffoldBackgroundColor;
      expect(
        (foreground.computeLuminance() + 0.05) /
            (background.computeLuminance() + 0.05),
        greaterThanOrEqualTo(4.5),
      );
      await closeDesk(tester);
    },
  );

  testWidgets(
    'button, Ctrl+S and autosave use one revision path; repeats are harmless',
    (tester) async {
      final library = await Library.start(temp);
      final doc = makeDocument(library);
      final store = library.store;
      await tester.pumpWidget(NovelApp(library));
      await enterEditorText(tester, field, '初稿');
      await tester.tap(find.text('保存'));
      await tester.pump();
      expect(store.document(doc), {'rev': 1, 'body': '初稿'});
      await enterEditorText(tester, field, '次稿\r\n😀');
      await tester.pump(const Duration(milliseconds: 1999));
      await saveWithKeyboard(tester);
      await saveWithKeyboard(tester);
      await saveWithKeyboard(tester);
      expect(store.document(doc), {'rev': 2, 'body': '次稿\r\n😀'});
      await tester.pump(const Duration(seconds: 2));
      expect(store.document(doc)['rev'], 2);
      expect(store.drafts(), isEmpty);
      expect(find.text('保存済み'), findsOneWidget);

      await enterEditorText(tester, field, '自動で保存される稿');
      await tester.pump(const Duration(seconds: 2));
      await saveWithKeyboard(tester);
      expect(store.document(doc), {'rev': 3, 'body': '自動で保存される稿'});
      await closeDesk(tester);
    },
  );

  testWidgets(
    'Ctrl+S waits for IME and reports a conflict without discarding the draft',
    (tester) async {
      final library = await Library.start(temp);
      final doc = makeDocument(library);
      final store = library.store;
      await tester.pumpWidget(NovelApp(library));
      await showEditorKeyboard(tester, field);
      const composing = TextEditingValue(
        text: 'にほん',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 0, end: 3),
      );
      tester.testTextInput.updateEditingValue(composing);
      await tester.pump();
      await saveWithKeyboard(tester);
      expect(controller(tester).value, composing);
      expect(store.document(doc)['rev'], 0);
      expect(find.text('未保存・変換を確定してから保存してください。'), findsOneWidget);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '日本',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      await tester.pump();
      store.save('other-writer', doc, 0, '別の版');
      await saveWithKeyboard(tester);
      expect(store.document(doc), {'rev': 1, 'body': '別の版'});
      expect(store.drafts().single['body'], '日本');
      expect(controller(tester).text, '日本');
      expect(find.textContaining('保存失敗・下書き保持'), findsOneWidget);
      await closeDesk(tester);
    },
  );

  testWidgets(
    'an edit during save is retained as a draft against the new revision',
    (tester) async {
      final library = await Library.start(temp);
      final store = library.store;
      final doc = makeDocument(library);
      final editor = Manuscript(store, doc);
      try {
        editor.controller.text = '保存対象';
        bool? nestedSaveResult;
        editor.addListener(() {
          if (editor.saving && nestedSaveResult == null) {
            nestedSaveResult = editor.save();
            editor.controller.text = '保存対象と追加入力';
          }
        });
        expect(editor.save(), isTrue);
        expect(nestedSaveResult, isFalse);
        expect(store.document(doc), {'rev': 1, 'body': '保存対象'});
        expect(editor.dirty, isTrue);
        expect(store.drafts().single['base'], 1);
        expect(store.drafts().single['body'], '保存対象と追加入力');
        await tester.pump(const Duration(seconds: 2));
        expect(store.document(doc), {'rev': 2, 'body': '保存対象と追加入力'});
        expect(store.drafts(), isEmpty);
      } finally {
        editor.dispose();
        library.close();
      }
    },
  );
}
