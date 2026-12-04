import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../tool/src/sqlite_audit.dart';
import 'fixtures/sqlite_audit_fixture.dart';

const library = 'c7a91ba1-84c0-4430-aebc-27f2558cecd1';
const otherLibrary = 'a1206d28-d51e-4406-ac06-24dc71138b28';
const duplicateWork = '80fc4675-5456-4a99-8edd-7b76585ebc02';

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('project-migration-test-');
  });
  tearDown(() => root.delete(recursive: true));

  for (final version in [1, 2, 3]) {
    test('版 $version の全件と元ファイルを保全', () async {
      final source = syntheticDatabase(root, 'source.sqlite', version: version);
      const body = '\uFEFF先頭\u0000\r\n結合か\u3099😀\n 末尾 ';
      changeDatabase(source, (db) {
        db.execute("UPDATE nodes SET deleted=1 WHERE id='d2'");
        db.execute("UPDATE revisions SET body=? WHERE doc='d1' AND rev=1", [
          body,
        ]);
      });
      final original = await source.readAsBytes();
      final modified = await source.lastModified();
      final (plan, batch) = await split(source, root);

      expect(plan.projects.keys, unorderedEquals(['w1', 'w2', 'w3']));
      expect(plan.projects.values.toSet(), hasLength(3));
      expect(plan.projects.values, everyElement(matches(r'^[0-9a-f-]{36}$')));
      expect(
        (await compareProjectDatabases(source, batch, plan)).issues,
        isEmpty,
      );
      expect(await source.readAsBytes(), original);
      expect(await source.lastModified(), modified);
      expect(root.listSync(), hasLength(2));
      final project = projectFile(batch, plan, 'w1');
      expect(
        read(
          project,
          'SELECT hex(body) AS body FROM revisions ORDER BY rev',
        ).map((row) => row['body']),
        [
          '',
          for (final value in [body, firstBody])
            utf8
                .encode(value)
                .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
                .join()
                .toUpperCase(),
        ],
      );
      expect(
        read(
          project,
          'SELECT body IS NULL AS nil FROM revisions WHERE rev=0',
        ).single['nil'],
        1,
      );
      expect(
        read(
          projectFile(batch, plan, 'w3'),
          'SELECT id,deleted FROM works',
        ).single.values,
        ['w3', 1],
      );
      expect(
        read(
          projectFile(batch, plan, 'w2'),
          'SELECT deleted FROM nodes',
        ).single['deleted'],
        1,
      );
      expect(
        read(
          project,
          'SELECT source_sha256 FROM migration_metadata',
        ).single['source_sha256'],
        sha256.convert(original).toString(),
      );
      if (version == 3) {
        expect(
          read(
            project,
            'SELECT target_warning FROM revision_reference',
          ).single['target_warning'],
          'unavailable_target_document',
        );
      }
    });
  }

  test('作品内・作品間・履歴・下書きの参照と未解決の宛先を保持', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    changeDatabase(
      source,
      (db) => db.execute('''
      INSERT INTO revision_reference VALUES
        ('d1',2,'internal',NULL,'d1',NULL,0,1,'猫','active'),
        ('d1',2,'unresolved',NULL,'missing','anchor',0,1,'猫','active'),
        ('d1',1,'historical',NULL,'d2','anchor',0,1,'猫','rangeLost')
    '''),
    );
    final (plan, batch) = await split(source, root);
    final project = projectFile(batch, plan, 'w1');
    final revision = {
      for (final row in read(project, 'SELECT * FROM revision_reference'))
        row['id']: row,
    };
    expect(revision['link']!['target_project'], plan.projects['w2']);
    expect(revision['link']!['target_warning'], isNull);
    expect(revision['internal']!['target_project'], plan.projects['w1']);
    expect(revision['historical']!['target_project'], plan.projects['w2']);
    expect(revision['historical']!['status'], 'rangeLost');
    expect(revision['unresolved']!['target_doc'], 'missing');
    expect(revision['unresolved']!['target_anchor'], 'anchor');
    expect(revision['unresolved']!['target_project'], isNull);
    expect(
      revision['unresolved']!['target_warning'],
      'missing_target_document',
    );
    expect(
      read(project, 'SELECT target_project FROM draft_reference').single.values,
      [plan.projects['w2']],
    );
    expect(
      read(
        projectFile(batch, plan, 'w2'),
        'SELECT id,start,end,quote FROM revision_reference',
      ).single.values,
      ['anchor', 0, 2, '同じ'],
    );
  });

  test('来歴DBとプロジェクトだけから共有取込と選択設定を再構成', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    changeDatabase(source, (db) {
      db.execute(
        "INSERT INTO settings VALUES ('legacy_warnings:request','[\"警告\"]')",
      );
      db.execute('INSERT INTO legacy_raw VALUES (?,?,?,?,?)', [
        'request',
        'android_metadata',
        0,
        null,
        '{"locale":"ja_JP"}',
      ]);
      for (final request in ['single', 'pending']) {
        db.execute('INSERT INTO import_intent VALUES (?,?)', [
          request,
          jsonEncode([1, oldFingerprint, 'copy']),
        ]);
      }
      db.execute("INSERT INTO import_receipt VALUES ('single','[\"w3\"]')");
    });
    final (plan, batch) = await split(source, root);
    final archive = File.fromUri(batch.uri.resolve('library.sqlite'));
    final reconstructed = sqlite3.openInMemory();
    try {
      reconstructed.execute(
        'CREATE TABLE catalog(work TEXT PRIMARY KEY, project TEXT, library TEXT)',
      );
      for (final entity in batch.listSync().whereType<Directory>()) {
        final file = File.fromUri(entity.uri.resolve('project.sqlite'));
        final owner = read(
          file,
          'SELECT work,project,library FROM migration_metadata',
        ).single;
        reconstructed.execute(
          'INSERT INTO catalog VALUES (?,?,?)',
          owner.values,
        );
      }
      final receipt = read(
        archive,
        "SELECT result FROM import_receipt WHERE id='request'",
      ).single;
      final works = (jsonDecode(receipt['result'] as String) as List)
          .cast<String>();
      final projects = [
        for (final work in works)
          reconstructed.select(
            'SELECT project FROM catalog WHERE work=? AND library=?',
            [work, library],
          ).single['project'],
      ];
      expect(projects, [plan.projects['w1'], plan.projects['w2']]);
      expect(
        read(archive, 'SELECT source,request FROM normal_import').single.values,
        [oldFingerprint, 'request'],
      );
      expect(
        read(
          archive,
          "SELECT id FROM import_intent WHERE id='pending'",
        ).single['id'],
        'pending',
      );
      expect(
        read(
          archive,
          'SELECT source_table,target,data FROM legacy_raw',
        ).single.values,
        ['android_metadata', null, '{"locale":"ja_JP"}'],
      );
      expect(
        read(
          archive,
          "SELECT value FROM settings WHERE key='document'",
        ).single['value'],
        'd1',
      );
      expect(
        read(
          archive,
          "SELECT value FROM settings WHERE key='legacy_warnings:request'",
        ).single['value'],
        '["警告"]',
      );
      final route = read(
        archive,
        "SELECT scope,project,members FROM row_map WHERE source_table='normal_import'",
      ).single;
      expect(route['scope'], 'shared');
      expect(route['project'], isNull);
      expect(jsonDecode(route['members'] as String), unorderedEquals(projects));
      for (final work in works) {
        final project = projectFile(batch, plan, work);
        expect(
          read(project, 'SELECT request FROM project_import').single['request'],
          'request',
        );
        expect(read(project, 'SELECT id FROM import_receipt'), isEmpty);
      }
      expect(
        read(
          projectFile(batch, plan, 'w1'),
          'SELECT target FROM legacy_raw',
        ).single['target'],
        'd1',
      );
      expect(
        read(
          projectFile(batch, plan, 'w3'),
          'SELECT id FROM import_receipt',
        ).single['id'],
        'single',
      );
      expect(
        (await compareProjectDatabases(source, batch, plan)).passed,
        isTrue,
      );
    } finally {
      reconstructed.close();
    }
  });

  final corruptions = [
    (
      sql: "DELETE FROM nodes WHERE id='deleted'",
      table: 'nodes',
      code: 'record_missing',
    ),
    (
      sql: "DELETE FROM revisions WHERE doc='d1' AND rev=0",
      table: 'revisions',
      code: 'record_missing',
    ),
    (
      sql: "DELETE FROM drafts WHERE id='old'",
      table: 'drafts',
      code: 'record_missing',
    ),
    (
      sql: "UPDATE revision_reference SET target_doc='d1' WHERE id='link'",
      table: 'revision_reference',
      code: 'field_changed',
    ),
    (
      sql: "UPDATE revision_reference SET target_project=NULL WHERE id='link'",
      table: 'revision_reference',
      code: 'wrong_link_project',
    ),
    (
      sql: "UPDATE revision_reference SET start=1 WHERE id='link'",
      table: 'revision_reference',
      code: 'field_changed',
    ),
    (
      sql: "UPDATE revision_decoration SET payload='[]'",
      table: 'revision_decoration',
      code: 'field_changed',
    ),
    (
      sql: "UPDATE migration_metadata SET project='wrong'",
      table: 'migration_metadata',
      code: 'mapping_field_changed',
    ),
  ];
  for (final corruption in corruptions) {
    test(corruption.sql, () async {
      final source = syntheticDatabase(root, 'source.sqlite');
      final (plan, batch) = await split(source, root);
      changeDatabase(
        projectFile(batch, plan, 'w1'),
        (db) => db.execute(corruption.sql),
      );
      final failure = await compareProjectDatabases(source, batch, plan);
      expect(failure.passed, isFalse);
      expect(
        failure.issues,
        contains(
          predicate<MigrationIssue>(
            (issue) =>
                issue.code == corruption.code &&
                issue.table == corruption.table &&
                issue.record != null,
          ),
        ),
      );
    });
  }

  test('全行が揃っていても誤配属を拒否し、重複も検出', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    final (plan, batch) = await split(source, root);
    final first = projectFile(batch, plan, 'w1');
    final second = projectFile(batch, plan, 'w2');
    final original = read(first, 'SELECT * FROM legacy_raw').single;
    changeDatabase(
      second,
      (db) => db.execute(
        'INSERT INTO legacy_raw VALUES (?,?,?,?,?)',
        original.values,
      ),
    );
    expect(
      issueCodes(await compareProjectDatabases(source, batch, plan)),
      contains('duplicate_across_destinations'),
    );
    changeDatabase(first, (db) => db.execute('DELETE FROM legacy_raw'));
    final relocated = await compareProjectDatabases(source, batch, plan);
    expect(issueCodes(relocated), ['wrong_record_project']);
    expect(relocated.issues.single.project, plan.projects['w2']);
  });

  test('写像の欠落と共有メンバーの改変を拒否', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    final (plan, batch) = await split(source, root);
    final archive = File.fromUri(batch.uri.resolve('library.sqlite'));
    changeDatabase(archive, (db) {
      db.execute("DELETE FROM work_map WHERE work='w2'");
      db.execute(
        "UPDATE row_map SET members='[]' WHERE source_table='normal_import'",
      );
    });
    expect(
      issueCodes(await compareProjectDatabases(source, batch, plan)),
      containsAll(['missing_mapping_record', 'mapping_field_changed']),
    );
  });

  test('異なる元ライブラリの同一UUIDと未解決宛先の候補を検出', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    final peer = syntheticDatabase(root, 'peer.sqlite', version: 2);
    for (final input in [source, peer]) {
      changeDatabase(
        input,
        (db) => db.execute('INSERT INTO works VALUES (?,?,?,0)', [
          duplicateWork,
          '同名',
          3,
        ]),
      );
    }
    changeDatabase(
      source,
      (db) => db.execute(
        "UPDATE revision_reference SET target_doc='foreign' WHERE id='link'",
      ),
    );
    changeDatabase(peer, (db) {
      db.execute(
        "INSERT INTO nodes VALUES ('foreign','w2',NULL,'同名','document',10,0)",
      );
      db.execute("INSERT INTO documents VALUES ('foreign',0)");
      db.execute(
        "INSERT INTO revisions VALUES ('foreign',0,'同じ見出し','created')",
      );
    });
    final other = await planSyntheticMigration(peer, library: otherLibrary);
    expect(other.passed, isTrue);
    final plan = await planSyntheticMigration(
      source,
      library: library,
      otherLibraries: [other],
    );
    expect(plan.passed, isFalse);
    final key = sha256
        .convert(utf8.encode(jsonEncode([duplicateWork])))
        .toString();
    expect(
      plan.issues,
      contains(
        predicate<MigrationIssue>(
          (issue) =>
              issue.code == 'ambiguous_legacy_id' &&
              issue.record == key &&
              issue.peerLibrary == otherLibrary,
        ),
      ),
    );
    expect(
      plan.issues.map((issue) => issue.code),
      contains('ambiguous_external_target'),
    );
    expect((await splitSyntheticDatabase(source, plan, root)).batch, isNull);
  });

  test('確定済みUUIDを再利用し、不完全・重複写像は拒否', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    final (original, batch) = await split(source, root);
    final recovered = await planSyntheticMigration(
      source,
      library: library,
      projectIds: original.projects,
    );
    expect(
      (await compareProjectDatabases(source, batch, recovered)).passed,
      isTrue,
    );
    for (final invalid in [
      {...original.projects}..remove('w2'),
      {...original.projects, 'w2': original.projects['w1']!},
      {...original.projects, 'unknown': original.projects['w1']!},
    ]) {
      final plan = await planSyntheticMigration(
        source,
        library: library,
        projectIds: invalid,
      );
      expect(
        plan.issues.map((issue) => issue.code),
        contains('invalid_project_mapping'),
      );
      expect((await splitSyntheticDatabase(source, plan, root)).batch, isNull);
    }
  });

  test('共有取込の本体とプロジェクトDBファイルの欠落を検出', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    final (plan, batch) = await split(source, root);
    final archive = File.fromUri(batch.uri.resolve('library.sqlite'));
    changeDatabase(archive, (db) => db.execute('DELETE FROM import_receipt'));
    await projectFile(batch, plan, 'w3').delete();
    final result = await compareProjectDatabases(source, batch, plan);
    expect(
      result.issues,
      contains(
        predicate<MigrationIssue>(
          (issue) =>
              issue.code == 'record_missing' && issue.table == 'import_receipt',
        ),
      ),
    );
    expect(
      result.issues,
      contains(
        predicate<MigrationIssue>(
          (issue) =>
              issue.code == 'not_regular_file' &&
              issue.project == plan.projects['w3'],
        ),
      ),
    );
  });

  test('所属不能の原値と警告を保持し分割を拒否', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    changeDatabase(source, (db) {
      db.execute(
        "INSERT INTO settings VALUES ('legacy_warnings:orphan','[\"元の値\"]')",
      );
      db.execute("UPDATE import_receipt SET result='[\"w2\"]'");
    });
    final before = await source.readAsBytes();
    final plan = await planSyntheticMigration(source, library: library);
    expect(
      plan.issues.map((issue) => issue.code),
      everyElement('unclassified_record'),
    );
    expect(plan.unclassified, hasLength(2));
    expect(
      plan.unclassified.values.map((row) => row['value']),
      contains('["元の値"]'),
    );
    expect((await splitSyntheticDatabase(source, plan, root)).passed, isFalse);
    expect(await source.readAsBytes(), before);
    expect(root.listSync(), hasLength(1));
  });

  test('不正ヘッダーと構造違反を拒否', () async {
    final bad = File.fromUri(root.uri.resolve('bad.sqlite'))
      ..writeAsStringSync('invalid');
    final plan = await planSyntheticMigration(bad, library: library);
    expect(plan.passed, isFalse);
    expect(plan.sourceIssues.single.code, 'invalid_sqlite_header');
    final source = syntheticDatabase(root, 'source.sqlite');
    changeDatabase(
      source,
      (db) => db.execute('ALTER TABLE works ADD COLUMN unexpected TEXT'),
    );
    final unsupported = await planSyntheticMigration(source, library: library);
    expect(unsupported.passed, isFalse);
    expect(unsupported.sourceIssues.single.code, 'unsupported_schema_objects');
  });

  test('書込途中のSQLiteエラーでステージを破棄し既存物を保持', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    final existing = File.fromUri(root.uri.resolve('existing.sqlite'))
      ..writeAsStringSync('existing');
    final before = await source.readAsBytes();
    final plan = await planSyntheticMigration(source, library: library);
    final failed = await splitSyntheticDatabase(
      source,
      plan,
      root,
      injectWriteFailure: (db, project) {
        if (project == plan.projects['w2']) {
          db.execute("INSERT INTO project_import VALUES (NULL)");
        }
      },
    );
    expect(failed.batch, isNull);
    expect(issueCodes(failed.verification), ['destination_write_failed']);
    expect(failed.verification.issues.single.project, plan.projects['w2']);
    expect(await source.readAsBytes(), before);
    expect(await existing.readAsString(), 'existing');
    expect(root.listSync(), hasLength(2));
    expect((await splitSyntheticDatabase(source, plan, root)).passed, isTrue);
  });

  test('生成物の破損と元ファイル差し替えを個別に拒否', () async {
    final source = syntheticDatabase(root, 'source.sqlite');
    final (plan, batch) = await split(source, root);
    await projectFile(batch, plan, 'w3').writeAsString('corrupted');
    final corrupt = await compareProjectDatabases(source, batch, plan);
    expect(issueCodes(corrupt), contains('invalid_sqlite_header'));
    expect(corrupt.issues.first.project, plan.projects['w3']);
    changeDatabase(
      source,
      (db) => db.execute("UPDATE works SET name='changed' WHERE id='w1'"),
    );
    expect(issueCodes(await compareProjectDatabases(source, batch, plan)), [
      'source_changed',
    ]);
  });
}

Future<(MigrationPlan, Directory)> split(File source, Directory root) async {
  final plan = await planSyntheticMigration(source, library: library);
  expect(plan.issues, isEmpty, reason: plan.sourceIssues.toString());
  final result = await splitSyntheticDatabase(source, plan, root);
  expect(result.verification.issues, isEmpty);
  expect(result.passed, isTrue);
  return (plan, result.batch!);
}

File projectFile(Directory batch, MigrationPlan plan, String work) =>
    File.fromUri(batch.uri.resolve('${plan.projects[work]}/project.sqlite'));

ResultSet read(File file, String query) {
  final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
  try {
    return db.select(query);
  } finally {
    db.close();
  }
}

List<String> issueCodes(MigrationVerification result) =>
    result.issues.map((issue) => issue.code).toList();
