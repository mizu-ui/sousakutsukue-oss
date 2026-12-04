part of 'sqlite_audit.dart';

class ExchangeException implements Exception {
  const ExchangeException(this.code);
  final String code;
  @override
  String toString() => '作品交換: $code';
}

typedef ExchangeHistoryOmission = ({String request, List<String> omitted});
typedef ExchangeProject = ({
  String project,
  String work,
  String library,
  int generation,
  String originSha256,
  String databaseSha256,
});

enum ExchangeImportStatus { imported, alreadyImported, cancelled }

enum ExchangeCheckpoint {
  extracting,
  beforeInstall,
  installed,
  externalWriting,
  generationPrepared,
}

class ExchangeReceipt {
  ExchangeReceipt._(
    this.status,
    this.project,
    Iterable<ExchangeHistoryOmission> omissions,
  ) : omissions = List.unmodifiable(omissions);

  final ExchangeImportStatus status;
  final ExchangeProject? project;
  final List<ExchangeHistoryOmission> omissions;
}

class ExchangeCatalog {
  ExchangeCatalog._(
    Iterable<ExchangeProject> projects,
    Map<String, String> rejected,
  ) : projects = List.unmodifiable(projects),
      rejected = Map.unmodifiable(rejected);
  final List<ExchangeProject> projects;
  final Map<String, String> rejected;
}

abstract interface class ExchangeZip {
  Uint8List get bytes;
}

class ProjectExchangeArchive implements ExchangeZip {
  ProjectExchangeArchive._(_ExchangeParts parts)
    : bytes = _encodeExchangeZip(parts.entries).asUnmodifiableView(),
      project = _describeExchange(parts.manifest);
  final Uint8List bytes;
  final ExchangeProject project;
}

ExchangeProject _describeExchange(_ExchangeManifest manifest) => (
  project: manifest.origin.project,
  work: manifest.origin.work,
  library: manifest.origin.library,
  generation: manifest.generation,
  originSha256: _jsonHash(manifest.origin.toJson()),
  databaseSha256: manifest.generations.last.database,
);

Future<T> _exchangeOperation<T>(
  String step,
  Future<T> Function() action,
) async {
  try {
    return await action();
  } on _PublicationRejected catch (error) {
    _exchangeFail(error.code);
  } on _InputRejected catch (error) {
    _exchangeFail(error.code);
  } on FileSystemException catch (error) {
    _exchangeFail(_fileFailure(step, error));
  } on SqliteException catch (error) {
    _exchangeFail(_sqliteFailure(step, error));
  }
}

Future<Uint8List> _boundedFile(File file, int max) async {
  if (await _entryType(file) != FileSystemEntityType.file ||
      await file.length() > max) {
    _exchangeFail('invalid_exchange_file');
  }
  return _readExchangeStream(file.openRead(), max);
}

Future<Uint8List> _readExchangeStream(Stream<List<int>> source, int max) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in source) {
    if (chunk.length > max - bytes.length)
      _exchangeFail('exchange_size_exceeded');
    bytes.add(chunk);
  }
  return bytes.takeBytes();
}

/// Exports only the selected DB from a sealed, closed migration and the minimum
/// shared history derived from its request IDs.
Future<ProjectExchangeArchive> buildMigratedProjectExchange(
  Directory root, {
  required String operation,
  required String project,
}) => _exchangeOperation('exchange_build_failed', () {
  if (!_uuid.hasMatch(operation) || !_projectUuid.hasMatch(project)) {
    _exchangeFail('invalid_exchange_identity');
  }
  return _withPublicationLock(root, (layout) async {
    final batch = await _readCompleted(
      _batchDir(layout.published, operation),
      operation,
    );
    final work = batch.intent.projects.entries
        .where((entry) => entry.value == project)
        .firstOrNull
        ?.key;
    if (work == null) _exchangeFail('unknown_exchange_project');
    final path = _memberPath(project);
    final database = _batchFile(batch.directory, path);
    final evidence = await _boundedFile(
      _batchFile(batch.directory, _completeName),
      _metadataMax,
    );
    final evidenceHash = _hashBytes(evidence);
    if (evidenceHash != _jsonHash(batch.toJson())) {
      _exchangeFail('exchange_migration_evidence_mismatch');
    }
    final origin = _ExchangeOrigin(
      operation,
      batch.intent.library,
      work,
      project,
      batch.intent.source,
      batch.intent.version,
      evidenceHash,
      batch.hashes[path]!,
    );
    final content = await _inspectExchangeDatabase(
      database,
      origin,
      origin.originalDatabase,
    );
    final provenance = await _projectProvenance(
      batch,
      origin,
      content.missingRequests,
    );
    final parts = _ExchangeParts.build(
      origin,
      [
        (
          database: origin.originalDatabase,
          previous: _jsonHash(origin.toJson()),
        ),
      ],
      {
        'project.sqlite': await _boundedFile(database, exchangeMaxBytes),
        'provenance.json': provenance,
        'references.json': content.references,
      },
    );
    _validateProvenance(provenance, origin, content.missingRequests);
    return ProjectExchangeArchive._(parts);
  });
});

