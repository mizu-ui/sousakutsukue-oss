part of 'sqlite_audit.dart';

typedef EditorProjectLocation = ({
  String project,
  String library,
  String work,
  String originSeal,
  int ticket,
  String name,
});

enum EditorRegistrationPoint { beforeCatalog, afterCatalog }

class EditorProjectCatalog {
  EditorProjectCatalog._(
    Iterable<EditorProjectLocation> projects,
    Map<String, String> rejected,
  ) : projects = List.unmodifiable(projects),
      rejected = Map.unmodifiable(rejected);
  final List<EditorProjectLocation> projects;
  final Map<String, String> rejected;
}

String _knownEditorSchema({
  bool withProposals = false,
  bool withAuthorReview = false,
}) {
  final expected = sqlite3.openInMemory();
  try {
    _createMigrationSchema(expected, archive: false);
    createEditorProjectState(expected, 'schema-only');
    if (withProposals || withAuthorReview) {
      expected.execute(aiProposalSchema);
    }
    if (withAuthorReview) {
      expected.execute(authorReviewSchema);
      expected.execute(authorReviewEditorTouchTriggers);
    }
    return jsonEncode(expected.select(_schemaQuery));
  } finally {
    expected.close();
  }
}

final _editorSchema = _knownEditorSchema(withProposals: false);
final _editorProposalSchema = _knownEditorSchema(withProposals: true);
final _editorAuthorReviewSchema = _knownEditorSchema(
  withProposals: true,
  withAuthorReview: true,
);

Directory _editorProjectPath(Directory workspace, String id) =>
    _batchDir(_batchDir(workspace, 'editor-projects'), id);

class _EditorProjectOrigin {
  _EditorProjectOrigin(this.manifest, this.seal);
  final _ExchangeManifest manifest;
  final String seal;
  _ExchangeOrigin get identity => manifest.origin;
}

_EditorProjectOrigin _readEditorOrigin(Directory path, String project) {
  if (FileSystemEntity.typeSync(path.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    _exchangeFail('invalid_editor_project_directory');
  }
  Uint8List read(String name) {
    final file = _batchFile(path, name);
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        file.lengthSync() > _metadataMax) {
      _exchangeFail('invalid_editor_project_evidence');
    }
    return file.readAsBytesSync();
  }

  final evidence = read('origin.json');
  final manifest = _ExchangeManifest.parse(evidence);
  if (manifest.origin.project != project ||
      _hashBytes(read('provenance.json')) !=
          manifest.payloads['provenance.json']!.sha) {
    _exchangeFail('editor_project_origin_mismatch');
  }
  return _EditorProjectOrigin(manifest, _hashBytes(evidence));
}

EditorProjectLocation _inspectEditorConnection(
  Database db,
  _EditorProjectOrigin evidence,
) {
  db.execute('BEGIN');
  try {
    return _editorStateAtSnapshot(db, evidence, checkIntegrity: true);
  } finally {
    db.execute('ROLLBACK');
  }
}

EditorProjectLocation _editorStateAtSnapshot(
  Database db,
  _EditorProjectOrigin evidence, {
  required bool checkIntegrity,
}) {
  final origin = evidence.identity;
  final userVersion = db.select('PRAGMA user_version').single.values.single;
  final expectedSchema = userVersion == editorProjectVersion
      ? _editorSchema
      : userVersion == editorProjectProposalVersion
      ? _editorProposalSchema
      : userVersion == editorProjectAuthorReviewVersion
      ? _editorAuthorReviewSchema
      : null;
  if (db.select('PRAGMA application_id').single.values.single !=
          editorProjectApplicationId ||
      expectedSchema == null ||
      db.select('PRAGMA encoding').single.values.single != 'UTF-8' ||
      jsonEncode(db.select(_schemaQuery)) != expectedSchema) {
    _exchangeFail('invalid_editor_project_schema');
  }
  final metadata = db.select('SELECT * FROM migration_metadata');
  final works = db.select('SELECT id,name FROM works');
  if (metadata.length != 1 ||
      works.length != 1 ||
      works.single['id'] != origin.work ||
      metadata.single['work'] != origin.work ||
      metadata.single['project'] != origin.project ||
      metadata.single['library'] != origin.library ||
      metadata.single['source_sha256'] != origin.source ||
      metadata.single['source_version'] != origin.sourceVersion) {
    _exchangeFail('editor_project_identity_mismatch');
  }
  final int ticket;
  try {
    ticket = verifiedEditorTicket(db, originSeal: evidence.seal);
    if (checkIntegrity) Store.integrity(db);
  } on FormatException {
    _exchangeFail('unverified_editor_database');
  }
  return (
    project: origin.project,
    library: origin.library,
    work: origin.work,
    originSeal: evidence.seal,
    ticket: ticket,
    name: works.single['name'] as String,
  );
}

