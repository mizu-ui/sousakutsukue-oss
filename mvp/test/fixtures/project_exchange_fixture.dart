import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../../tool/src/sqlite_audit.dart';
import 'sqlite_audit_fixture.dart';

const exchangeLibrary = 'c7a91ba1-84c0-4430-aebc-27f2558cecd1';
const exchangeOperation = 'eb97263a-3b71-45b4-a043-07b2b7ec4765';
const privateOtherText = '別作品・原稿・同梱禁止・9a42';
const privateSharedWarning = '共有警告・他作品固有・同梱禁止・d691';
const privateSharedRaw = '共有原値・同梱禁止・24c5';

Directory exchangeFolder(Directory parent, String path) =>
    Directory.fromUri(parent.uri.resolve('$path/'));

File exchangeFile(Directory parent, String path) =>
    File.fromUri(parent.uri.resolve(path));

Future<
  ({
    ProjectExchangeArchive archive,
    Directory published,
    Directory root,
    File source,
  })
>
seedExchange(
  Directory temp, {
  String library = exchangeLibrary,
  void Function(Database)? configure,
}) async {
  final source = syntheticDatabase(temp, 'source.sqlite');
  changeDatabase(source, (db) {
    db.execute("UPDATE revisions SET body=body||? WHERE doc='d2'", [
      privateOtherText,
    ]);
    db.execute("INSERT INTO settings VALUES ('legacy_warnings:request',?)", [
      '["$privateSharedWarning"]',
    ]);
    db.execute(
      "INSERT INTO legacy_raw VALUES ('request','android_metadata',0,NULL,?)",
      ['{"locale":"$privateSharedRaw"}'],
    );
    db.execute('''
      INSERT INTO revision_reference VALUES
        ('d1',2,'local',NULL,'d1',NULL,0,1,'猫','active'),
        ('d1',2,'missing',NULL,'unknown-doc',NULL,0,1,'猫','active');
    ''');
    configure?.call(db);
  });
  final root = await exchangeFolder(temp, 'migration').create();
  final published = await publishSyntheticMigration(
    source,
    root,
    operation: exchangeOperation,
    library: library,
  );
  if (!published.passed) throw StateError(published.issues.toString());
  final catalog = await rebuildSyntheticCatalog(root);
  final project = catalog.projects.singleWhere((entry) => entry.work == 'w1');
  final archive = await buildMigratedProjectExchange(
    root,
    operation: exchangeOperation,
    project: project.project,
  );
  return (
    archive: archive,
    published: published.directory!,
    root: root,
    source: source,
  );
}

File installedDatabase(Directory root, ExchangeProject project) => exchangeFile(
  root,
  'exchanged/${project.project}/generations/${project.generation.toString().padLeft(8, '0')}/project.sqlite',
);

void useEditorDates(Database db) {
  db.execute("UPDATE drafts SET updated='2020-01-01T00:00:00.000Z'");
}
