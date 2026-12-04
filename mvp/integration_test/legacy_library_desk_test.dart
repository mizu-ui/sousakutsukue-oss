import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/legacy_library_launcher.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/sqlite_audit_fixture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('空の既定DBを保全して旧版から復旧し、編集画面を再起動', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final root = base.createTempSync('legacy-ui-');
    final empty = File.fromUri(
      root.uri.resolve(Uri.encodeComponent(defaultLibraryName)),
    );
    empty.createSync(exclusive: true);
    final backup = syntheticDatabase(root, 'local.db', version: 2);
    final original = backup.readAsBytesSync();
    Widget launch() =>
        LegacyLibraryLauncher(root, (library) => NovelApp(library));
    var pointer = 200;
    Future<void> tap(String label, {bool dialog = false}) async {
      final finder = find.text(label);
      await tester.ensureVisible(finder);
      await tester.pump();
      expect(finder.hitTestable(), findsOneWidget);
      await tester.tap(finder, pointer: pointer++);
      if (dialog) {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      } else {
        await tester.pumpAndSettle();
      }
    }

    try {
      await tester.pumpWidget(launch());
      await tester.pumpAndSettle();
      expect(find.text('ライブラリを開けませんでした'), findsOneWidget);
      expect(find.textContaining('0バイト', findRichText: true), findsOneWidget);

      await tap('空の復旧用ライブラリを作成', dialog: true);
      expect(find.text('別名で作成'), findsOneWidget);
      await tap('取消');
      expect(
        Library.namesIn(root),
        unorderedEquals([defaultLibraryName, 'local.db']),
      );

      await tap('local.db');
      expect(
        find.byType(NovelApp),
        findsOneWidget,
        reason: tester
            .widgetList<SelectableText>(find.byType(SelectableText))
            .map((message) => message.data)
            .join('\n'),
      );
      final selected = tester.widget<NovelApp>(find.byType(NovelApp)).library;
      expect(selected.filename, startsWith('変換-'));
      expect(selected.store.document('d1')['body'], firstBody);
      expect(find.byType(ManuscriptField), findsOneWidget);
      final name = selected.filename;

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(launch());
      await tester.pumpAndSettle();
      final reopened = tester.widget<NovelApp>(find.byType(NovelApp)).library;
      expect(reopened.filename, name);
      expect(reopened.store.document('d1')['body'], firstBody);
      expect(empty.lengthSync(), 0);
      expect(backup.readAsBytesSync(), original);

      final raced = File.fromUri(root.uri.resolve('raced.sqlite'));
      await expectLater(
        Store.restore(
          backup,
          raced,
          checkpoint: (at) {
            if (at == LibraryWritePoint.beforePublish) {
              raced.writeAsStringSync('既存ファイル');
            }
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(raced.readAsStringSync(), '既存ファイル');
      expect(backup.readAsBytesSync(), original);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      root.deleteSync(recursive: true);
    }
  });

  testWidgets('破損台帳から明示した正常DBを再登録して再起動', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final root = base.createTempSync('legacy-catalog-ui-');
    final old = File.fromUri(root.uri.resolve('catalog.sqlite'))
      ..writeAsBytesSync([0, 3, 11]);
    final selected = syntheticDatabase(root, 'chosen.db');
    final bytes = selected.readAsBytesSync();
    Widget launch() =>
        LegacyLibraryLauncher(root, (library) => NovelApp(library));
    var pointer = 240;
    Future<void> tap(String label, {bool dialog = false}) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pump();
      expect(target.hitTestable(), findsOneWidget);
      await tester.tap(target, pointer: pointer++);
      if (dialog) {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      } else {
        await tester.pumpAndSettle();
      }
    }

    try {
      await tester.pumpWidget(launch());
      await tester.pumpAndSettle();
      expect(
        find.textContaining('catalog.sqlite', findRichText: true),
        findsOneWidget,
      );
      await tap('chosen.db', dialog: true);
      expect(find.text('台帳を再登録しますか？'), findsOneWidget);
      await tap('取消');
      expect(
        File.fromUri(root.uri.resolve('catalog.recovered.sqlite')).existsSync(),
        false,
      );
      await tap('chosen.db', dialog: true);
      await tap('検査して再登録');
      expect(
        tester.widget<NovelApp>(find.byType(NovelApp)).library.filename,
        'chosen.db',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(launch());
      await tester.pumpAndSettle();
      final library = tester.widget<NovelApp>(find.byType(NovelApp)).library;
      expect(library.filename, 'chosen.db');
      expect(library.store.document('d1')['body'], firstBody);
      expect(selected.readAsBytesSync(), bytes);
      expect(old.readAsBytesSync(), [0, 3, 11]);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      root.deleteSync(recursive: true);
    }
  });
}
