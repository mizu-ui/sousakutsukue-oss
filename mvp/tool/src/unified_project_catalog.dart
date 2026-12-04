part of 'sqlite_audit.dart';

enum UnifiedProjectKind { migration, exchange, editor }

typedef UnifiedProject = ({
  UnifiedProjectKind kind,
  String project,
  String library,
  String work,
  String name,
  String relativePath,
  int? ticket,
});

class UnifiedProjectCatalog {
  UnifiedProjectCatalog._(
    Iterable<UnifiedProject> projects,
    this.activeProject,
    Map<String, String> rejected,
  ) : projects = List.unmodifiable(projects),
      rejected = Map.unmodifiable(rejected);

  final List<UnifiedProject> projects;
  final String? activeProject;
  final Map<String, String> rejected;
}

typedef _CatalogCandidate = ({
  UnifiedProject entry,
  String lineage,
  String? baseline,
});

const _unifiedCatalogName = 'project-catalog.json';
const _activeEditorName = 'active-editor.json';

String _relativeMember(Directory root, File file) {
  final prefix = root.uri.toString();
  final uri = file.uri.toString();
  if (!uri.startsWith(prefix)) _exchangeFail('invalid_catalog_path');
  return uri.substring(prefix.length);
}

String _sealedWorkName(File file, String work) => _withEditorReader(file, (db) {
  final rows = db.select('SELECT name FROM works WHERE id=?', [work]);
  if (rows.length != 1) _exchangeFail('project_catalog_work_mismatch');
  return rows.single['name'] as String;
});

Future<UnifiedProjectCatalog> _discoverUnifiedProjects(
  _PublicationLayout layout,
) async {
  final candidates = <String, List<_CatalogCandidate>>{};
  final rejected = <String, String>{};
  void add(_CatalogCandidate candidate) =>
      candidates.putIfAbsent(candidate.entry.project, () => []).add(candidate);

  final migrated = await _scanPublished(layout.published);
  for (final issue in migrated.issues) {
    rejected['migration/${issue.operation ?? "unknown"}'] = issue.code;
    if (issue.project != null) rejected[issue.project!] = issue.code;
  }
  for (final batch in migrated.batches) {
    final intent = batch.intent;
    final completion = _jsonHash(batch.toJson());
    for (final MapEntry(key: work, value: id) in intent.projects.entries) {
      final member = _memberPath(id);
      final file = _batchFile(batch.directory, member);
      final origin = _ExchangeOrigin(
        intent.operation,
        intent.library,
        work,
        id,
        intent.source,
        intent.version,
        completion,
        batch.hashes[member]!,
      );
      add((
        entry: (
          kind: UnifiedProjectKind.migration,
          project: id,
          library: intent.library,
          work: work,
          name: _sealedWorkName(file, work),
          relativePath: _relativeMember(layout.root, file),
          ticket: null,
        ),
        lineage: _jsonHash(origin.toJson()),
        baseline: null,
      ));
    }
  }

  final packages = <String, ({Directory directory, String seal})>{};
  final exchanged = await _collectExchangeCatalog(
    layout,
    onVerified: (value) {
      packages[value.parts.manifest.origin.project] = (
        directory: value.directory,
        seal: value.parts.seal,
      );
    },
  );
  rejected.addAll(exchanged.rejected);
  for (final project in exchanged.projects) {
    final current = packages[project.project]!;
    final file = _batchFile(current.directory, _projectName);
    add((
      entry: (
        kind: UnifiedProjectKind.exchange,
        project: project.project,
        library: project.library,
        work: project.work,
        name: _sealedWorkName(file, project.work),
        relativePath: _relativeMember(layout.root, file),
        ticket: null,
      ),
      lineage: project.originSha256,
      baseline: current.seal,
    ));
  }

  final editing = await _scanEditorProjects(layout);
  rejected.addAll(editing.rejected);
  for (final project in editing.projects) {
    final file = editorProjectDatabase(layout.root, project.project);
    final proof = _readEditorOrigin(file.parent, project.project);
    if (proof.seal != project.originSeal) {
      rejected[project.project] = 'editor_project_origin_mismatch';
      continue;
    }
    add((
      entry: (
        kind: UnifiedProjectKind.editor,
        project: project.project,
        library: project.library,
        work: project.work,
        name: project.name,
        relativePath: _relativeMember(layout.root, file),
        ticket: project.ticket,
      ),
      lineage: _jsonHash(proof.identity.toJson()),
      baseline: proof.seal,
    ));
  }

  final selected = <UnifiedProject>[];
  final workOwners = <(String, String), String>{};
  for (final MapEntry(key: id, value: records) in candidates.entries) {
    // Reserve identities even when the candidate later fails its lineage check.
    for (final row in records.map((candidate) => candidate.entry)) {
      final prior = workOwners.putIfAbsent((row.library, row.work), () => id);
      if (prior != id) {
        rejected[prior] = rejected[id] = 'unified_work_collision';
      }
    }
    final matchingOrigin = records.every(
      (row) => row.lineage == records.first.lineage,
    );
    final matchingExchange =
        records.map((row) => row.baseline).whereType<String>().toSet().length <=
        1;
    if (!matchingOrigin ||
        !matchingExchange ||
        records.map((row) => row.entry.kind).toSet().length != records.length) {
      rejected[id] = 'unified_project_collision';
    }
    // An invalid newer candidate must not be replaced by an old origin row.
    selected.add(
      records
          .reduce(
            (left, right) =>
                left.entry.kind.index > right.entry.kind.index ? left : right,
          )
          .entry,
    );
  }
  selected.removeWhere((row) => rejected.containsKey(row.project));
  selected.sort((a, b) => a.project.compareTo(b.project));

  String? active;
  final preference = _batchFile(layout.root, _activeEditorName);
  if (await _entryType(preference) != FileSystemEntityType.notFound) {
    try {
      final value = _exchangeObject(await _readManifest(preference), {
        'format',
        'project',
      }, 'invalid_active_editor');
      if (value['format'] != 1) _exchangeFail('invalid_active_editor');
      if (value['project'] != null) {
        final id = _exchangeString(
          value['project'],
          pattern: _projectUuid,
          code: 'invalid_active_editor',
        );
        if (selected.any(
          (row) => row.project == id && row.kind == UnifiedProjectKind.editor,
        )) {
          active = id;
        } else {
          rejected[_activeEditorName] = 'active_editor_unavailable';
        }
      }
    } on _PublicationRejected {
      rejected[_activeEditorName] = 'invalid_active_editor';
    } on ExchangeException {
      rejected[_activeEditorName] = 'invalid_active_editor';
    } on FileSystemException {
      rejected[_activeEditorName] = 'invalid_active_editor';
    }
  }
  return UnifiedProjectCatalog._(selected, active, rejected);
}

