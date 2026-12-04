import 'dart:convert';
import 'dart:io';

import 'package:mvp/library.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../tool/src/sqlite_audit.dart';
import 'project_exchange_fixture.dart';
import 'sqlite_audit_fixture.dart';

Future<void> main(List<String> args) async {
  if (args case ['legacy', final directory]) {
    final root = Directory(directory);
    final library = await Library.start(root);
    final old = syntheticDatabase(root, 'forbidden.db', version: 2);
    changeDatabase(old, (db) {
      db.execute('PRAGMA foreign_keys=OFF');
      db.execute(
        "INSERT INTO nodes VALUES ('orphan','missing',NULL,'invalid','folder',0,0)",
      );
    });
    var switchRejected = false;
    try {
      await library.open('forbidden.db');
    } on FormatException {
      switchRejected = true;
    } finally {
      library.close();
    }
    final db = sqlite3.open(old.path, mode: OpenMode.readOnly);
    final version = db.select('PRAGMA user_version').single.values.single;
    db.close();
    final empty = await exchangeFolder(root, 'empty').create();
    await exchangeFile(
      empty,
      Uri.encodeComponent('執筆.db'),
    ).create(exclusive: true);
    var emptyRejected = false;
    try {
      (await Library.start(empty)).close();
    } on LibraryStartupFailure {
      emptyRejected = true;
    }
    stdout.writeln(
      jsonEncode({
        'switchRejected': switchRejected,
        'version': version,
        'emptyRejected': emptyRejected,
      }),
    );
    return;
  }

  final [mode, root, parameter, signal] = args;
  void pause() {
    File(signal).writeAsStringSync('$pid', flush: true);
    stdin.readLineSync();
  }

  switch (mode) {
    case 'export':
      await buildEditedProjectExchange(
        Directory(root),
        parameter,
        checkpoint: (point) async {
          if (point == EditorExportPoint.snapshotPinned) pause();
        },
      );
    case 'import':
      await importEditorProjectExchangeStream(
        Directory(root),
        File(parameter).openRead(),
        onCheckpoint: (point) async {
          if (point == ExchangeCheckpoint.extracting) pause();
        },
      );
    default:
      throw ArgumentError.value(mode);
  }
}
