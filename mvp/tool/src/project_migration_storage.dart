part of 'sqlite_audit.dart';

const _formatVersion = 1;
const _projectApplicationId = 0x53545052; // STPR
const _archiveApplicationId = 0x53544c42; // STLB
const _archiveTables = {
  'settings',
  'import_intent',
  'import_receipt',
  'normal_import',
  'legacy_raw',
};

const _metadata = _Table(
  'migration_metadata',
  ['library'],
  ['library', 'source_sha256', 'source_version', 'project', 'work'],
  integers: {'source_version'},
  nullable: {'project', 'work'},
);
const _workMap = _Table('work_map', ['work'], ['work', 'project']);
const _rowMap = _Table(
  'row_map',
  ['source_table', 'source_key'],
  ['source_table', 'source_key', 'scope', 'project', 'members'],
  nullable: {'project'},
);
const _projectImports = _Table('project_import', ['request'], ['request']);

const _localConstraints = {
  'nodes':
      'UNIQUE(work,id), FOREIGN KEY(work) REFERENCES works(id), '
      'FOREIGN KEY(work,parent) REFERENCES nodes(work,id)',
  'documents':
      'FOREIGN KEY(id) REFERENCES nodes(id), '
      'FOREIGN KEY(id,head) REFERENCES revisions(doc,rev)',
  'revisions': 'FOREIGN KEY(doc) REFERENCES documents(id)',
  'drafts': 'FOREIGN KEY(doc,base) REFERENCES revisions(doc,rev)',
  'revision_decoration': 'FOREIGN KEY(doc,rev) REFERENCES revisions(doc,rev)',
  'draft_decoration': 'FOREIGN KEY(draft) REFERENCES drafts(id)',
  'revision_reference': 'FOREIGN KEY(doc,rev) REFERENCES revisions(doc,rev)',
  'draft_reference': 'FOREIGN KEY(draft) REFERENCES drafts(id)',
};

_Table _destinationTable(_Table table) {
  if (!_referenceTables.contains(table.name)) return table;
  return _Table(
    table.name,
    table.key,
    [...table.columns, 'target_project', 'target_warning'],
    integers: table.integers,
    nullable: {...table.nullable, 'target_project', 'target_warning'},
  );
}

Iterable<_Table> _migrationTables(bool archive) sync* {
  yield _metadata;
  if (archive) {
    yield _workMap;
    yield _rowMap;
  } else {
    yield _projectImports;
  }
  for (final table in _tables) {
    if (!archive || _archiveTables.contains(table.name)) {
      yield _destinationTable(table);
    }
  }
}

void _createMigrationSchema(Database db, {required bool archive}) {
  db.execute('''
    PRAGMA application_id=${archive ? _archiveApplicationId : _projectApplicationId};
    PRAGMA user_version=$_formatVersion;
  ''');
  for (final table in _migrationTables(archive)) {
    final columns = [
      for (final column in table.columns)
        '"$column" ${table.integers.contains(column) ? 'INTEGER' : 'TEXT'}'
            '${table.nullable.contains(column) ? '' : ' NOT NULL'}',
      'PRIMARY KEY(${table.key.join(',')})',
      if (_localConstraints[table.name] case final constraints?) constraints,
    ];
    db.execute('CREATE TABLE "${table.name}" (${columns.join(', ')}) STRICT');
  }
  if (!archive) {
    db.execute('''
      CREATE UNIQUE INDEX sibling_order ON nodes(work,coalesce(parent,''),position);
      CREATE INDEX reference_target
        ON revision_reference(target_project,target_doc,target_anchor);
      CREATE INDEX draft_reference_target
        ON draft_reference(target_project,target_doc,target_anchor);
    ''');
  }
}

class _MigrationBucket {
  _MigrationBucket(this.work, this.project);

  final String? work;
  final String? project;
  final generated = <String, List<_Values>>{};
  final originals = <String, List<_Values>>{};

  bool get archive => project == null;

  File file(Directory batch) => archive
      ? File.fromUri(batch.uri.resolve('library.sqlite'))
      : File.fromUri(batch.uri.resolve('$project/project.sqlite'));

  void add(Map<String, List<_Values>> tables, String table, _Values row) =>
      tables.putIfAbsent(table, () => []).add(row);
}