Directory _exchangeProjectRoot(_PublicationLayout layout, String id) =>
    _batchDir(_batchDir(layout.root, 'exchanged'), id);
Directory _exchangeGenerations(Directory project) =>
    _batchDir(project, 'generations');
String _generationFolder(int number) => number.toString().padLeft(8, '0');
Directory _exchangeGeneration(Directory project, int number) =>
    _batchDir(_exchangeGenerations(project), _generationFolder(number));

Future<List<ExchangeHistoryOmission>> _verifyExchangeParts(
  _ExchangeParts parts,
  Directory directory,
) async {
  final manifest = parts.manifest;
  final content = await _inspectExchangeDatabase(
    _batchFile(directory, 'project.sqlite'),
    manifest.origin,
    manifest.generations.last.database,
  );
  if (_hashBytes(content.references) !=
      manifest.payloads['references.json']!.sha) {
    _exchangeFail('exchange_reference_mismatch');
  }
  return _validateProvenance(
    parts.entries['provenance.json']!,
    manifest.origin,
    content.missingRequests,
  );
}

const _generationCommitName = 'commit.json';

_Json _generationCommit(_ExchangeManifest manifest, String seal) => {
  'format': 1,
  'project': manifest.origin.project,
  'generation': manifest.generation,
  'manifestSha256': seal,
};

Future<void> _verifyGenerationCommit(
  Directory directory,
  _ExchangeManifest manifest,
  String seal,
) async {
  final record = await _boundedFile(
    _batchFile(directory, _generationCommitName),
    _metadataMax,
  );
  if (_hashBytes(record) != _jsonHash(_generationCommit(manifest, seal))) {
    _exchangeFail('generation_commit_mismatch');
  }
}

Future<void> _commitGeneration(Directory directory, _ExchangeParts parts) =>
    _writeManifest(
      directory,
      _generationCommitName,
      _generationCommit(parts.manifest, parts.seal),
    );

Future<_ExchangeParts> _loadExchangeParts(
  Directory generation, {
  bool committed = true,
}) async {
  if (await _entryType(generation) != FileSystemEntityType.directory ||
      !_sameMembers(
        (await _listDir(generation).map(_entryName).toList())
            .toSet(),
        {..._exchangeNames, if (committed) _generationCommitName},
      ))
    _exchangeFail('invalid_generation_membership');
  final entries = {
    for (final name in _exchangeNames)
      name: await _boundedFile(
        _batchFile(generation, name),
        name == 'project.sqlite' ? exchangeMaxBytes : _metadataMax,
      ),
  };
  final parts = _ExchangeParts.parse(entries);
  if (committed)
    await _verifyGenerationCommit(generation, parts.manifest, parts.seal);
  await _verifyExchangeParts(parts, generation);
  return parts;
}

typedef _CurrentExchange = ({_ExchangeParts parts, Directory directory});

