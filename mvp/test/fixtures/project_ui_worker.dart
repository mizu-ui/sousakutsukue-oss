import 'dart:io';

import '../../tool/project_ui_workspace.dart';
import '../../tool/src/sqlite_audit.dart';
import 'project_exchange_fixture.dart';
import 'sqlite_audit_fixture.dart';

Future<void> main(List<String> args) async {
  if (args.length == 2 && args.first == 'seed') {
    final directory = Directory(args[1]);
    await directory.create();
    final source = syntheticDatabase(directory, 'sample.db');
    changeDatabase(source, useEditorDates);
    stdout.writeln(source.path);
    return;
  }
  final workspace = ProjectUiWorkspace.open(Directory(args[0]));
  final source = File(args[1]);
  final point = args[2];
  void pause(String name) {
    if (point != name) return;
    File(args[3]).writeAsStringSync('$pid', flush: true);
    stdin.readLineSync();
  }

  try {
    await workspace.migrate(
      await workspace.preview(source),
      directConversionCheckpoint: () => pause('directConversion'),
      publicationCheckpoint: (PublicationCheckpoint value) async =>
          pause(value.name),
      checkpoint: (WorkspaceMigrationPoint value) async => pause(value.name),
    );
  } finally {
    workspace.close();
  }
}
