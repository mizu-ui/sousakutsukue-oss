part of 'sqlite_audit.dart';

const _catalogName = 'catalog.sqlite';
const _catalogApplicationId = 0x53544354; // STCT
const _catalogSchema =
    '''
  PRAGMA application_id=$_catalogApplicationId;
  PRAGMA user_version=1;
  CREATE TABLE batches(
    operation TEXT PRIMARY KEY, library TEXT UNIQUE NOT NULL,
    source_sha256 TEXT UNIQUE NOT NULL, provenance_path TEXT NOT NULL
  ) STRICT;
  CREATE TABLE projects(
    project TEXT PRIMARY KEY, operation TEXT NOT NULL REFERENCES batches(operation),
    work TEXT NOT NULL, path TEXT NOT NULL, UNIQUE(operation,work)
  ) STRICT;
''';

typedef CatalogProject = ({
  String operation,
  String library,
  String work,
  String project,
  String path,
  String provenancePath,
});

class SyntheticCatalogResult {
  SyntheticCatalogResult._(
    Iterable<CatalogProject> projects,
    Iterable<PublicationIssue> issues,
  ) : projects = List.unmodifiable(projects),
      issues = List.unmodifiable(issues);

  final List<CatalogProject> projects;
  final List<PublicationIssue> issues;
  bool get passed => issues.isEmpty;
}

class _PublishedScan {
  final batches = <_CompletedBatch>[];
  final issues = <PublicationIssue>[];

  List<CatalogProject> get projects => [
    for (final batch in batches)
      for (final MapEntry(key: work, value: project)
          in batch.intent.projects.entries)
        (
          operation: batch.intent.operation,
          library: batch.intent.library,
          work: work,
          project: project,
          path: 'published/${batch.intent.operation}/$project/$_projectName',
          provenancePath: 'published/${batch.intent.operation}/$_archiveName',
        ),
  ];
}

String? _identityConflict(_PublicationIntent left, _PublicationIntent right) {
  if (left.library == right.library) return 'source_library_conflict';
  if (left.source == right.source) return 'source_snapshot_conflict';
  final rightProjects = right.projects.values.toSet();
  if (left.projects.values.any(rightProjects.contains))
    return 'project_uuid_conflict';
  if (left.entities.any(right.entities.contains)) return 'legacy_id_conflict';
  return null;
}

Future<_PublishedScan> _scanPublished(Directory published) async {
  final scan = _PublishedScan();
  final entries = await _listDir(published).toList()
    ..sort((left, right) => _entryName(left).compareTo(_entryName(right)));
  final conflicts = <String>{};
  for (final entry in entries) {
    final operation = _entryName(entry);
    if (!_uuid.hasMatch(operation) ||
        await _entryType(entry) != FileSystemEntityType.directory) {
      scan.issues.add(
        _publicationIssue('unexpected_published_entry', operation: operation),
      );
      continue;
    }
    try {
      final batch = await _readCompleted(
        _batchDir(published, operation),
        operation,
      );
      for (final other in scan.batches) {
        final conflict = _identityConflict(batch.intent, other.intent);
        if (conflict != null) {
          conflicts.addAll([operation, other.intent.operation]);
          scan.issues.add(
            _publicationIssue(
              conflict,
              operation: operation,
              peerOperation: other.intent.operation,
            ),
          );
        }
      }
      scan.batches.add(batch);
    } on _PublicationRejected catch (error) {
      scan.issues.add(_rejectionIssue(error, operation));
    } on FileSystemException catch (error) {
      scan.issues.add(
        _publicationIssue(
          _fileFailure('published_read_failed', error),
          operation: operation,
        ),
      );
    }
  }
  scan.batches.removeWhere(
    (batch) => conflicts.contains(batch.intent.operation),
  );
  return scan;
}

