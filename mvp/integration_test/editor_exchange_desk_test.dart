import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/project_exchange_fixture.dart';
import '../test/test_text_input.dart';
import '../tool/src/sqlite_audit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('実画面で編集した形式2 ZIPから別領域で再編集', (tester) async {
    final android = Platform.isAndroid;
    final externalSaf =
        android && const bool.fromEnvironment('EDITOR_EXCHANGE_SAF');
    final cache = android
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final temp = await cache.createTemp('editor-exchange-desk-');
    final first = await exchangeFolder(temp, 'edit').create();
    final restored = await exchangeFolder(temp, 'restored').create();

    Future<void> close() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }

    Future<void> save() async {
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
    }

    final field = find.byType(ManuscriptField);
    final input = find.bySubtype<EditableText>();
    editor() => tester.widget<ManuscriptField>(field).manuscript;

    try {
      final Stream<List<int>> incoming;
      if (externalSaf) {
        final zip = exchangeFile(cache, 'exchange-in.zip');
        await waitForSaf(zip);
        incoming = zip.openRead();
      } else {
        final seed = await seedExchange(
          await exchangeFolder(temp, 'seed').create(),
          configure: useEditorDates,
        );
        incoming = Stream.value(seed.archive.bytes);
      }
      final receipt = await importEditorProjectExchangeStream(first, incoming);
      expect(receipt.status, ExchangeImportStatus.imported);
      final project = receipt.project!;
      final id = project.project;
      final store = openSyntheticEditorProject(first, id);
      store.setSetting('work', project.work);
      store.setSetting('document', 'd1');
      if (externalSaf)
        expect(store.document('d1')['body'], 'Windowsで作成した交換原稿😀');
      await tester.pumpWidget(
        NovelApp(
          Library.editorProject(
            first,
            ProjectStoreScope()..register(store),
            id,
          ),
        ),
      );
      await tester.pumpAndSettle();

      const body = '作品交換で保存した本文\n海《うみ》《《波》》😀';
      await enterEditorText(tester, input, body);
      await save();
      final location = TextRange(
        start: body.indexOf('海'),
        end: body.indexOf('海') + 1,
      );
      editor().setReference(name: '交換先でも使う目印', selection: location);
      final anchor = editor().references.last.id;
      editor().setReference(
        target: (document: 'd1', anchor: anchor, project: id),
        selection: location,
      );
      store.setTemplate(['本文', '交換用設定']);
      await tester.pump();
      await save();
      expect(store.document('d1')['body'], body);
      final frozen = inventorySyntheticEditorProject(first, id);
      final zip = await buildEditedProjectExchange(first, id);
      expect(zip.inventorySha256, frozen.sha256);
      await close();

      final returned = android
          ? await importEditorProjectExchangeStream(
              restored,
              Stream.value(zip.bytes),
            )
          : await restoreThroughWindows(restored, zip, temp);
      expect(returned.status, ExchangeImportStatus.imported);
      expect(returned.omissions.single.request, 'request');
      expect(
        inventorySyntheticEditorProject(restored, id).sha256,
        frozen.sha256,
      );
      final reopened = openSyntheticEditorProject(restored, id);
      expect(reopened.template, ['本文', '交換用設定']);
      await tester.pumpWidget(
        NovelApp(
          Library.editorProject(
            restored,
            ProjectStoreScope()..register(reopened),
            id,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(editor().controller.text, body);
      expect(editor().reference(anchor)!.range.anchor, '海');
      expect(
        editor().references.where((ref) => ref.target?.project == id),
        hasLength(1),
      );
      await enterEditorText(tester, input, '別の領域で続きを保存😀');
      await save();
      expect(reopened.document('d1')['body'], '別の領域で続きを保存😀');

      if (externalSaf) {
        final next = await buildEditedProjectExchange(restored, id);
        await exchangeFile(
          cache,
          'exchange-out.zip',
        ).writeAsBytes(next.bytes, flush: true);
        final marker = exchangeFile(cache, 'exchange-saf-written');
        await waitForSaf(marker);
        expect(
          await marker.readAsString(),
          sha256.convert(next.bytes).toString(),
        );
      }
      await close();
      await exchangeFile(restored, 'project-catalog.json').delete();
      expect(
        (await rebuildUnifiedProjectCatalog(restored)).projects.single.ticket,
        greaterThan(project.ticket),
      );
    } finally {
      await close();
      await temp.delete(recursive: true);
    }
  });
}

Future<EditorExchangeReceipt> restoreThroughWindows(
  Directory root,
  EditorProjectExchange zip,
  Directory temp,
) async {
  final file = exchangeFile(temp, Uri.encodeComponent('編集済み原稿.zip'));
  await writeWindowsProjectExchange(zip, file);
  return importWindowsEditorProjectExchange(root, file);
}

Future<void> waitForSaf(File file) async {
  for (var i = 0; i < 180; i++) {
    if (await file.exists()) return;
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  fail('SAF probe did not provide ${file.uri.pathSegments.last}');
}
