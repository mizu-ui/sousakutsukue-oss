import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/reference_store.dart' show referenceSchema;
import 'package:mvp/store.dart' show decorationSchema;
import 'package:sqlite3/sqlite3.dart';

import '../tool/src/sqlite_audit.dart';
import 'fixtures/sqlite_audit_fixture.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('sqlite-audit-test-'));
  tearDown(() => root.deleteSync(recursive: true));

  Iterable<String> codes(SqliteInventory result) =>
      result.issues.map((issue) => issue.code);

  Iterable<String> names() =>
      root.listSync().map((entry) => entry.uri.pathSegments.last).toList()
        ..sort();

  void expectField(AuditComparison result, String table, String field) {
    expect(result.passed, isFalse);
    expect(
      result.differences.any(
        (item) => item.table == table && item.column == field,
      ),
      isTrue,
    );
  }

  for (final version in [1, 2, 3]) {
    test(
      'inventories v$version without changing source or its directory',
      () async {
        final file = syntheticDatabase(root, 'schema.db', version: version);
        final contents = file.readAsBytesSync();
        final modified = file.lastModifiedSync();
        final directory = names().toList();
        final result = await inspectSqlite(file);
        expect(result.isValid, isTrue, reason: result.issues.toString());
        expect(result.schemaVersion, version);
        expect(result.applicationId, 0x4e4f564c);
        expect(result.counts, containsPair('works', 3));
        expect(result.counts, containsPair('documents', 2));
        expect(result.counts, containsPair('folders', 2));
        expect(result.counts, containsPair('deleted_works', 1));
        expect(result.counts, containsPair('deleted_folders', 1));
        expect(result.counts, containsPair('revisions', 4));
        expect(result.counts, containsPair('conflicting_drafts', 1));
        expect(
          result.counts['revision_decoration_items'],
          version >= 2 ? 1 : 0,
        );
        expect(result.counts['revision_anchors'], version == 3 ? 1 : 0);
        expect(result.counts['cross_work_links'], version == 3 ? 2 : 0);
        expect(result.counts['unresolved_links'], 0);
        expect(
          codes(result),
          containsAll(['conflicting_draft', 'extra_legacy_columns_preserved']),
        );
        expect(
          result.records['revisions']!.values.map((record) => record['body']),
          containsAll([
            'null',
            'text:${sha256.convert([])}',
            'text:${sha256.convert(utf8.encode(firstBody))}',
          ]),
        );
        expect(result.records['legacy_raw'], hasLength(1));
        expect(
          () => result.records['revisions']!.clear(),
          throwsUnsupportedError,
        );
        expect(file.readAsBytesSync(), contents);
        expect(file.lastModifiedSync(), modified);
        expect(names(), directory);
      },
    );
  }

  test(
    'classifies empty, non-SQLite and unsupported version or app ID',
    () async {
      final empty = File.fromUri(root.uri.resolve('empty.db'))..createSync();
      final fake = File.fromUri(root.uri.resolve('fake.db'))
        ..writeAsStringSync('no database');
      expect(codes(await inspectSqlite(empty)), ['empty_file']);
      expect(codes(await inspectSqlite(fake)), ['invalid_sqlite_header']);
      final unsupported = syntheticDatabase(root, 'future.db');
      changeDatabase(unsupported, (db) => db.execute('PRAGMA user_version=4'));
      final version = await inspectSqlite(unsupported);
      expect(version.complete, isFalse);
      expect(codes(version), ['unsupported_schema_version']);
      changeDatabase(
        unsupported,
        (db) => db.execute('PRAGMA application_id=123'),
      );
      expect(codes(await inspectSqlite(unsupported)), [
        'unsupported_application_id',
      ]);
    },
  );

  test(
    'rejects actual WAL input without creating or changing sidecars',
    () async {
      final file = syntheticDatabase(root, 'wal.db');
      final writer = sqlite3.open(file.path);
      try {
        writer.execute('PRAGMA journal_mode=WAL');
        writer.execute("UPDATE works SET name='合成更新' WHERE id='w1'");
        final existing = names().toList();
        expect(existing, containsAll(['wal.db-wal', 'wal.db-shm']));
        final files = {
          for (final name in existing)
            name: File.fromUri(root.uri.resolve(name)).readAsBytesSync(),
        };
        expect(codes(await inspectSqlite(file)), ['sidecar_present']);
        expect(names(), existing);
        for (final entry in files.entries) {
          expect(
            File.fromUri(root.uri.resolve(entry.key)).readAsBytesSync(),
            entry.value,
          );
        }
      } finally {
        writer.close();
      }
      expect(codes(await inspectSqlite(file)), ['unsupported_journal_header']);
    },
  );

  test('rejects an outstanding rollback journal and leaves the write transaction intact', () async {
    final file = syntheticDatabase(root, 'rollback.db');
    final writer = sqlite3.open(file.path);
    try {
      writer.execute('BEGIN IMMEDIATE');
      writer.execute("UPDATE works SET name='未決' WHERE id='w1'");
      final journal = File.fromUri(root.uri.resolve('rollback.db-journal'));
      expect(journal.existsSync(), isTrue);
      final contents = journal.readAsBytesSync();
      final primary = file.readAsBytesSync();
      expect(codes(await inspectSqlite(file)), ['sidecar_present']);
      expect(journal.readAsBytesSync(), contents);
      expect(file.readAsBytesSync(), primary);
      expect(writer.autocommit, isFalse);
      writer.execute('ROLLBACK');
    } finally {
      writer.close();
    }
  });

  test(
    'rejects additional schema objects including a future project column',
    () async {
      final file = syntheticDatabase(root, 'unknown.db');
      changeDatabase(
        file,
        (db) => db.execute('ALTER TABLE works ADD COLUMN project_id TEXT'),
      );
      final result = await inspectSqlite(file);
      expect(result.complete, isFalse);
      expect(codes(result), ['unsupported_schema_objects']);
    },
  );

  test(
    'reports foreign-key violations and cycles without intake mutation',
    () async {
      final file = syntheticDatabase(root, 'invalid-tree.db');
      changeDatabase(file, (db) {
        db.execute('PRAGMA foreign_keys=OFF');
        db.execute("UPDATE nodes SET parent='f1',position=2 WHERE id='f1'");
        db.execute("UPDATE nodes SET work='missing' WHERE id='d2'");
      });
      final bytes = file.readAsBytesSync();
      final result = await inspectSqlite(file);
      expect(result.isValid, isFalse);
      expect(
        codes(result),
        containsAll(['foreign_key_violation', 'node_cycle']),
      );
      expect(file.readAsBytesSync(), bytes);
    },
  );

  test('does not accept invalid JSON or unknown decoration fields', () async {
    final file = syntheticDatabase(root, 'json.db');
    changeDatabase(file, (db) {
      db.execute("UPDATE revision_decoration SET payload='['");
      db.execute('UPDATE draft_decoration SET payload=?', [
        jsonEncode([
          {
            'id': 'same',
            'kind': 'future',
            'start': 0,
            'end': 1,
            'anchor': '猫',
            'reading': null,
            'status': 'active',
          },
        ]),
      ]);
    });
    final report = await inspectSqlite(file);
    expect(
      codes(report),
      containsAll([
        'invalid_or_noncanonical_json',
        'unsupported_decoration_json',
      ]),
    );
    expect(compareSqliteInventories(report, report).passed, isFalse);
  });

  test('rejects duplicate JSON keys and detects invalid UTF-8 and actual BLOB payload', () async {
    final file = syntheticDatabase(root, 'encoding.db');
    changeDatabase(file, (db) {
      db.execute(
        "UPDATE revisions SET body=CAST(X'FF' AS TEXT) WHERE doc='d1' AND rev=1",
      );
      db.execute("UPDATE drafts SET body=X'4142' WHERE id='old'");
      db.execute('UPDATE legacy_raw SET data=?', ['{"id":12,"id":12}']);
    });
    final result = await inspectSqlite(file);
    expect(result.isValid, isFalse);
    expect(
      codes(result),
      containsAll([
        'invalid_utf8',
        'invalid_column_type',
        'invalid_or_noncanonical_json',
      ]),
    );
  });

  test(
    'distinguishes dangling anchors from duplicate stable reference IDs',
    () async {
      final file = syntheticDatabase(root, 'references.db');
      changeDatabase(
        file,
        (db) => db.execute("DELETE FROM revision_reference WHERE id='anchor'"),
      );
      final missing = await inspectSqlite(file);
      expect(missing.isValid, isTrue);
      expect(missing.counts['unresolved_links'], 2);
      expect(
        missing.issues
            .where((issue) => issue.code == 'missing_target_anchor')
            .length,
        2,
      );
      changeDatabase(
        file,
        (db) => db.execute(
          "INSERT INTO revision_reference VALUES ('d2',0,'link','another',NULL,NULL,0,2,'同じ','active')",
        ),
      );
      final duplicate = await inspectSqlite(file);
      expect(duplicate.isValid, isFalse);
      expect(codes(duplicate), contains('duplicate_reference_id'));
    },
  );

  test(
    'allows one logical reference ID across snapshots of its own document only',
    () async {
      final result = await inspectSqlite(syntheticDatabase(root, 'stable.db'));
      expect(result.isValid, isTrue);
      final file = syntheticDatabase(root, 'null-key.db');
      changeDatabase(
        file,
        (db) => db.execute(
          "INSERT INTO works VALUES (NULL,'x',3,0),(NULL,'x',4,0)",
        ),
      );
      expect(codes(await inspectSqlite(file)), contains('invalid_column_type'));
    },
  );

  test('unknown legacy rows and unknown settings block a false pass', () async {
    final file = syntheticDatabase(root, 'legacy.db');
    changeDatabase(file, (db) {
      db.execute(
        "INSERT INTO legacy_raw VALUES ('request','future_table',99,NULL,'{}')",
      );
      db.execute("INSERT INTO settings VALUES ('unknown','opaque')");
    });
    final result = await inspectSqlite(file);
    expect(result.isValid, isFalse);
    expect(result.records['legacy_raw'], hasLength(2));
    expect(
      codes(result),
      containsAll(['unsupported_legacy_record', 'unknown_setting']),
    );
    expect(compareSqliteInventories(result, result).passed, isFalse);
  });

  test('identical logical DBs pass even when their paths differ', () async {
    final before = syntheticDatabase(root, 'before.db');
    final copy = before.copySync(
      File.fromUri(root.uri.resolve('after.db')).path,
    );
    final comparison = compareSqliteInventories(
      await inspectSqlite(before),
      await inspectSqlite(copy),
    );
    expect(comparison.passed, isTrue);
  });

  test('rejects one-character differences, BOM, NUL, CRLF, spaces and normalization', () async {
    final original = syntheticDatabase(root, 'original.db');
    final before = await inspectSqlite(original);
    for (final body in [
      firstBody.replaceFirst('猫', '犬'),
      '\ufeff$firstBody',
      '$firstBody\u0000',
      firstBody.replaceAll('\r\n', '\n'),
      firstBody.replaceAll(' ', ''),
      firstBody.replaceAll('か\u3099', 'が'),
    ]) {
      final changed = original.copySync(
        File.fromUri(root.uri.resolve('changed.db')).path,
      );
      changeDatabase(
        changed,
        (db) => db.execute(
          'UPDATE revisions SET body=? WHERE doc=? AND rev=?',
          [body, 'd1', 2],
        ),
      );
      expectField(
        compareSqliteInventories(before, await inspectSqlite(changed)),
        'revisions',
        'body',
      );
    }
    final changed = original.copySync(
      File.fromUri(root.uri.resolve('changed.db')).path,
    );
    changeDatabase(
      changed,
      (db) =>
          db.execute("UPDATE revisions SET body='' WHERE doc='d1' AND rev=0"),
    );
    expectField(
      compareSqliteInventories(before, await inspectSqlite(changed)),
      'revisions',
      'body',
    );
  });

  test('detects a missing historical revision and any changes to drafts and references', () async {
    final source = syntheticDatabase(root, 'source.db');
    final before = await inspectSqlite(source);
    final target = source.copySync(
      File.fromUri(root.uri.resolve('target.db')).path,
    );
    changeDatabase(target, (db) {
      db.execute("DELETE FROM revisions WHERE doc='d1' AND rev=0");
      db.execute("UPDATE drafts SET body='競合内容の変更' WHERE id='old'");
      db.execute("UPDATE nodes SET position=4 WHERE id='f1'");
      db.execute(
        "UPDATE revision_reference SET target_anchor=NULL WHERE id='link'",
      );
      db.execute(
        "UPDATE draft_reference SET status='needsReview' WHERE id='link'",
      );
      db.execute("UPDATE revision_decoration SET payload='[]'");
      db.execute(r"UPDATE legacy_raw SET data=json_set(data,'$.version',5)");
    });
    final result = compareSqliteInventories(
      before,
      await inspectSqlite(target),
    );
    expect(result.passed, isFalse);
    expect(
      result.differences.any(
        (issue) => issue.code == 'record_missing' && issue.table == 'revisions',
      ),
      isTrue,
    );
    for (final (table, field) in [
      ('drafts', 'body'),
      ('nodes', 'position'),
      ('revision_reference', 'target_anchor'),
      ('draft_reference', 'status'),
      ('revision_decoration', 'payload'),
      ('legacy_raw', 'data'),
    ]) {
      expectField(result, table, field);
    }
  });

  test(
    'an explicit extension accepts only the supplied previously absent setting',
    () async {
      final source = syntheticDatabase(root, 'source.db', version: 1);
      final before = await inspectSqlite(source);
      final dest = source.copySync(
        File.fromUri(root.uri.resolve('dest.db')).path,
      );
      const expected = (
        key: 'project_id',
        value: 'ab46a0b7-1147-4be6-ad15-89f18b9fa920',
      );
      changeDatabase(
        dest,
        (db) => db.execute('INSERT INTO settings VALUES (?,?)', [
          expected.key,
          expected.value,
        ]),
      );
      final after = await inspectSqlite(dest);
      expect(compareSqliteInventories(before, after).passed, isFalse);
      final result = compareSqliteInventories(
        before,
        after,
        expectedNewSettings: [expected],
      );
      expect(result.passed, isTrue);
      expect(result.accepted.single.table, 'settings');
      expect(
        compareSqliteInventories(
          before,
          before,
          expectedNewSettings: [expected],
        ).passed,
        isFalse,
      );
      expect(
        compareSqliteInventories(
          after,
          after,
          expectedNewSettings: [expected],
        ).passed,
        isFalse,
      );
      changeDatabase(
        dest,
        (db) => db.execute(
          "UPDATE settings SET value='wrong' WHERE key='project_id'",
        ),
      );
      expect(
        compareSqliteInventories(
          before,
          await inspectSqlite(dest),
          expectedNewSettings: [expected],
        ).passed,
        isFalse,
      );
    },
  );

  test(
    'known version upgrade is explicit and does not permit new content',
    () async {
      final original = syntheticDatabase(root, 'legacy.db', version: 1);
      final v1 = await inspectSqlite(original);
      final upgraded = original.copySync(
        File.fromUri(root.uri.resolve('upgraded.db')).path,
      );
      changeDatabase(upgraded, (db) {
        db.execute(decorationSchema);
        db.execute(referenceSchema);
        db.execute('PRAGMA user_version=3');
      });
      final v3 = await inspectSqlite(upgraded);
      expect(compareSqliteInventories(v1, v3).passed, isFalse);
      expect(
        compareSqliteInventories(v1, v3, allowKnownVersionUpgrade: true).passed,
        isTrue,
      );
      changeDatabase(
        upgraded,
        (db) => db.execute("UPDATE works SET deleted=1 WHERE id='w1'"),
      );
      expectField(
        compareSqliteInventories(
          v1,
          await inspectSqlite(upgraded),
          allowKnownVersionUpgrade: true,
        ),
        'works',
        'deleted',
      );
    },
  );

  test(
    'resolved draft anchors follow the version that would open in the app',
    () async {
      final file = syntheticDatabase(root, 'draft-anchor.db');
      changeDatabase(file, (db) {
        db.execute('DELETE FROM revision_reference WHERE id=?', ['anchor']);
        db.execute(
          "INSERT INTO drafts VALUES ('dest','d2',0,'同じ見出し','current')",
        );
        db.execute(
          "INSERT INTO draft_reference VALUES ('dest','anchor','名前',NULL,NULL,0,2,'同じ','active')",
        );
      });
      expect((await inspectSqlite(file)).counts['unresolved_links'], 0);
      changeDatabase(
        file,
        (db) => db.execute(
          "UPDATE draft_reference SET status='needsReview' WHERE id='anchor'",
        ),
      );
      final reviewed = await inspectSqlite(file);
      expect(reviewed.isValid, isTrue);
      expect(codes(reviewed), contains('unavailable_target_anchor'));
    },
  );
}