Future<_CurrentExchange> _readCurrentExchange(
  Directory project,
  String id,
) async {
  final generations = _exchangeGenerations(project);
  if (await _entryType(project) != FileSystemEntityType.directory ||
      await _entryType(generations) != FileSystemEntityType.directory) {
    _exchangeFail('invalid_exchange_project_directory');
  }
  final sequence = <int, Directory>{};
  await for (final entry in _listDir(generations)) {
    final name = _entryName(entry);
    final number = int.tryParse(name);
    if (number == null ||
        number < 0 ||
        number > 1023 ||
        name != _generationFolder(number) ||
        await _entryType(entry) != FileSystemEntityType.directory) {
      _exchangeFail('invalid_generation_directory');
    }
    sequence[number] = _exchangeGeneration(project, number);
  }
  if (sequence.isEmpty) _exchangeFail('missing_exchange_generation');
  final latest = sequence.keys.reduce((a, b) => a > b ? a : b);
  final directory = sequence.remove(latest)!;
  final parts = await _loadExchangeParts(directory);
  final manifest = parts.manifest;
  if (manifest.origin.project != id || manifest.generation != latest) {
    _exchangeFail('generation_identity_mismatch');
  }
  // Local predecessors retain only their manifest after retirement. Imported
  // chains may begin at a nonzero generation.
  final recorded = sequence.keys.toList()..sort();
  for (final (index, number) in recorded.indexed) {
    if (number != latest - recorded.length + index)
      _exchangeFail('generation_gap');
    final priorDir = sequence[number]!;
    final priorBytes = await _boundedFile(
      _batchFile(priorDir, 'manifest.json'),
      _metadataMax,
    );
    final predecessor = _ExchangeManifest.parse(priorBytes);
    await _verifyGenerationCommit(
      priorDir,
      predecessor,
      _hashBytes(priorBytes),
    );
    if (predecessor.generation != number ||
        _jsonHash(predecessor.origin.toJson()) !=
            _jsonHash(manifest.origin.toJson()) ||
        predecessor.generations.last != manifest.generations[number] ||
        predecessor.payloads['provenance.json'] !=
            manifest.payloads['provenance.json']) {
      _exchangeFail('generation_predecessor_mismatch');
    }
  }
  return (parts: parts, directory: directory);
}

Future<void> _writeExchangePayload(
  Directory directory,
  String name,
  Uint8List bytes,
) async {
  final file = _batchFile(directory, name);
  await file.create(exclusive: true);
  await file.writeAsBytes(bytes, flush: true);
}

Future<void> _removeRetiredPayloads(Directory project, int current) async {
  final generations = _exchangeGenerations(project);
  await for (final entry in _listDir(generations)) {
    final name = _entryName(entry);
    if (name == _generationFolder(current)) continue;
    final directory = _batchDir(generations, name);
    for (final name in _exchangePayloads) {
      final retired = _batchFile(directory, name);
      if (await _entryType(retired) == FileSystemEntityType.file)
        await retired.delete();
    }
  }
}

Future<ExchangeCatalog> _collectExchangeCatalog(
  _PublicationLayout layout, {
  void Function(_CurrentExchange)? onVerified,
}) async {
  final projects = <ExchangeProject>[];
  final rejected = <String, String>{};
  final base = _batchDir(layout.root, 'exchanged');
  await _ensureDirectory(base);
  await for (final entry in _listDir(base)) {
    final id = _entryName(entry);
    try {
      if (!_projectUuid.hasMatch(id))
        _exchangeFail('invalid_exchange_identity');
      final current = await _readCurrentExchange(
        _exchangeProjectRoot(layout, id),
        id,
      );
      projects.add(_describeExchange(current.parts.manifest));
      onVerified?.call(current);
    } on ExchangeException catch (error) {
      rejected[id] = error.code;
    } on FileSystemException catch (error) {
      rejected[id] = _fileFailure('exchange_catalog_read_failed', error);
    }
  }
  projects.sort((left, right) => left.project.compareTo(right.project));
  final seen = <(String, String), String>{};
  for (final project in projects) {
    final other = seen.putIfAbsent((
      project.library,
      project.work,
    ), () => project.project);
    if (other != project.project) {
      rejected[project.project] = 'exchange_work_collision';
      rejected[other] = 'exchange_work_collision';
    }
  }
  return ExchangeCatalog._(
    projects.where((item) => !rejected.containsKey(item.project)),
    rejected,
  );
}

Future<void> _writeExchangeCatalog(
  _PublicationLayout layout,
  ExchangeCatalog catalog,
) async {
  const name = 'exchange-catalog.json';
  final target = _batchFile(layout.root, name);
  if (!{
    FileSystemEntityType.file,
    FileSystemEntityType.notFound,
  }.contains(await _entryType(target))) {
    _exchangeFail('invalid_exchange_catalog_path');
  }
  final stage = await layout.staging.createTemp('.exchange-catalog-');
  try {
    final cache = {
      'format': 1,
      'projects': [
        for (final project in catalog.projects)
          {
            'project': project.project,
            'work': project.work,
            'library': project.library,
            'generation': project.generation,
            'originSha256': project.originSha256,
            'databaseSha256': project.databaseSha256,
          },
      ],
    };
    await _writeManifest(stage, name, cache);
    await _batchFile(stage, name).rename(target.path);
    if (jsonEncode(await _readManifest(target)) != jsonEncode(cache)) {
      _exchangeFail('exchange_catalog_reopen_mismatch');
    }
  } finally {
    await stage.delete(recursive: true);
  }
}

