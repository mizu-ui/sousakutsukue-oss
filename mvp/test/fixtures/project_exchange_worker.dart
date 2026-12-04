import 'dart:io';

import '../../tool/src/sqlite_audit.dart';
import 'project_exchange_fixture.dart';

Future<void> main(List<String> args) async {
  switch (args) {
    case ['seed', final directory, final output]:
      final seed = await seedExchange(Directory(directory));
      await writeWindowsProjectExchange(seed.archive, File(output));
      stdout.writeln(seed.archive.project);
    case ['check', final directory, final input]:
      final result = await importWindowsProjectExchange(
        Directory(directory),
        File(input),
      );
      stdout.writeln(
        'CHECKED ${result.status.name} ${result.project} ${result.omissions}',
      );
    case ['import', final directory, final input]:
      await importWindowsProjectExchange(
        Directory(directory),
        File(input),
        onCheckpoint: pause,
      );
    case ['export', final directory, final id, final output]:
      final package = await buildMigratedProjectExchange(
        Directory(directory),
        operation: exchangeOperation,
        project: id,
      );
      await writeWindowsProjectExchange(
        package,
        File(output),
        onCheckpoint: pause,
      );
    default:
      throw ArgumentError('Unknown exchange fixture command');
  }
}

Future<void> pause(ExchangeCheckpoint current) async {
  if (current != ExchangeCheckpoint.extracting &&
      current != ExchangeCheckpoint.externalWriting)
    return;
  stdout.writeln('CHECKPOINT $pid');
  await stdout.flush();
  await stdin.first;
}