Map<String?, _MigrationBucket> _buckets(MigrationPlan plan) {
  final buckets = {
    null: _MigrationBucket(null, null),
    for (final MapEntry(key: work, value: project) in plan._projects.entries)
      project: _MigrationBucket(work, project),
  };
  final archive = buckets[null]!;
  for (final bucket in buckets.values) {
    bucket.add(bucket.generated, _metadata.name, {
      'library': plan.library,
      'source_sha256': plan._source.digest.toString(),
      'source_version': plan._source.inventory.schemaVersion,
      'project': bucket.project,
      'work': bucket.work,
    });
  }
  for (final MapEntry(key: work, value: project) in plan._projects.entries) {
    archive.add(archive.generated, _workMap.name, {
      'work': work,
      'project': project,
    });
  }
  for (final MapEntry(key: request, value: projects)
      in plan._requestProjects.entries) {
    for (final project in projects) {
      final bucket = buckets[project]!;
      bucket.add(bucket.generated, _projectImports.name, {'request': request});
    }
  }
  for (final MapEntry(key: record, value: route) in plan._routes.entries) {
    archive.add(archive.generated, _rowMap.name, {
      'source_table': record.table,
      'source_key': record.key,
      'scope': route.scope.name,
      'project': route.owner,
      'members': jsonEncode(route.members),
    });
    final bucket = buckets[route.owner]!;
    final link = plan._links[record];
    bucket.add(bucket.originals, record.table, {
      ...plan._source.rows[record]!,
      if (link != null) ...{
        'target_project': link.project,
        'target_warning': link.warning,
      },
    });
  }
  return buckets;
}

class MigrationVerification {
  MigrationVerification._(Iterable<MigrationIssue> issues)
    : issues = List.unmodifiable(issues);

  final List<MigrationIssue> issues;
  bool get passed => issues.isEmpty;
}

class SyntheticMigrationResult {
  SyntheticMigrationResult._(this.batch, this.verification);

  final Directory? batch;
  final MigrationVerification verification;
  bool get passed => batch != null && verification.passed;
}

MigrationIssue _migrationIssue(
  String code, {
  String? project,
  String? table,
  String? record,
  String? column,
}) => (
  code: code,
  project: project,
  peerLibrary: null,
  table: table,
  record: record,
  column: column,
);

/// Writes only to a fresh synthetic-test directory under [parent].
/// The callback is for injecting a failure inside the destination transaction.
Future<SyntheticMigrationResult> splitSyntheticDatabase(
  File source,
  MigrationPlan plan,
  Directory parent, {
  void Function(Database, String?)? injectWriteFailure,
}) async {
  return _splitSyntheticDatabase(
    source,
    plan,
    parent,
    injectWriteFailure: injectWriteFailure,
  );
}

Future<SyntheticMigrationResult> _splitSyntheticDatabase(
  File source,
  MigrationPlan plan,
  Directory parent, {
  void Function(Database, String?)? injectWriteFailure,
  Future<void> Function(String?)? whileWriting,
  Future<void> Function()? duringComparison,
  void Function(String?, Digest)? comparedDatabase,
}) async {
  if (!plan.passed) {
    return SyntheticMigrationResult._(
      null,
      MigrationVerification._(plan.issues),
    );
  }

  Directory? stage;
  String? writingProject;
  var operation = 'stage_creation_failed';
  final issues = <MigrationIssue>[];
  try {
    stage = await parent.createTemp('.project-migration-');
    operation = 'destination_write_failed';
    for (final bucket in _buckets(plan).values) {
      writingProject = bucket.project;
      final file = bucket.file(stage);
      await file.parent.create();
      final db = openSqliteDatabase(file.path);
      try {
        db.execute('PRAGMA foreign_keys=ON');
        db.execute('BEGIN IMMEDIATE');
        db.execute('PRAGMA defer_foreign_keys=ON');
        try {
          _createMigrationSchema(db, archive: bucket.archive);
          _insertMigrationRows(db, bucket.generated);
          await whileWriting?.call(bucket.project);
          injectWriteFailure?.call(db, bucket.project);
          _insertMigrationRows(db, bucket.originals);
          db.execute('COMMIT');
        } catch (_) {
          if (!db.autocommit) db.execute('ROLLBACK');
          rethrow;
        }
      } finally {
        db.close();
      }
    }
    final verification = await _compareProjectDatabases(
      source,
      stage,
      plan,
      afterFirstDatabase: duringComparison,
      comparedDatabase: comparedDatabase,
    );
    if (verification.passed) {
      return SyntheticMigrationResult._(stage, verification);
    }
    issues.addAll(verification.issues);
  } on FileSystemException catch (error) {
    issues.add(
      _migrationIssue(_fileFailure(operation, error), project: writingProject),
    );
  } on SqliteException catch (error) {
    issues.add(
      _migrationIssue(
        _sqliteFailure(operation, error),
        project: writingProject,
      ),
    );
  }
  if (stage != null) {
    try {
      await Directory(windowsLongPath(stage.path)).delete(recursive: true);
    } on FileSystemException {
      issues.add(_migrationIssue('stage_cleanup_failed'));
    }
  }
  return SyntheticMigrationResult._(null, MigrationVerification._(issues));
}