Future<ExchangeCatalog> rebuildExchangeCatalog(Directory root) =>
    _exchangeOperation(
      'exchange_catalog_write_failed',
      () => _withPublicationLock(root, (layout) async {
        final result = await _collectExchangeCatalog(layout);
        await _writeExchangeCatalog(layout, result);
        return result;
      }),
    );

Future<ExchangeReceipt> importProjectExchangeStream(
  Directory root,
  Stream<List<int>>? input, {
  Future<void> Function(ExchangeCheckpoint)? onCheckpoint,
}) async {
  if (input == null)
    return ExchangeReceipt._(ExchangeImportStatus.cancelled, null, []);
  // Header, complete local/central layout, manifest and sizes are checked
  // before creating any extracted files.
  final bytes = await _exchangeOperation(
    'exchange_input_failed',
    () => _readExchangeStream(input, exchangeMaxBytes),
  );
  final parts = _ExchangeParts.parse(_decodeExchangeZip(bytes));
  return _exchangeOperation(
    'exchange_install_failed',
    () => _withPublicationLock(root, (layout) async {
      final stage = await layout.staging.createTemp('.exchange-import-');
      try {
        final manifest = parts.manifest;
        final entry = _batchDir(stage, 'project');
        final generation = await _exchangeGeneration(
          entry,
          manifest.generation,
        ).create(recursive: true);
        for (final name in _exchangeNames) {
          await _writeExchangePayload(generation, name, parts.entries[name]!);
          if (name == 'project.sqlite')
            await onCheckpoint?.call(ExchangeCheckpoint.extracting);
        }
        final verified = await _loadExchangeParts(generation, committed: false);
        if (verified.seal != parts.seal)
          _exchangeFail('exchange_stage_changed');
        final omissions = await _verifyExchangeParts(verified, generation);
        final id = manifest.origin.project;
        final discovered = await _collectExchangeCatalog(layout);
        final published = await _scanPublished(layout.published);
        if (discovered.rejected.isNotEmpty || published.issues.isNotEmpty) {
          _exchangeFail('exchange_destination_requires_review');
        }
        if (published.batches.any(
          (batch) =>
              batch.intent.projects.containsValue(id) ||
              (batch.intent.library == manifest.origin.library &&
                  batch.intent.projects.containsKey(manifest.origin.work)),
        )) {
          _exchangeFail('exchange_uuid_collision');
        }
        if (discovered.projects.any(
          (item) =>
              item.project != id &&
              item.work == manifest.origin.work &&
              item.library == manifest.origin.library,
        )) {
          _exchangeFail('exchange_work_collision');
        }
        final target = _exchangeProjectRoot(layout, id);
        if (await _entryType(target) != FileSystemEntityType.notFound) {
          final current = await _readCurrentExchange(target, id);
          if (current.parts.seal != parts.seal)
            _exchangeFail('exchange_uuid_collision');
          await _writeExchangeCatalog(layout, discovered);
          return ExchangeReceipt._(
            ExchangeImportStatus.alreadyImported,
            _describeExchange(manifest),
            omissions,
          );
        }
        await onCheckpoint?.call(ExchangeCheckpoint.beforeInstall);
        if ((await _loadExchangeParts(generation, committed: false)).seal !=
            parts.seal) {
          _exchangeFail('exchange_stage_changed');
        }
        if (await _entryType(target) != FileSystemEntityType.notFound)
          _exchangeFail('exchange_uuid_collision');
        await _commitGeneration(generation, parts);
        await entry.rename(target.path);
        await onCheckpoint?.call(ExchangeCheckpoint.installed);
        final reopened = await _readCurrentExchange(target, id);
        if (reopened.parts.seal != parts.seal)
          _exchangeFail('exchange_reopen_mismatch');
        final registered = await _collectExchangeCatalog(layout);
        await _writeExchangeCatalog(layout, registered);
        final description = _describeExchange(manifest);
        if (!registered.projects.contains(description))
          _exchangeFail('exchange_registration_failed');
        return ExchangeReceipt._(
          ExchangeImportStatus.imported,
          description,
          omissions,
        );
      } finally {
        await stage.delete(recursive: true);
      }
    }),
  );
}

