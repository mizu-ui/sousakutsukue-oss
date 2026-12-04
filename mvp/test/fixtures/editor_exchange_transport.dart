import 'dart:convert';
import 'dart:io';

import '../../tool/src/sqlite_audit.dart';
import 'project_exchange_fixture.dart';

Future<void> main(List<String> args) async {
  final [mode, directory, path] = args;
  final root = Directory(directory);
  final file = File(path);
  if (mode == 'seed') {
    final seed = await seedExchange(
      await exchangeFolder(root, 'seed').create(),
      configure: useEditorDates,
    );
    final editing = await exchangeFolder(root, 'editing').create();
    final result = await importEditorProjectExchangeStream(
      editing,
      Stream.value(seed.archive.bytes),
    );
    final id = result.project!.project;
    final store = openSyntheticEditorProject(editing, id);
    try {
      store.setSetting('work', 'w1');
      store.setSetting('document', 'd1');
      store.save(
        'windows',
        'd1',
        2,
        'Windowsで作成した交換原稿😀',
        manuscriptReferences: const [],
      );
      final archive = await buildEditedProjectExchange(editing, id);
      await writeWindowsProjectExchange(archive, file);
      stdout.writeln(
        jsonEncode({
          'project': id,
          'ticket': archive.project.ticket,
          'inventory': archive.inventorySha256,
        }),
      );
    } finally {
      store.close();
    }
  } else if (mode == 'check') {
    final result = await importWindowsEditorProjectExchange(root, file);
    final project = result.project!;
    final store = openSyntheticEditorProject(root, project.project);
    try {
      if (store.document('d1')['body'] != '別の領域で続きを保存😀' ||
          store.template.join(',') != '本文,交換用設定') {
        throw StateError('Android edit was not restored');
      }
      stdout.writeln(
        jsonEncode({
          'imported': result.status.name,
          'project': project.project,
          'ticket': project.ticket,
          'inventory': inventorySyntheticEditorProject(
            root,
            project.project,
          ).sha256,
        }),
      );
    } finally {
      store.close();
    }
  } else {
    throw ArgumentError.value(mode);
  }
}