Future<void> _replaceDerivedProjectJson(
  _PublicationLayout layout,
  String name,
  _Json data,
) async {
  final file = _batchFile(layout.root, name);
  if (!{
    FileSystemEntityType.file,
    FileSystemEntityType.notFound,
  }.contains(await _entryType(file))) {
    _exchangeFail('invalid_unified_catalog_path');
  }
  final stage = await layout.staging.createTemp('.unified-catalog-');
  try {
    await _writeManifest(stage, name, data);
    await _batchFile(stage, name).rename(file.path);
    if (jsonEncode(await _readManifest(file)) != jsonEncode(data)) {
      _exchangeFail('unified_catalog_reopen_mismatch');
    }
  } finally {
    await stage.delete(recursive: true);
  }
}

Future<void> _persistUnifiedCatalog(
  _PublicationLayout layout,
  UnifiedProjectCatalog catalog,
) => _replaceDerivedProjectJson(layout, _unifiedCatalogName, {
  'format': 1,
  'activeProject': catalog.activeProject,
  'projects': [
    for (final row in catalog.projects)
      {
        'kind': row.kind.name,
        'project': row.project,
        'library': row.library,
        'work': row.work,
        'name': row.name,
        'relativePath': row.relativePath,
        'ticket': row.ticket,
      },
  ],
  'rejected': catalog.rejected,
});

Future<UnifiedProjectCatalog> rebuildUnifiedProjectCatalog(Directory root) =>
    _exchangeOperation(
      'unified_catalog_failed',
      () => _withPublicationLock(root, (layout) async {
        final catalog = await _discoverUnifiedProjects(layout);
        await _persistUnifiedCatalog(layout, catalog);
        return catalog;
      }),
    );

Future<UnifiedProjectCatalog> selectUnifiedEditorProject(
  Directory root,
  String? id,
) => _exchangeOperation(
  'active_editor_write_failed',
  () => _withPublicationLock(root, (layout) async {
    final before = await _discoverUnifiedProjects(layout);
    if (id != null &&
        !before.projects.any(
          (row) => row.project == id && row.kind == UnifiedProjectKind.editor,
        )) {
      _exchangeFail('active_editor_unavailable');
    }
    await _replaceDerivedProjectJson(layout, _activeEditorName, {
      'format': 1,
      'project': id,
    });
    final after = await _discoverUnifiedProjects(layout);
    await _persistUnifiedCatalog(layout, after);
    return after;
  }),
);

class EditorExchangeReceipt {
  EditorExchangeReceipt._(
    this.status,
    this.project,
    Iterable<ExchangeHistoryOmission> omissions,
  ) : omissions = List.unmodifiable(omissions);
  final ExchangeImportStatus status;
  final EditorProjectLocation? project;
  final List<ExchangeHistoryOmission> omissions;
}