Future<ProjectExchangeArchive> buildCurrentProjectExchange(
  Directory root,
  String project,
) => _exchangeOperation(
  'exchange_build_failed',
  () => _withPublicationLock(root, (layout) async {
    if (!_projectUuid.hasMatch(project))
      _exchangeFail('invalid_exchange_identity');
    final current = await _readCurrentExchange(
      _exchangeProjectRoot(layout, project),
      project,
    );
    return ProjectExchangeArchive._(current.parts);
  }),
);

/// Tool-only edit: append one revision to an existing document in a verified
/// snapshot. The previous revision, and all other owned history, are retained.
Future<ExchangeProject> saveSyntheticExchangeRevision(
  Directory root,
  String project, {
  required String document,
  required String body,
  required String created,
  Future<void> Function(ExchangeCheckpoint)? onCheckpoint,
}) => _exchangeOperation(
  'exchange_save_failed',
  () => _withPublicationLock(root, (layout) async {
    if (!_projectUuid.hasMatch(project))
      _exchangeFail('invalid_exchange_identity');
    final target = _exchangeProjectRoot(layout, project);
    final current = await _readCurrentExchange(target, project);
    final manifest = current.parts.manifest;
    final number = manifest.generation + 1;
    if (number > 1023) _exchangeFail('generation_limit');
    final next = await layout.staging.createTemp('.exchange-save-');
    try {
      final database = _batchFile(next, 'project.sqlite');
      final input = openSqliteDatabase(
        _batchFile(current.directory, 'project.sqlite').path,
        mode: OpenMode.readOnly,
      );
      try {
        final output = openSqliteDatabase(database.path);
        try {
          await input.backup(output).drain<void>();
          output.execute('PRAGMA journal_mode=DELETE');
          output.execute('PRAGMA foreign_keys=ON');
          final rows = output.select('SELECT head FROM documents WHERE id=?', [
            document,
          ]);
          if (rows.length != 1) _exchangeFail('unknown_exchange_document');
          final rev = (rows.single['head'] as int) + 1;
          output.execute('BEGIN IMMEDIATE');
          output.execute('INSERT INTO revisions VALUES (?,?,?,?)', [
            document,
            rev,
            body,
            created,
          ]);
          output.execute('UPDATE documents SET head=? WHERE id=?', [
            rev,
            document,
          ]);
          output.execute('COMMIT');
        } finally {
          output.close();
        }
      } finally {
        input.close();
      }
      final payload = await _boundedFile(database, exchangeMaxBytes);
      final fingerprint = _hashBytes(payload);
      final ref = await _inspectExchangeDatabase(
        database,
        manifest.origin,
        fingerprint,
      );
      final provenance = current.parts.entries['provenance.json']!;
      final parts = _ExchangeParts.build(
        manifest.origin,
        [
          ...manifest.generations,
          (
            database: fingerprint,
            previous: _jsonHash(
              _generationJson(manifest.generation, manifest.generations.last),
            ),
          ),
        ],
        {
          'project.sqlite': payload,
          'provenance.json': provenance,
          'references.json': ref.references,
        },
      );
      for (final name in _exchangeNames.where(
        (name) => name != 'project.sqlite',
      )) {
        await _writeExchangePayload(next, name, parts.entries[name]!);
      }
      await _verifyExchangeParts(parts, next);
      await onCheckpoint?.call(ExchangeCheckpoint.generationPrepared);
      final sealed = await _loadExchangeParts(next, committed: false);
      if (sealed.seal != parts.seal)
        _exchangeFail('exchange_generation_changed');
      final destination = _exchangeGeneration(target, number);
      if (await _entryType(destination) != FileSystemEntityType.notFound) {
        _exchangeFail('exchange_generation_collision');
      }
      await _commitGeneration(next, parts);
      await next.rename(destination.path);
      final reopened = await _readCurrentExchange(target, project);
      if (reopened.parts.seal != parts.seal)
        _exchangeFail('exchange_reopen_mismatch');
      await _removeRetiredPayloads(target, number);
      final registered = await _collectExchangeCatalog(layout);
      await _writeExchangeCatalog(layout, registered);
      final description = _describeExchange(reopened.parts.manifest);
      if (!registered.projects.contains(description))
        _exchangeFail('exchange_registration_failed');
      return description;
    } finally {
      if (await next.exists()) await next.delete(recursive: true);
    }
  }),
);
