import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';

import '../test/test_text_input.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Windows runner edits, commits and reopens a Japanese manuscript',
    (tester) async {
      final root = Directory('test-output').absolute..createSync();
      final temp = root.createTempSync('desktop-');
      const body = '窓の外には、まだ雪が降っていた。\n𠮷野😀';
      try {
        await tester.pumpWidget(NovelApp(await Library.start(temp)));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('新しい作品'));
        await tester.pumpAndSettle();
        await tester.enterText(find.bySubtype<EditableText>(), '雪の章');
        await tester.tap(find.text('確定'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('本文'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('文書'));
        await tester.pumpAndSettle();
        await enterEditorText(tester, find.bySubtype<EditableText>(), '第一稿');
        await tester.tap(find.text('確定'));
        await tester.pumpAndSettle();
        await enterEditorText(tester, find.bySubtype<EditableText>(), body);
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
        expect(find.textContaining('保存済み'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(NovelApp(await Library.start(temp)));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<EditableText>(find.bySubtype<EditableText>())
              .controller
              .text,
          body,
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        temp.deleteSync(recursive: true);
      }
    },
  );

  testWidgets('複数の長文タブで明示保存と自動保存を行い、正常終了後に照合する', (tester) async {
    final temp = Directory.systemTemp.createTempSync('windows-tab-save-');
    final library = await Library.start(temp);
    final store = library.store;
    final work = store.createWork('合成の長文保存試験', useTemplate: false);
    final manual = store.createNode(work, null, '明示保存の文書', false);
    final automatic = store.createNode(work, null, '自動保存の文書', false);
    final body = List.filled(1200, '試験用の合成本文です。abcd1234。' * 5).join('\n');
    final expected = {manual: '${body}明示保存😀', automatic: '${body}自動保存𠮷'};
    final field = find.byType(ManuscriptField);
    final text = find.descendant(
      of: field,
      matching: find.bySubtype<EditableText>(),
    );
    Digest hash(String value) => sha256.convert(utf8.encode(value));
    Future<void> tap(Finder finder) async {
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
      for (final doc in [manual, automatic]) {
        await tap(find.byKey(ValueKey(('tree-node', doc))));
        await enterEditorText(tester, text, expected[doc]!);
        final manuscript = tester.widget<ManuscriptField>(field).manuscript;
        expect(manuscript.id, doc);
        expect(hash(manuscript.controller.text), hash(expected[doc]!));
        if (doc == manual) {
          await tap(find.text('保存'));
          expect(store.document(doc)['rev'], 1);
        } else {
          expect(store.document(doc)['rev'], 0);
          expect(
            hash(store.pendingDraft(doc, 0)!['body'] as String),
            hash(expected[doc]!),
          );
        }
      }
      await tap(find.byKey(ValueKey(('editor-tab', manual))));
      await Future<void>.delayed(const Duration(milliseconds: 2300));
      await tester.pumpAndSettle();
      expect(store.document(automatic)['rev'], 1);
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      await close();

      final reopened = await Library.start(temp);
      await tester.pumpWidget(NovelApp(reopened));
      await tester.pumpAndSettle();
      reopened.store.checkIntegrity();
      for (final entry in expected.entries) {
        await tap(find.byKey(ValueKey(('tree-node', entry.key))));
        final manuscript = tester.widget<ManuscriptField>(field).manuscript;
        expect(hash(manuscript.controller.text), hash(entry.value));
        expect(manuscript.base, 1);
        expect(manuscript.dirty, isFalse);
        expect(reopened.store.pendingDraft(entry.key, 1), isNull);
      }
    } finally {
      await close();
      temp.deleteSync(recursive: true);
    }
  });
}