Future<SyntheticCatalogResult> rebuildSyntheticCatalog(Directory root) async {
  try {
    return await _withPublicationLock(root, (layout) async {
      final scan = await _scanPublished(layout.published);
      try {
        await _writeCatalog(layout, scan);
        await _confirmCatalog(layout, scan);
      } on _PublicationRejected catch (error) {
        return SyntheticCatalogResult._([], [
          ...scan.issues,
          _rejectionIssue(error, null),
        ]);
      } on FileSystemException catch (error) {
        return SyntheticCatalogResult._([], [
          ...scan.issues,
          _publicationIssue(_fileFailure('catalog_write_failed', error)),
        ]);
      } on SqliteException catch (error) {
        return SyntheticCatalogResult._([], [
          ...scan.issues,
          _publicationIssue(_sqliteFailure('catalog_write_failed', error)),
        ]);
      }
      return SyntheticCatalogResult._(scan.projects, scan.issues);
    });
  } on _PublicationRejected catch (error) {
    return SyntheticCatalogResult._([], [_rejectionIssue(error, null)]);
  } on FileSystemException catch (error) {
    return SyntheticCatalogResult._([], [
      _publicationIssue(_fileFailure('catalog_access_failed', error)),
    ]);
  }
}

Future<void> _writeCatalog(
  _PublicationLayout layout,
  _PublishedScan scan, {
  Future<void> Function()? duringRegistration,
}) async {
  final catalog = _batchFile(layout.root, _catalogName);
  final type = await _entryType(catalog);
  if (type != FileSystemEntityType.notFound) {
    if (type != FileSystemEntityType.file) {
      throw const _PublicationRejected('invalid_catalog_path');
    }
    // The catalog is replaceable, but an active journal may belong to a writer.
    await _requireStandalone(catalog).onError<_InputRejected>(
      (error, _) => throw _PublicationRejected('catalog_${error.code}'),
    );
  }

  final stage = _batchDir(layout.staging, '.catalog-next');
  final stageType = await _entryType(stage);
  if (stageType == FileSystemEntityType.directory) {
    await stage.delete(recursive: true);
  } else if (stageType != FileSystemEntityType.notFound) {
    throw const _PublicationRejected('invalid_catalog_stage');
  }
  await stage.create();
  try {
    final next = _batchFile(stage, _catalogName);
    final db = openSqliteDatabase(next.path);
    try {
      db.execute('PRAGMA foreign_keys=ON');
      db.execute(_catalogSchema);
      db.execute('BEGIN IMMEDIATE');
      for (final batch in scan.batches) {
        final intent = batch.intent;
        db.execute('INSERT INTO batches VALUES (?, ?, ?, ?)', [
          intent.operation,
          intent.library,
          intent.source,
          'published/${intent.operation}/$_archiveName',
        ]);
      }
      for (final project in scan.projects) {
        db.execute('INSERT INTO projects VALUES (?, ?, ?, ?)', [
          project.project,
          project.operation,
          project.work,
          project.path,
        ]);
      }
      await duringRegistration?.call();
      db.execute('COMMIT');
    } finally {
      db.close();
    }
    // Only this derived cache may be replaced. A missing cache after an
    // interruption is repaired by the next scan of the sealed directories.
    await next.rename(catalog.path);
  } finally {
    await stage.delete(recursive: true);
  }
}

Future<void> _confirmCatalog(
  _PublicationLayout layout,
  _PublishedScan expected,
) async {
  String? failure;
  await _inspectDetached(
    _batchFile(layout.root, _catalogName),
    (code) => failure = code,
    (db, _) {
      final rows = db.select('''
        SELECT p.operation,b.library,p.work,p.project,p.path,b.provenance_path
        FROM projects p JOIN batches b USING(operation) ORDER BY p.project
      ''');
      final batches = db.select('SELECT * FROM batches ORDER BY operation');
      final plannedBatches = expected.batches.toList()
        ..sort(
          (left, right) =>
              left.intent.operation.compareTo(right.intent.operation),
        );
      final planned = expected.projects
        ..sort((left, right) => left.project.compareTo(right.project));
      final integrity = db.select('PRAGMA integrity_check');
      if (db.select('PRAGMA application_id').single.values.single !=
              _catalogApplicationId ||
          db.select('PRAGMA user_version').single.values.single != 1 ||
          integrity.length != 1 ||
          integrity.single.values.single != 'ok' ||
          db.select('PRAGMA foreign_key_check').isNotEmpty ||
          jsonEncode(batches.map((row) => row.values).toList()) !=
              jsonEncode([
                for (final item in plannedBatches.map((batch) => batch.intent))
                  [
                    item.operation,
                    item.library,
                    item.source,
                    'published/${item.operation}/$_archiveName',
                  ],
              ]) ||
          jsonEncode(rows.map((row) => row.values).toList()) !=
              jsonEncode([
                for (final item in planned)
                  [
                    item.operation,
                    item.library,
                    item.work,
                    item.project,
                    item.path,
                    item.provenancePath,
                  ],
              ])) {
        failure = 'catalog_reopen_mismatch';
      }
    },
  );
  if (failure != null) throw _PublicationRejected(failure!);
}