/// Formats 1 and 2 share the strict ZIP reader. Only this entry point can
/// import an edited snapshot without downgrading its SQLite.
Future<EditorExchangeReceipt> importEditorProjectExchangeStream(
  Directory root,
  Stream<List<int>>? stream, {
  Future<void> Function(ExchangeCheckpoint)? onCheckpoint,
  void Function(EditorProjectInventory)? checkIdentity,
}) => _exchangeOperation('editor_exchange_install_failed', () async {
  if (stream == null)
    return EditorExchangeReceipt._(ExchangeImportStatus.cancelled, null, []);
  final zip = _decodeExchangeZip(
    await _readExchangeStream(stream, exchangeMaxBytes),
  );
  final manifest = _parseExchangeJson(
    zip['manifest.json']!,
    'invalid_exchange_manifest',
  );
  final format = manifest is Map<String, dynamic> ? manifest['format'] : null;
  if (format is! int || (format != 1 && format != 2))
    _exchangeFail('unsupported_exchange_version');

  final old = format == 1 ? _ExchangeParts.parse(zip) : null;
  final edited = format == 2 ? _EditorImportParts.parse(zip, manifest) : null;
  final origin = old?.manifest.origin ?? edited!.evidence.identity;
  final id = origin.project;

  return _withPublicationLock(root, (layout) async {
    final stage = await layout.staging.createTemp('.editor-exchange-import-');
    try {
      final _EditorContent staged;
      if (old != null) {
        await _prepareEditorFromV1(stage, old);
        await onCheckpoint?.call(ExchangeCheckpoint.extracting);
        staged = _inspectWorkingContent(stage, id);
      } else {
        staged = await edited!.stage(stage, onCheckpoint);
      }

      checkIdentity?.call(staged.inventory);
      final catalog = await _discoverUnifiedProjects(layout);
      if (catalog.rejected.keys.any((key) => key != _activeEditorName)) {
        _exchangeFail('unified_destination_requires_review');
      }
      final existing = catalog.projects
          .where((row) => row.project == id)
          .firstOrNull;
      if (catalog.projects.any(
        (row) =>
            row.project != id &&
            row.work == origin.work &&
            row.library == origin.library,
      )) {
        _exchangeFail('unified_work_collision');
      }
      final destination = _editorProjectPath(layout.root, id);
      if (existing != null) {
        if (existing.kind != UnifiedProjectKind.editor)
          _exchangeFail('exchange_uuid_collision');
        final current = _inspectWorkingContent(destination, id);
        if (current.inventory.sha256 != staged.inventory.sha256)
          _exchangeFail('exchange_uuid_collision');
        await _persistUnifiedCatalog(layout, catalog);
        return EditorExchangeReceipt._(
          ExchangeImportStatus.alreadyImported,
          current.inventory.project,
          current.omissions,
        );
      }
      await onCheckpoint?.call(ExchangeCheckpoint.beforeInstall);
      final checked = edited == null
          ? _inspectWorkingContent(stage, id)
          : await edited.verify(stage, _batchFile(stage, _projectName));
      if (checked.inventory.sha256 != staged.inventory.sha256)
        _exchangeFail('editor_exchange_stage_changed');
      if (await _entryType(destination) != FileSystemEntityType.notFound)
        _exchangeFail('exchange_uuid_collision');
      await stage.rename(destination.path);
      await onCheckpoint?.call(ExchangeCheckpoint.installed);
      final reopened = _inspectWorkingContent(destination, id);
      if (reopened.inventory.sha256 != staged.inventory.sha256)
        _exchangeFail('editor_exchange_reopen_mismatch');
      final finalCatalog = await _discoverUnifiedProjects(layout);
      if (!finalCatalog.projects.any(
        (row) => row.project == id && row.kind == UnifiedProjectKind.editor,
      )) {
        _exchangeFail('editor_exchange_registration_failed');
      }
      await _persistUnifiedCatalog(layout, finalCatalog);
      return EditorExchangeReceipt._(
        ExchangeImportStatus.imported,
        reopened.inventory.project,
        reopened.omissions,
      );
    } finally {
      if (await stage.exists()) await stage.delete(recursive: true);
    }
  });
});

Future<EditorExchangeReceipt> importWindowsEditorProjectExchange(
  Directory root,
  File input, {
  Future<void> Function(ExchangeCheckpoint)? onCheckpoint,
}) => _exchangeOperation('exchange_input_failed', () async {
  if (!Platform.isWindows) _exchangeFail('unsupported_windows_transport');
  if (!_hasZipExtension(input)) _exchangeFail('invalid_exchange_extension');
  if (await _entryType(input) != FileSystemEntityType.file)
    _exchangeFail('invalid_exchange_file');
  return importEditorProjectExchangeStream(
    root,
    input.openRead(),
    onCheckpoint: onCheckpoint,
  );
});