File editorProjectDatabase(Directory root, String project) {
  if (!_projectUuid.hasMatch(project))
    _exchangeFail('invalid_editor_project_identity');
  final base = _batchDir(root, 'editor-projects');
  final path = _editorProjectPath(root, project);
  final file = _batchFile(path, _projectName);
  if (FileSystemEntity.typeSync(base.path, followLinks: false) !=
          FileSystemEntityType.directory ||
      FileSystemEntity.typeSync(path.path, followLinks: false) !=
          FileSystemEntityType.directory ||
      FileSystemEntity.typeSync(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
    _exchangeFail('invalid_editor_project_directory');
  }
  return file;
}

EditorProjectLocation _readEditorProject(Directory root, String project) {
  final file = editorProjectDatabase(root, project);
  final origin = _readEditorOrigin(file.parent, project);
  final db = openSqliteDatabase(file.path, mode: OpenMode.readOnly);
  try {
    db.execute(
      'PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=4000',
    );
    return _inspectEditorConnection(db, origin);
  } finally {
    db.close();
  }
}

Store openSyntheticEditorProject(
  Directory root,
  String project, {
  void Function(ProjectWritePoint)? checkpoint,
}) {
  final file = editorProjectDatabase(root, project);
  final origin = _readEditorOrigin(file.parent, project);
  // Check the known local working format before opening a writable connection.
  _readEditorProject(root, project);
  return Store.openEditorProject(
    file.path,
    project,
    verify: (db) => _inspectEditorConnection(db, origin),
    checkpoint: checkpoint,
  );
}

Future<EditorProjectCatalog> _scanEditorProjects(
  _PublicationLayout layout,
) async {
  final directory = _batchDir(layout.root, 'editor-projects');
  await _ensureDirectory(directory);
  final projects = <EditorProjectLocation>[];
  final rejected = <String, String>{};
  await for (final entry in _listDir(directory)) {
    final id = _entryName(entry);
    try {
      projects.add(_readEditorProject(layout.root, id));
    } on ExchangeException catch (error) {
      rejected[id] = error.code;
    } on SqliteException {
      rejected[id] = 'editor_sqlite_read_failed';
    } on FileSystemException {
      rejected[id] = 'editor_project_read_failed';
    }
  }
  projects.sort((a, b) => a.project.compareTo(b.project));
  final seen = <(String, String), String>{};
  for (final item in projects) {
    final prior = seen.putIfAbsent((
      item.library,
      item.work,
    ), () => item.project);
    if (prior != item.project) {
      rejected[prior] = rejected[item.project] = 'editor_work_collision';
    }
  }
  return EditorProjectCatalog._(
    projects.where((e) => !rejected.containsKey(e.project)),
    rejected,
  );
}

Future<void> _writeEditorCatalog(
  _PublicationLayout layout,
  EditorProjectCatalog catalog,
) async {
  const name = 'editor-catalog.json';
  final target = _batchFile(layout.root, name);
  final type = await _entryType(target);
  if (type != FileSystemEntityType.notFound &&
      type != FileSystemEntityType.file) {
    _exchangeFail('invalid_editor_catalog_path');
  }
  final stage = await layout.staging.createTemp('.editor-catalog-');
  try {
    final payload = {
      'format': 1,
      'projects': [
        for (final project in catalog.projects)
          {
            'project': project.project,
            'library': project.library,
            'work': project.work,
            'originSeal': project.originSeal,
            'ticket': project.ticket,
          },
      ],
    };
    await _writeManifest(stage, name, payload);
    await _batchFile(stage, name).rename(target.path);
    if (jsonEncode(await _readManifest(target)) != jsonEncode(payload)) {
      _exchangeFail('editor_catalog_reopen_mismatch');
    }
  } finally {
    await stage.delete(recursive: true);
  }
}

Future<EditorProjectCatalog> rebuildEditorProjectCatalog(Directory root) =>
    _exchangeOperation(
      'editor_catalog_failed',
      () => _withPublicationLock(root, (layout) async {
        final catalog = await _scanEditorProjects(layout);
        await _writeEditorCatalog(layout, catalog);
        return catalog;
      }),
    );

/// Forks a verified exchange into an isolated writable project. The source
/// exchange, migration evidence and product save directory are untouched.
Future<EditorProjectLocation> provisionSyntheticEditorProject(
  Directory root,
  ProjectExchangeArchive archive, {
  Future<void> Function(EditorRegistrationPoint)? checkpoint,
  bool resume = false,
}) => _exchangeOperation(
  'editor_provision_failed',
  () => _withPublicationLock(root, (layout) async {
    final parts = _ExchangeParts.parse(_decodeExchangeZip(archive.bytes));
    final identity = parts.manifest.origin;
    final catalog = await _scanEditorProjects(layout);
    if (catalog.rejected.isNotEmpty)
      _exchangeFail('editor_destination_requires_review');
    final destination = _editorProjectPath(layout.root, identity.project);
    if (resume &&
        catalog.projects.any((item) => item.project == identity.project)) {
      final stage = await layout.staging.createTemp('.verify-editor-retry-');
      try {
        await _prepareEditorFromV1(stage, parts);
        final expected = _inspectWorkingContent(
          stage,
          identity.project,
        ).inventory;
        final current = _inspectWorkingContent(
          destination,
          identity.project,
        ).inventory;
        if (expected.sha256 != current.sha256)
          _exchangeFail('editor_project_collision');
        return current.project;
      } finally {
        await stage.delete(recursive: true);
      }
    }
    if (await _entryType(destination) != FileSystemEntityType.notFound ||
        catalog.projects.any(
          (item) =>
              item.library == identity.library && item.work == identity.work,
        )) {
      _exchangeFail('editor_project_collision');
    }

    final staged = await layout.staging.createTemp('.editor-project-');
    try {
      await _prepareEditorFromV1(staged, parts);
      await staged.rename(destination.path);
      await checkpoint?.call(EditorRegistrationPoint.beforeCatalog);
      final registered = await _scanEditorProjects(layout);
      final result = registered.projects
          .where((item) => item.project == identity.project)
          .singleOrNull;
      if (result == null) _exchangeFail('editor_registration_failed');
      await _writeEditorCatalog(layout, registered);
      await checkpoint?.call(EditorRegistrationPoint.afterCatalog);
      if (_readEditorProject(layout.root, identity.project).originSeal !=
          result.originSeal) {
        _exchangeFail('editor_project_reopen_mismatch');
      }
      return result;
    } finally {
      if (await staged.exists()) await staged.delete(recursive: true);
    }
  }),
);

Future<void> _prepareEditorFromV1(
  Directory staged,
  _ExchangeParts parts,
) async {
  final identity = parts.manifest.origin;
  final database = _batchFile(staged, _projectName);
  await _writeExchangePayload(
    staged,
    _projectName,
    parts.entries[_projectName]!,
  );
  await _verifyExchangeParts(parts, staged);
  await _writeExchangePayload(
    staged,
    'origin.json',
    parts.entries['manifest.json']!,
  );
  await _writeExchangePayload(
    staged,
    'provenance.json',
    parts.entries['provenance.json']!,
  );
  final db = openSqliteDatabase(database.path);
  try {
    db.execute(
      'PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; PRAGMA synchronous=FULL',
    );
    atomic(db, () => createEditorProjectState(db, parts.seal));
    _inspectEditorConnection(db, _readEditorOrigin(staged, identity.project));
  } finally {
    db.close();
  }
}
