import 'dart:io';

import '../../tool/src/sqlite_audit.dart';

Future<void> main(List<String> args) async {
  final [source, root, operation, library, checkpointName] = args;
  final checkpoint = PublicationCheckpoint.values.byName(checkpointName);
  final result = await publishSyntheticMigration(
    File(source),
    Directory(root),
    operation: operation,
    library: library,
    onCheckpoint: (current) async {
      if (current == checkpoint) {
        stdout.writeln('CHECKPOINT ${current.name} $pid');
        await stdout.flush();
        await stdin.first;
      }
    },
  );
  if (!result.passed) {
    stderr.writeln(result.issues);
    exitCode = 1;
  }
}