void _insertMigrationRows(Database db, Map<String, List<_Values>> tables) {
  for (final MapEntry(key: table, value: rows) in tables.entries) {
    final columns = rows.first.keys;
    final placeholders = List.filled(columns.length, '?').join(',');
    final statement = db.prepare(
      'INSERT INTO "$table" (${columns.join(',')}) VALUES ($placeholders)',
    );
    try {
      for (final row in rows) {
        statement.execute(columns.map((column) => row[column]).toList());
      }
    } finally {
      statement.close();
    }
  }
}

String _migrationKey(_Table table, _Values values) =>
    _recordKey(table.key.map((column) => values[column]).toList());

/// Reopens the source and every destination. Checks placement and the explicit
/// additions before logically combining the original columns for PR #4.
Future<MigrationVerification> compareProjectDatabases(
  File source,
  Directory batch,
  MigrationPlan plan,
) async {
  return _compareProjectDatabases(source, batch, plan);
}

Future<MigrationVerification> _compareProjectDatabases(
  File source,
  Directory batch,
  MigrationPlan plan, {
  Set<String> publicationFiles = const {},
  Future<void> Function()? afterFirstDatabase,
  void Function(String?, Digest)? comparedDatabase,
}) async {
  if (!plan.passed) return MigrationVerification._(plan.issues);
  final current = await _readMigrationSource(source);
  if (!current.inventory.isValid || current.digest != plan._source.digest) {
    return MigrationVerification._([
      _migrationIssue(
        current.inventory.isValid ? 'source_changed' : 'invalid_source',
      ),
      for (final issue in current.inventory.issues.where(
        (issue) => issue.blocking,
      ))
        _migrationIssue(issue.code, table: issue.table, record: issue.record),
    ]);
  }

  final issues = <MigrationIssue>[];
  final combined = <String, Map<String, Map<String, String>>>{};
  final buckets = _buckets(plan);
  if (!await _checkBatchEntries(
    batch,
    buckets,
    issues,
    publicationFiles: publicationFiles,
  )) {
    return MigrationVerification._(issues);
  }

  for (final bucket in buckets.values) {
    await _inspectDetached(
      bucket.file(batch),
      (code) => issues.add(_migrationIssue(code, project: bucket.project)),
      (db, digest) {
        _collectBucket(db, bucket, plan, combined, issues);
        comparedDatabase?.call(bucket.project, digest);
      },
    );
    if (bucket.archive) await afterFirstDatabase?.call();
  }
  final comparison = compareSqliteInventories(
    current.inventory,
    SqliteInventory._(
      applicationId: current.inventory.applicationId,
      schemaVersion: current.inventory.schemaVersion,
      complete: true, // Per-file validation failures are accumulated in issues.
      tables: combined,
      counts: const {},
      issues: const [],
    ),
  );
  return MigrationVerification._([
    ...issues,
    for (final diff in comparison.differences)
      _migrationIssue(
        diff.code,
        table: diff.table,
        record: diff.record,
        column: diff.column,
      ),
  ]);
}