enum StandaloneProjectStatus { invalid, localContent, sharedHistoryRequired }

class StandaloneProjectInspection {
  StandaloneProjectInspection._(
    this.status,
    this.project,
    this.missingRequests,
    this.issues,
  );

  final StandaloneProjectStatus status;
  final String? project;
  final List<String> missingRequests;
  final List<MigrationIssue> issues;
}

/// Checks the local files and identifies history that still needs the archive.
/// Local readability alone does not establish a complete restoration.
Future<StandaloneProjectInspection> inspectStandaloneSyntheticProject(
  File file,
) async {
  final issues = <MigrationIssue>[];
  String? project;
  var requests = <String>[];
  void report(String code, {String? table, String? record, String? column}) {
    issues.add(
      _migrationIssue(
        code,
        project: project,
        table: table,
        record: record,
        column: column,
      ),
    );
  }

  await _inspectDetached(file, report, (db, _) {
    if (!_validateMigrationDatabase(db, archive: false, report: report)) return;
    final metadata = db.select(
      'SELECT library,source_sha256,source_version,project,work FROM migration_metadata',
    );
    final works = db.select('SELECT id FROM works');
    if (metadata.length != 1 ||
        works.length != 1 ||
        works.single['id'] != metadata.single['work']) {
      report('invalid_project_identity', table: 'migration_metadata');
      return;
    }
    final row = metadata.single;
    final id = row['project'];
    final library = row['library'];
    final source = row['source_sha256'];
    if (id is! String ||
        !_projectUuid.hasMatch(id) ||
        library is! String ||
        !_uuid.hasMatch(library) ||
        source is! String ||
        !_sha256.hasMatch(source) ||
        !const [1, 2, 3].contains(row['source_version'])) {
      report('invalid_project_identity', table: 'migration_metadata');
      return;
    }
    project = id;
    for (final table in _referenceTables) {
      for (final row in db.select(
        '''
        WITH active_drafts AS (
          SELECT d.id, d.doc,
            row_number() OVER (PARTITION BY d.doc ORDER BY d.updated DESC,d.id) AS ordinal
          FROM drafts d JOIN documents doc ON d.doc=doc.id AND d.base=doc.head
        )
        SELECT r.id FROM "$table" r
        LEFT JOIN documents doc ON doc.id=r.target_doc
        LEFT JOIN active_drafts draft ON draft.doc=doc.id AND draft.ordinal=1
        WHERE r.target_project=? AND r.target_warning IS NULL AND (
          doc.id IS NULL OR (
            r.target_anchor IS NOT NULL AND NOT (
              CASE WHEN draft.id IS NULL THEN EXISTS (
                SELECT 1 FROM revision_reference a
                WHERE a.doc=doc.id AND a.rev=doc.head AND a.id=r.target_anchor
                  AND a.target_doc IS NULL AND a.status='active'
              ) ELSE EXISTS (
                SELECT 1 FROM draft_reference a
                WHERE a.draft=draft.id AND a.id=r.target_anchor
                  AND a.target_doc IS NULL AND a.status='active'
              ) END
            )
          )
        )
      ''',
        [id],
      )) {
        report(
          'invalid_internal_link',
          table: table,
          record: _recordKey([row['id']]),
        );
      }
    }
    requests = db
        .select('''
      SELECT p.request FROM project_import p
      WHERE NOT EXISTS (SELECT 1 FROM import_receipt r WHERE p.request=r.id)
      ORDER BY p.request
    ''')
        .map((row) => row['request'] as String)
        .toList();
  });
  return StandaloneProjectInspection._(
    issues.isNotEmpty
        ? StandaloneProjectStatus.invalid
        : requests.isEmpty
        ? StandaloneProjectStatus.localContent
        : StandaloneProjectStatus.sharedHistoryRequired,
    project,
    List.unmodifiable(requests),
    List.unmodifiable(issues),
  );
}
