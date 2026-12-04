import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';

import 'test_text_input.dart';

void main() {
  testWidgets(
    'author creates a work and a document, enters Japanese, saves and reopens',
    (tester) async {
      final root = Directory('test-output')..createSync();
      final temp = root.createTempSync('desk-');
      const body = '初めての原稿です。\n日本語😀か\u3099';
      try {
        tester.view.physicalSize = const Size(1150, 850);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(NovelApp(await Library.start(temp)));
        await tester.tap(find.text('新しい作品'));
        await tester.pumpAndSettle();
        await tester.enterText(find.bySubtype<EditableText>(), '小説の作業場');
        await tester.tap(find.text('確定'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('本文'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('文書'));
        await tester.pumpAndSettle();
        await tester.enterText(find.bySubtype<EditableText>(), '序章');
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
        final updated = '$body\n自動保存';
        await enterEditorText(tester, find.bySubtype<EditableText>(), updated);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(find.textContaining('保存済み'), findsOneWidget);
        final draft = '$updated\n再開する下書き';
        await enterEditorText(tester, find.bySubtype<EditableText>(), draft);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(NovelApp(await Library.start(temp)));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<EditableText>(find.bySubtype<EditableText>())
              .controller
              .text,
          draft,
        );
        expect(find.textContaining('下書きを復元'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        temp.deleteSync(recursive: true);
      }
    },
  );
}
