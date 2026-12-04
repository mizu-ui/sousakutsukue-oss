import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/store.dart' show applicationId, schema;
import 'package:sqlite3/sqlite3.dart';

import '../tool/src/sqlite_audit.dart';
import 'fixtures/sqlite_audit_fixture.dart';

const library = 'c7a91ba1-84c0-4430-aebc-27f2558cecd1';
const otherLibrary = 'a1206d28-d51e-4406-ac06-24dc71138b28';
const operation = 'eb97263a-3b71-45b4-a043-07b2b7ec4765';
const otherOperation = '5afc9921-cf8e-4ba6-bdda-119deddc43a2';

void main() {
  late Directory scratch;
  late Directory root;
  late File source;

  setUp(() async {
    scratch = await Directory.systemTemp.createTemp(
      'synthetic-publication-test-',
    );
    root = await folder(scratch, 'repository').create();
    source = syntheticDatabase(scratch, 'source.sqlite');
  });
  tearDown(() => scratch.delete(recursive: true));

  for (final phase in PublicationCheckpoint.values) {
    test('強制終了して再開 ${phase.name}', () async {
      final sourceHash = await hash(source);
      final sourceTime = await source.lastModified();
      await killAt(
        source,
        root,
        phase,
        whilePaused: phase == PublicationCheckpoint.beforeStage
            ? () async {
                final locked = await rebuildSyntheticCatalog(root);
                expect(locked.issues.map((issue) => issue.code), [
                  'publication_busy',
                ]);
              }
            : null,
      );
      final published = folder(root, 'published/$operation');
      final stage = folder(root, '.staging/$operation');
      final expectedMap = readIntent(stage)['projects'];
      final moved = phase.index >= PublicationCheckpoint.afterPublish.index;
      final registered =
          phase.index >= PublicationCheckpoint.afterRegistration.index;
      expect(published.existsSync(), moved);
      if (phase == PublicationCheckpoint.duringManifest) {
        final attempt = stage.listSync().whereType<Directory>().single;
        expect(file(attempt, 'complete.json.tmp').lengthSync(), greaterThan(0));
        expect(file(attempt, 'complete.json').existsSync(), isFalse);
      }
      if (phase == PublicationCheckpoint.beforePublish) {
        final attempt = stage.listSync().whereType<Directory>().single;
        expect(file(attempt, 'complete.json').existsSync(), isTrue);
      }
      expect(file(root, 'catalog.sqlite').existsSync(), registered);
      if (registered) expect(catalogProjects(root), hasLength(3));
      if (!moved) {
        final interim = await rebuildSyntheticCatalog(root);
        expect(interim.issues, isEmpty);
        expect(interim.projects, isEmpty);
        expect(catalogProjects(root), isEmpty);
      }
      final priorFiles = moved ? await dbHashes(published) : null;
      final recovered = await publish(source, root);
      expect(readComplete(recovered)['projects'], expectedMap);
      expect(published.parent.listSync().whereType<Directory>(), hasLength(1));
      expect(stage.existsSync(), isFalse);

      final rows = catalogProjects(root);
      expect(
        rows.map((row) => row['work']),
        unorderedEquals(['w1', 'w2', 'w3']),
      );
      for (final row in rows) {
        final project = file(root, row['path'] as String);
        expect(
          read(
            project,
            'SELECT project FROM migration_metadata',
          ).single['project'],
          row['project'],
        );
      }
      if (priorFiles != null) expect(await dbHashes(recovered), priorFiles);
      final recoveredHashes = await dbHashes(recovered);
      expect((await publish(source, root)).path, recovered.path);
      expect(await dbHashes(recovered), recoveredHashes);
      expect(await hash(source), sourceHash);
      expect(await source.lastModified(), sourceTime);
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  test('台帳を削除・破損しても共有来歴と未解決リンクを再発見', () async {
    changeDatabase(source, (db) {
      db.execute(
        "INSERT INTO settings VALUES ('legacy_warnings:request','[\"共有警告\"]')",
      );
      db.execute(
        "UPDATE revision_reference SET target_doc='absent' WHERE id='link'",
      );
    });
    final batch = await publish(source, root);
    final originalHashes = await dbHashes(batch);
    final catalog = file(root, 'catalog.sqlite');
    final expected = catalogProjects(root).map((row) => row.values).toList();
    final before = await hash(source);

    for (final damage in ['delete', 'corrupt']) {
      if (damage == 'delete') {
        await catalog.delete();
      } else {
        await catalog.writeAsString('not SQLite');
      }
      final recovered = await rebuildSyntheticCatalog(root);
      expect(recovered.issues, isEmpty);
      expect(catalogProjects(root).map((row) => row.values), expected);
      final w1 = recovered.projects.singleWhere((item) => item.work == 'w1');
      final w2 = recovered.projects.singleWhere((item) => item.work == 'w2');
      final archive = file(root, w1.provenancePath);
      expect(
        read(archive, 'SELECT id,result FROM import_receipt').single.values,
        ['request', '["w1","w2"]'],
      );
      expect(
        read(archive, 'SELECT source,request FROM normal_import').single.values,
        [oldFingerprint, 'request'],
      );
      final route = read(
        archive,
        "SELECT members FROM row_map WHERE source_table='normal_import'",
      ).single;
      expect(
        jsonDecode(route['members'] as String),
        unorderedEquals([w1.project, w2.project]),
      );
      expect(
        read(
          archive,
          "SELECT value FROM settings WHERE key='legacy_warnings:request'",
        ).single['value'],
        '["共有警告"]',
      );
      expect(
        read(
          file(root, w1.path),
          'SELECT target_doc,target_project,target_warning FROM revision_reference',
        ).single.values,
        ['absent', null, 'missing_target_document'],
      );
      expect(await dbHashes(batch), originalHashes);
      expect(await hash(source), before);
    }
  });

  test('同じ操作の差し替え、新しい操作での二重公開、UUID衝突を拒否', () async {
    final batch = await publish(source, root);
    final before = await dbHashes(batch);
    final snapshot = catalogProjects(root).map((row) => row.values).toList();
    final mapped = readComplete(batch)['projects'] as Map<String, dynamic>;
    final other = minimalDatabase(scratch, 'other.sqlite', 'different');
    final collision = minimalDatabase(scratch, 'collision.sqlite', 'w1');

    final changes = [
      (
        input: source,
        op: otherOperation,
        lib: library,
        map: null,
        code: 'source_library_conflict',
      ),
      (
        input: source,
        op: otherOperation,
        lib: otherLibrary,
        map: null,
        code: 'source_snapshot_conflict',
      ),
      (
        input: collision,
        op: otherOperation,
        lib: otherLibrary,
        map: null,
        code: 'legacy_id_conflict',
      ),
      (
        input: other,
        op: otherOperation,
        lib: otherLibrary,
        map: {'different': mapped['w1'] as String},
        code: 'project_uuid_conflict',
      ),
      (
        input: other,
        op: operation,
        lib: library,
        map: null,
        code: 'migration_plan_rejected',
      ),
    ];
    for (final change in changes) {
      final denied = await publishSyntheticMigration(
        change.input,
        root,
        operation: change.op,
        library: change.lib,
        projectIds: change.map,
      );
      expect(denied.issues.map((issue) => issue.code), [change.code]);
      expect(denied.passed, isFalse);
      expect(await dbHashes(batch), before);
      expect(catalogProjects(root).map((row) => row.values), snapshot);
    }
    expect(publishedCount(root), 1);
  });

  test('中断時の元ハッシュ・操作種別・UUID写像を固定', () async {
    await killAt(source, root, PublicationCheckpoint.beforePublish);
    final stage = folder(root, '.staging/$operation');
    final stored = readIntent(stage);
    final map = (stored['projects'] as Map<String, dynamic>)
        .cast<String, String>();
    final differentMap = {...map, 'w1': map['w2']!, 'w2': map['w1']!};
    final wrongMap = await publishSyntheticMigration(
      source,
      root,
      operation: operation,
      library: library,
      projectIds: differentMap,
    );
    expect(wrongMap.issues.single.code, 'operation_identity_mismatch');
    final wrongLibrary = await publishSyntheticMigration(
      source,
      root,
      operation: operation,
      library: otherLibrary,
    );
    expect(wrongLibrary.issues.single.code, 'operation_identity_mismatch');
    changeDatabase(
      source,
      (db) => db.execute("UPDATE works SET name='changed' WHERE id='w2'"),
    );
    final wrongHash = await publishSyntheticMigration(
      source,
      root,
      operation: operation,
      library: library,
    );
    expect(wrongHash.issues.single.code, 'operation_identity_mismatch');
    expect(readIntent(stage), stored);
    expect(publishedCount(root), 0);
  }, timeout: const Timeout(Duration(minutes: 2)));

  for (final space in [true, false]) {
    test(space ? 'DB書込時の容量不足を注入して再試行' : '台帳の権限拒否を注入して再試行', () async {
      final first = await publish(source, root);
      final before = await dbHashes(first);
      final originalHash = await hash(source);
      final other = minimalDatabase(scratch, 'other.sqlite', 'different');
      final code = Platform.isWindows ? (space ? 112 : 5) : (space ? 28 : 13);
      final failed = await publishSyntheticMigration(
        other,
        root,
        operation: otherOperation,
        library: otherLibrary,
        onCheckpoint: (phase) async {
          if (phase ==
              (space
                  ? PublicationCheckpoint.firstDatabase
                  : PublicationCheckpoint.duringRegistration)) {
            throw FileSystemException(
              'injected write error',
              root.path,
              OSError('injected', code),
            );
          }
        },
      );
      expect(failed.passed, isFalse);
      expect(
        failed.issues.single.code,
        space
            ? 'stage_generation_failed'
            : 'catalog_write_failed_access_denied',
      );
      if (space) {
        expect(
          failed.issues.single.details.single.code,
          'destination_write_failed_no_space',
        );
      }
      expect(publishedCount(root), space ? 1 : 2);
      expect(catalogProjects(root), hasLength(3));
      expect(await dbHashes(first), before);

      final recovered = await publishSyntheticMigration(
        other,
        root,
        operation: otherOperation,
        library: otherLibrary,
      );
      expect(recovered.issues, isEmpty);
      expect(catalogProjects(root), hasLength(4));
      expect(publishedCount(root), 2);
      expect(await dbHashes(first), before);
      expect(await hash(source), originalHash);
    });
  }

  test('照合済みDBの変更をマニフェスト作成前に検出', () async {
    final rejected = await publishSyntheticMigration(
      source,
      root,
      operation: operation,
      library: library,
      onCheckpoint: (phase) async {
        if (phase == PublicationCheckpoint.duringComparison) {
          final attempt = folder(
            root,
            '.staging/$operation',
          ).listSync().whereType<Directory>().single;
          changeDatabase(
            file(attempt, 'library.sqlite'),
            (db) => db.execute('DELETE FROM import_receipt'),
          );
        }
      },
    );
    expect(rejected.issues.single.code, 'sealed_database_changed');
    expect(publishedCount(root), 0);
    expect((await rebuildSyntheticCatalog(root)).projects, isEmpty);
    expect(await publish(source, root), isNotNull);
  });

  test('登録後の破損を最終再オープンで検出し、登録を撤回', () async {
    final rejected = await publishSyntheticMigration(
      source,
      root,
      operation: operation,
      library: library,
      onCheckpoint: (phase) async {
        if (phase == PublicationCheckpoint.beforeReopen) {
          final batch = folder(root, 'published/$operation');
          await file(batch, 'library.sqlite').writeAsString('damaged');
        }
      },
    );
    expect(
      rejected.issues.map((issue) => issue.code),
      contains('publication_changed_during_registration'),
    );
    expect(publishedCount(root), 1);
    expect(catalogProjects(root), isEmpty);
  });

  for (final corruption in ['database', 'manifest', 'valid edit']) {
    test('破損・変更された一式を再登録せず保存物を保護 $corruption', () async {
      final first = await publish(source, root);
      final goodSource = minimalDatabase(
        scratch,
        'another.sqlite',
        'different',
      );
      final good = await publishSyntheticMigration(
        goodSource,
        root,
        operation: otherOperation,
        library: otherLibrary,
      );
      expect(good.issues, isEmpty);
      final goodHashes = await dbHashes(good.directory!);
      final editPath = projectIn(first, 'w1');
      final damaged = corruption == 'manifest'
          ? file(first, 'complete.json')
          : editPath;
      if (corruption == 'valid edit') {
        changeDatabase(
          editPath,
          (db) => db.execute("UPDATE revisions SET body='新しい編集' WHERE rev=2"),
        );
      } else {
        await damaged.writeAsString('broken');
      }
      final changedHash = await hash(damaged);
      final rebuilt = await rebuildSyntheticCatalog(root);
      expect(rebuilt.passed, isFalse);
      expect(rebuilt.issues.single.operation, operation);
      expect(rebuilt.projects.single.work, 'different');
      expect(catalogProjects(root).single['work'], 'different');
      final refused = await publishSyntheticMigration(
        source,
        root,
        library: library,
        operation: operation,
      );
      expect(refused.passed, isFalse);
      expect(await hash(damaged), changedHash);
      expect(await dbHashes(good.directory!), goodHashes);
      if (corruption == 'valid edit') {
        expect(
          read(
            editPath,
            'SELECT body FROM revisions WHERE rev=2',
          ).single['body'],
          '新しい編集',
        );
      }
    });
  }

  test('台帳なしの作品DBは手元の原稿・参照を読めるが共有来歴不足を報告', () async {
    changeDatabase(
      source,
      (db) => db.execute('''
      INSERT INTO revision_reference VALUES
        ('d1',2,'local-anchor','目印',NULL,NULL,0,1,'猫','active'),
        ('d1',2,'local-link',NULL,'d1','local-anchor',0,1,'猫','active');
      INSERT INTO draft_reference VALUES
        ('open','local-anchor','目印',NULL,NULL,0,1,'猫','active');
    '''),
    );
    final published = await publish(source, root);
    final solo = await projectIn(
      published,
      'w1',
    ).copy(file(scratch, 'portable.sqlite').path);
    await file(root, 'catalog.sqlite').delete();
    final local = await inspectStandaloneSyntheticProject(solo);
    expect(local.issues, isEmpty);
    expect(local.status, StandaloneProjectStatus.sharedHistoryRequired);
    expect(local.missingRequests, ['request']);
    expect(
      read(
        solo,
        'SELECT body FROM revisions ORDER BY rev',
      ).map((row) => row['body']),
      [null, '', firstBody],
    );
    expect(read(solo, 'SELECT COUNT(*) AS n FROM drafts').single['n'], 2);
    expect(
      read(solo, 'SELECT COUNT(*) AS n FROM revision_decoration').single['n'],
      1,
    );
    expect(
      read(
        solo,
        '''
      SELECT a.name FROM revision_reference l JOIN draft_reference a
        ON l.target_anchor=a.id AND l.target_project=?
      WHERE l.id='local-link'
    ''',
        [local.project],
      ).single['name'],
      '目印',
    );
    expect(read(solo, 'SELECT id FROM works').single['id'], 'w1');
    final other = await inspectStandaloneSyntheticProject(
      projectIn(published, 'w3'),
    );
    expect(other.status, StandaloneProjectStatus.localContent);
    changeDatabase(
      solo,
      (db) => db.execute("DELETE FROM draft_reference WHERE id='local-anchor'"),
    );
    final broken = await inspectStandaloneSyntheticProject(solo);
    expect(broken.status, StandaloneProjectStatus.invalid);
    expect(broken.issues.single.code, 'invalid_internal_link');
  });

  test('既存のデータフォルダに初期化しない', () async {
    final original = await source.copy(file(root, 'unrelated.sqlite').path);
    final bytes = await hash(original);
    final result = await publishSyntheticMigration(
      source,
      root,
      operation: operation,
      library: library,
    );
    expect(result.issues.single.code, 'publication_root_not_empty');
    expect(root.listSync().single.path, original.path);
    expect(await hash(original), bytes);
  });
}

Future<void> killAt(
  File source,
  Directory root,
  PublicationCheckpoint phase, {
  Future<void> Function()? whilePaused,
}) async {
  final worker = await Process.start(dartSdkExecutable(), [
    'run',
    'test/fixtures/project_publication_worker.dart',
    source.path,
    root.path,
    operation,
    library,
    phase.name,
  ]);
  int? actualPid;
  var errors = '';
  final stderrDone = worker.stderr
      .transform(utf8.decoder)
      .forEach((chunk) => errors += chunk);
  final reached = Completer<int>();
  final stdoutDone = worker.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .forEach((line) {
        final fields = line.split(' ');
        if (fields.length == 3 &&
            fields[0] == 'CHECKPOINT' &&
            fields[1] == phase.name) {
          reached.complete(int.parse(fields[2]));
        }
      });
  unawaited(
    worker.exitCode.then((status) async {
      await stderrDone;
      if (!reached.isCompleted)
        reached.completeError(
          StateError('Worker ended early ($status) $errors'),
        );
    }),
  );
  try {
    actualPid = await reached.future.timeout(const Duration(seconds: 75));
    await whilePaused?.call();
    expect(Process.killPid(actualPid, ProcessSignal.sigkill), isTrue);
    actualPid = null;
    expect(
      await worker.exitCode.timeout(const Duration(seconds: 15)),
      isNot(0),
    );
    await Future.wait([stdoutDone, stderrDone]);
  } finally {
    if (actualPid != null) Process.killPid(actualPid, ProcessSignal.sigkill);
    worker.kill(ProcessSignal.sigkill);
  }
}

String dartSdkExecutable() {
  var directory = File(Platform.resolvedExecutable).parent;
  final executable = Platform.isWindows ? 'dart.exe' : 'dart';
  while (true) {
    final candidate = file(directory, 'dart-sdk/bin/$executable');
    if (candidate.existsSync()) return candidate.path;
    if (directory.path == directory.parent.path) break;
    directory = directory.parent;
  }
  return executable;
}

Directory folder(Directory parent, String name) =>
    Directory.fromUri(parent.uri.resolve('$name/'));
File file(Directory parent, String name) =>
    File.fromUri(parent.uri.resolve(name));

Future<String> hash(File input) async =>
    sha256.convert(await input.readAsBytes()).toString();

Map<String, dynamic> readIntent(Directory stage) =>
    jsonDecode(file(stage, 'intent.json').readAsStringSync())
        as Map<String, dynamic>;
Map<String, dynamic> readComplete(Directory batch) =>
    (jsonDecode(file(batch, 'complete.json').readAsStringSync())
            as Map<String, dynamic>)['intent']
        as Map<String, dynamic>;

File projectIn(Directory batch, String work) => file(
  batch,
  '${(readComplete(batch)['projects'] as Map)[work]}/project.sqlite',
);

Future<Map<String, String>> dbHashes(Directory batch) async => {
  for (final entry in batch.listSync(recursive: true).whereType<File>())
    entry.path: await hash(entry),
};

int publishedCount(Directory root) =>
    folder(root, 'published').listSync().length;

Future<Directory> publish(File source, Directory root) async {
  final result = await publishSyntheticMigration(
    source,
    root,
    library: library,
    operation: operation,
  );
  expect(result.issues, isEmpty);
  expect(result.passed, isTrue);
  return result.directory!;
}

ResultSet catalogProjects(Directory root) =>
    read(file(root, 'catalog.sqlite'), 'SELECT * FROM projects ORDER BY work');

ResultSet read(File file, String query, [List<Object?> parameters = const []]) {
  final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
  try {
    return db.select(query, parameters);
  } finally {
    db.close();
  }
}

File minimalDatabase(Directory root, String name, String work) {
  final output = file(root, name);
  final db = sqlite3.open(output.path);
  try {
    db.execute(schema);
    db.execute('PRAGMA application_id=$applicationId; PRAGMA user_version=1');
    db.execute('INSERT INTO works VALUES (?, ?, 0, 0)', [work, '追加作品']);
  } finally {
    db.close();
  }
  return output;
}