Future<bool> _checkBatchEntries(
  Directory batch,
  Map<String?, _MigrationBucket> buckets,
  List<MigrationIssue> issues, {
  Set<String> publicationFiles = const {},
}) async {
  try {
    if (await FileSystemEntity.type(batch.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      issues.add(_migrationIssue('invalid_batch_directory'));
      return false;
    }
    final expected = {
      'library.sqlite',
      ...buckets.keys.whereType<String>(),
      ...publicationFiles,
    };
    await for (final entry in _listDir(batch)) {
      // File and Directory URIs can end in a slash.
      final name = entry.uri.pathSegments.where((part) => part.isNotEmpty).last;
      if (!expected.contains(name)) {
        issues.add(_migrationIssue('unexpected_batch_entry', record: name));
      }
    }
    for (final id in buckets.keys.whereType<String>()) {
      final folder = Directory.fromUri(batch.uri.resolve('$id/'));
      final type = await FileSystemEntity.type(folder.path, followLinks: false);
      if (type != FileSystemEntityType.directory) {
        issues.add(
          _migrationIssue('missing_or_invalid_project_directory', project: id),
        );
        return false;
      }
      await for (final entry in _listDir(folder)) {
        final name = entry.uri.pathSegments
            .where((part) => part.isNotEmpty)
            .last;
        if (name != 'project.sqlite') {
          issues.add(
            _migrationIssue(
              'unexpected_project_entry',
              project: id,
              record: name,
            ),
          );
        }
      }
    }
  } on FileSystemException {
    issues.add(_migrationIssue('batch_access_failed'));
    return false;
  }
  return true;
}

void _collectBucket(
  Database db,
  _MigrationBucket bucket,
  MigrationPlan plan,
  Map<String, Map<String, Map<String, String>>> combined,
  List<MigrationIssue> issues,
) {
  void report(String code, {String? table, String? record, String? column}) {
    issues.add(
      _migrationIssue(
        code,
        project: bucket.project,
        table: table,
        record: record,
        column: column,
      ),
    );
  }

  if (!_validateMigrationDatabase(db, archive: bucket.archive, report: report))
    return;
  final scan = _AuditScan();
  for (final table in _migrationTables(bucket.archive)) {
    final generated =
        table == _metadata ||
        table == _workMap ||
        table == _rowMap ||
        table == _projectImports;
    final expectedRows = {
      for (final row in bucket.generated[table.name] ?? const <_Values>[])
        _migrationKey(table, row): row,
    };
    final statement = db.prepare(_readRowsSql(table));
    try {
      final cursor = statement.selectCursor();
      while (cursor.moveNext()) {
        final values = scan._decodeRow(table, cursor.current);
        if (values == null) continue;
        final key = _migrationKey(table, values);
        if (generated) {
          final planned = expectedRows.remove(key);
          if (planned == null) {
            report('unexpected_mapping_record', table: table.name, record: key);
          } else {
            for (final column in table.columns) {
              if (planned[column] != values[column]) {
                report(
                  'mapping_field_changed',
                  table: table.name,
                  record: key,
                  column: column,
                );
              }
            }
          }
          continue;
        }

        final row = (table: table.name, key: key);
        final route = plan._routes[row];
        if (route == null) {
          report(
            'unexpected_destination_record',
            table: table.name,
            record: key,
          );
        } else if (route.owner != bucket.project) {
          report('wrong_record_project', table: table.name, record: key);
        }
        if (_referenceTables.contains(table.name)) {
          final link = plan._links[row];
          if (values.remove('target_project') != link?.project) {
            report(
              'wrong_link_project',
              table: table.name,
              record: key,
              column: 'target_project',
            );
          }
          if (values.remove('target_warning') != link?.warning) {
            report(
              'wrong_link_resolution',
              table: table.name,
              record: key,
              column: 'target_warning',
            );
          }
        }

        final rows = combined.putIfAbsent(table.name, () => {});
        if (rows.containsKey(key)) {
          report(
            'duplicate_across_destinations',
            table: table.name,
            record: key,
          );
        } else {
          rows[key] = {
            for (final e in values.entries) e.key: _fingerprint(e.value),
          };
        }
      }
    } finally {
      statement.close();
    }
    for (final missing in expectedRows.keys) {
      report('missing_mapping_record', table: table.name, record: missing);
    }
  }
  for (final issue in scan.issues) {
    report(issue.code, table: issue.table, record: issue.record);
  }
}

bool _validateMigrationDatabase(
  Database db, {
  required bool archive,
  required void Function(
    String, {
    String? table,
    String? record,
    String? column,
  })
  report,
}) {
  final expected = sqlite3.openInMemory();
  try {
    _createMigrationSchema(expected, archive: archive);
    for (final pragma in ['application_id', 'user_version', 'encoding']) {
      if (db.select('PRAGMA $pragma').single.values.single !=
          expected.select('PRAGMA $pragma').single.values.single) {
        report('destination_format_mismatch', column: pragma);
        return false;
      }
    }
    if (jsonEncode(db.select(_schemaQuery)) !=
        jsonEncode(expected.select(_schemaQuery))) {
      report('destination_schema_mismatch');
      return false;
    }
  } finally {
    expected.close();
  }

  final integrity = db.select('PRAGMA integrity_check');
  if (integrity.length != 1 || integrity.single.values.single != 'ok') {
    report('destination_integrity_failed');
  }
  for (final fk in db.select('PRAGMA foreign_key_check')) {
    report(
      'destination_foreign_key_violation',
      table: fk['table'] as String,
      record: _recordKey([fk['rowid'], fk['parent'], fk['fkid']]),
    );
  }

  return true;
}
