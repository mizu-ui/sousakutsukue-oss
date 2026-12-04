import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/legacy.dart';
import 'package:mvp/main.dart' show TemplateDialog;
import 'package:mvp/manuscript_field.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/direct_legacy_fixture.dart';
import '../test/fixtures/project_exchange_fixture.dart';
import '../test/fixtures/sqlite_audit_fixture.dart';
import '../test/test_text_input.dart';
import '../tool/project_ui.dart';
import '../tool/project_ui_workspace.dart';
import '../tool/src/sqlite_audit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('旧小説アプリ版10の件数を表示し、明示確認で作品を登録する', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final scratch = await base.createTemp('direct-legacy-ui-');
    final source = createDirectLegacyFixture(
      exchangeFile(scratch, 'fixture.bak'),
    );
    final hash = await digest(source);
    final workspace = ProjectUiWorkspace.open(
      exchangeFolder(scratch, 'projects'),
    );
    final files = _FixtureFiles(source, exchangeFile(scratch, 'fixture.zip'));
    Future<void> until(Finder finder) async {
      final wait = Stopwatch()..start();
      while (finder.evaluate().isEmpty &&
          wait.elapsed < const Duration(seconds: 45)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsOneWidget);
    }

    try {
      await tester.pumpWidget(ProjectValidationApp(workspace, files));
      await tester.pumpAndSettle();
      final choose = find.text('旧SQLiteから移行');
      await until(choose);
      await tester.tap(choose);
      await until(find.textContaining('旧小説アプリのSQLite'));
      expect(find.textContaining('作品 2 件、文書 45 件'), findsOneWidget);
      expect((await workspace.scan()).projects, isEmpty);
      await tester.tap(find.text('全作品を移行する'));
      await until(find.textContaining('全作品を照合'));
      expect((await workspace.scan()).projects, hasLength(2));
      expect(await digest(source), hash);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      workspace.close();
      await scratch.delete(recursive: true);
    }
  });

  testWidgets('実画面で明示移行・編集・作品切替・ZIP交換・再起動', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final scratch = await base.createTemp('project-ui-desk-');
    final source = syntheticDatabase(scratch, '評価用の旧SQLite.db');
    changeDatabase(source, useEditorDates);
    final original = await source.readAsBytes();
    final archive = exchangeFile(scratch, '評価結果.zip');
    final workspaceRoot = exchangeFolder(scratch, 'workspace');
    final files = _FixtureFiles(source, archive);
    var workspace = ProjectUiWorkspace.open(workspaceRoot);
    final input = find.bySubtype<EditableText>();
    final field = find.byType(ManuscriptField);
    editor() => tester.widget<ManuscriptField>(field).manuscript;

    Future<void> until(Finder target, {bool gone = false}) async {
      // Migration and ZIP reload depend on real filesystem I/O on the device.
      final wait = Stopwatch()..start();
      while (wait.elapsed < const Duration(seconds: 45)) {
        if (target.evaluate().isEmpty == gone) return;
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(target, gone ? findsNothing : findsOneWidget);
    }

    final idle = find.byKey(const ValueKey('workspace-busy'));
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pump();
      expect(target.hitTestable(), findsOneWidget);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> action(String text) => tap(find.text(text).last);
    Future<void> list() async {
      await tap(find.byTooltip('プロジェクト一覧'));
      await until(idle, gone: true);
    }

    Future<void> showWorkspace() async {
      await tester.pumpWidget(ProjectValidationApp(workspace, files));
      await tester.pumpAndSettle();
      await until(idle, gone: true);
    }

    Future<void> closeEditor() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }

    Future<void> openDocument(String id) async {
      await tap(find.byKey(ValueKey(id)));
      await until(find.byTooltip('プロジェクト一覧'));
      if (field.evaluate().isEmpty) {
        final document = find.byKey(const ValueKey(('tree-node', 'd1')));
        if (document.evaluate().isEmpty) {
          await tap(
            find.descendant(
              of: find.byKey(const ValueKey(('tree-node', 'f1'))),
              matching: find.byTooltip('開閉'),
            ),
          );
        }
        await tap(document);
      }
    }

    try {
      final startup = Stopwatch()..start();
      await showWorkspace();
      startup.stop();
      files.cancelNextRead = true;
      await action('旧SQLiteから移行');
      await until(idle, gone: true);
      expect((await workspace.scan()).projects, isEmpty);
      await action('旧SQLiteから移行');
      await until(find.text('旧ライブラリの移行プレビュー'));
      expect(find.text('旧ライブラリの移行プレビュー'), findsOneWidget);
      expect(find.textContaining('作品間参照 2 件'), findsOneWidget);
      expect((await workspace.scan()).projects, isEmpty);
      await action('取消');
      await until(idle, gone: true);
      expect((await workspace.scan()).projects, isEmpty);
      await action('旧SQLiteから移行');
      await until(find.text('旧ライブラリの移行プレビュー'));
      await action('全作品を移行する');
      await until(find.textContaining('全作品を照合'));
      expect(find.textContaining('全作品を照合'), findsOneWidget);
      final scan = Stopwatch()..start();
      final initial = await workspace.scan();
      scan.stop();
      expect(initial.projects, hasLength(3));
      final a = initial.projects.values
          .singleWhere((item) => item.record.work == 'w1')
          .record
          .project;
      final b = initial.projects.values
          .singleWhere((item) => item.record.work == 'w2')
          .record
          .project;
      expect(a, isNot(b));
      expect(find.textContaining('同名のプロジェクト（同名'), findsNWidgets(2));
      await tap(
        find.descendant(
          of: find.byKey(ValueKey(a)),
          matching: find.byTooltip('プロジェクトの詳細'),
        ),
      );
      expect(find.textContaining(a, findRichText: true), findsOneWidget);
      await action('閉じる');

      await openDocument(a);
      expect(editor().controller.text, firstBody);
      editor().controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 1,
      );
      await action('参照');
      await action('リンクを開く');
      expect(editor().store.project, b);
      expect(editor().store.document('d2')['rev'], 0);
      await action('参照元 1件');
      await action('同名 / 同名');
      expect(editor().store.project, a);
      const edited = '新方式で編集した日本語😀《《合成》》';
      await enterEditorText(tester, input, edited);
      await tester.pump();
      await list(); // Retains a draft through the existing editor departure path.
      await openDocument(b);
      expect(editor().controller.text, secondBody);
      expect(editor().store.project, b);
      await list();
      await openDocument(a);
      expect(editor().controller.text, edited);
      final save = Stopwatch()..start();
      await action('保存');
      save.stop();
      // Captures widget and settling overhead as well as the application action.
      print(
        'EVAL_UI empty_start_ms=${startup.elapsedMilliseconds} '
        'scan_3_ms=${scan.elapsedMilliseconds} save_ui_ms=${save.elapsedMilliseconds}',
      );
      expect(editor().store.document('d1')['body'], edited);
      const range = TextSelection(baseOffset: 0, extentOffset: 1);
      editor().controller.selection = range;
      await action('参照');
      await action('アンカーを作成');
      await tester.enterText(find.byType(TextField), '受付目印');
      await action('確定');
      editor().controller.selection = range;
      await action('保存');
      expect(
        editor().references
            .singleWhere((ref) => ref.name == '受付目印')
            .range
            .anchor,
        '新',
      );
      await tap(find.byTooltip('ファイルと設定'));
      await action('デフォルト分類を編集');
      await tap(
        find
            .descendant(
              of: find.byType(TemplateDialog),
              matching: find.byType(ListTile),
            )
            .first,
      );
      await tester.enterText(find.byType(TextField).last, '受付用設定');
      await action('確定');
      await action('保存');
      final setting = editor().store.template;
      expect(setting.first, '受付用設定');

      await list();
      final row = find.byKey(ValueKey(a));
      await tap(
        find.descendant(of: row, matching: find.byTooltip('作品ZIPを書き出す')),
      );
      await until(find.text('作品ZIPを書き出しました。'));
      final beforeExport = files.inventory!;
      final archiveBytes = await archive.readAsBytes();
      files.denyWrite = true;
      await tap(
        find.descendant(of: row, matching: find.byTooltip('作品ZIPを書き出す')),
      );
      await until(find.textContaining('試験用の書き込み拒否'));
      expect(await archive.readAsBytes(), archiveBytes);
      files.denyWrite = false;
      if (Platform.isWindows) {
        await tap(
          find.descendant(of: row, matching: find.byTooltip('作品ZIPを書き出す')),
        );
        await until(find.text('同名の出力先が既にあります。'));
        expect(await archive.readAsBytes(), archiveBytes);
      }
      files.input = archive;
      await action('作品ZIPを取り込む');
      await until(find.text('同じ内容の作品が登録済みです。'));
      expect(find.text('同じ内容の作品が登録済みです。'), findsOneWidget);

      await closeEditor();
      workspace.close();
      workspace = ProjectUiWorkspace.open(workspaceRoot);
      await showWorkspace();
      expect(editor().store.project, a);
      expect(editor().controller.text, edited);
      expect(editor().store.template, setting);
      await closeEditor();
      workspace.close();

      workspace = ProjectUiWorkspace.open(exchangeFolder(scratch, 'receiver'));
      await showWorkspace();
      await action('作品ZIPを取り込む');
      await until(find.text('作品ZIPを登録しました。'));
      expect(find.text('作品ZIPを登録しました。'), findsOneWidget);
      final received = (await workspace.scan()).projects[a]!;
      expect(
        inventorySyntheticEditorProject(received.root, a).sha256,
        beforeExport,
      );
      await openDocument(a);
      expect(editor().controller.text, edited);
      expect(editor().store.template, setting);
      expect(
        editor().store.resolveTargetStore((
          document: 'd2',
          anchor: 'anchor',
          project: b,
        )),
        isNull,
      );
      await enterEditorText(tester, input, '別の検証領域で再編集');
      await action('保存');
      expect(editor().store.document('d1')['body'], '別の検証領域で再編集');
      await list();
      files.input = source;
      await action('保全した旧DBを確認');
      await action('旧SQLiteを選ぶ');
      await until(field);
      expect(editor().store.project, isNull);
      expect(editor().controller.text, firstBody);
      await list();
      expect((await workspace.scan()).active, a);
      expect(await source.readAsBytes(), original);
    } finally {
      await closeEditor();
      workspace.close();
      await scratch.delete(recursive: true);
    }
  });
}

class _FixtureFiles implements WorkspaceFiles {
  _FixtureFiles(this.input, this.output);
  File input;
  final File output;
  String? inventory;
  bool denyWrite = false;
  bool cancelNextRead = false;

  @override
  Future<T?> read<T>(
    Future<T> Function(File) consume, {
    bool zip = false,
  }) async {
    if (cancelNextRead) {
      cancelNextRead = false;
      return null;
    }
    return consume(input);
  }

  @override
  Future<bool> write(
    String filename,
    Future<EditorProjectExchange> Function() build,
  ) async {
    if (denyWrite) throw const FileSystemException('試験用の書き込み拒否');
    final archive = await build();
    inventory = archive.inventorySha256;
    if (Platform.isWindows) {
      await writeWindowsProjectExchange(archive, output);
    } else {
      await output.writeAsBytes(archive.bytes, flush: true);
    }
    return true;
  }
}
