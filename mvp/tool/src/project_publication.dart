part of 'sqlite_audit.dart';

enum PublicationCheckpoint {
  beforeStage,
  firstDatabase,
  laterDatabase,
  duringComparison,
  duringManifest,
  beforePublish,
  afterPublish,
  beforeRegistration,
  duringRegistration,
  afterRegistration,
  beforeReopen,
  afterReopen,
}

typedef PublicationIssue = ({
  String code,
  String? operation,
  String? peerOperation,
  String? project,
  List<MigrationIssue> details,
});

PublicationIssue _publicationIssue(
  String code, {
  String? operation,
  String? peerOperation,
  String? project,
  List<MigrationIssue> details = const [],
}) => (
  code: code,
  operation: operation,
  peerOperation: peerOperation,
  project: project,
  details: List.unmodifiable(details),
);

PublicationIssue _rejectionIssue(
  _PublicationRejected error,
  String? operation,
) => _publicationIssue(
  error.code,
  operation: operation,
  project: error.project,
  details: error.details,
);

class SyntheticPublicationResult {
  SyntheticPublicationResult._(
    this.directory,
    Iterable<PublicationIssue> issues,
  ) : issues = List.unmodifiable(issues);

  final Directory? directory;
  final List<PublicationIssue> issues;
  bool get passed => directory != null && issues.isEmpty;
}

class _PublicationLayout {
  _PublicationLayout(this.root)
    : staging = _batchDir(root, '.staging'),
      published = _batchDir(root, 'published');

  final Directory root;
  final Directory staging;
  final Directory published;
}

const _rootMarker = '.synthetic-publication-v1';
const _lockName = '.publication.lock';
final _activePublications = <String>{};

Future<T> _withPublicationLock<T>(
  Directory root,
  Future<T> Function(_PublicationLayout) work,
) async {
  if (await _entryType(root) != FileSystemEntityType.directory) {
    throw const _PublicationRejected('invalid_publication_root');
  }
  final canonical = await root.resolveSymbolicLinks();
  final key = Platform.isWindows ? canonical.toLowerCase() : canonical;
  if (!_activePublications.add(key)) {
    throw const _PublicationRejected('publication_busy');
  }
  RandomAccessFile? lock;
  try {
    final resolved = Directory(canonical);
    final lockFile = _batchFile(resolved, _lockName);
    final lockType = await _entryType(lockFile);
    if (lockType != FileSystemEntityType.file &&
        lockType != FileSystemEntityType.notFound) {
      throw const _PublicationRejected('invalid_lock_file');
    }
    final marker = _batchFile(resolved, _rootMarker);
    if (await _entryType(marker) == FileSystemEntityType.notFound &&
        (await resolved.list(followLinks: false).toList()).any(
          (entry) =>
              !{_lockName, '$_rootMarker.tmp'}.contains(_entryName(entry)),
        )) {
      throw const _PublicationRejected('publication_root_not_empty');
    }
    lock = await lockFile.open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.exclusive);
    } on FileSystemException {
      throw const _PublicationRejected('publication_busy');
    }
    if (await _entryType(marker) == FileSystemEntityType.notFound) {
      final pending = _batchFile(resolved, '$_rootMarker.tmp');
      if (await _entryType(pending) == FileSystemEntityType.file) {
        await pending.delete();
      }
      await _writeManifest(resolved, _rootMarker, {'syntheticPublication': 1});
    }
    if (jsonEncode(await _readManifest(marker)) !=
        '{"syntheticPublication":1}') {
      throw const _PublicationRejected('invalid_publication_root');
    }
    final layout = _PublicationLayout(resolved);
    await _ensureDirectory(layout.staging);
    await _ensureDirectory(layout.published);
    return await work(layout);
  } finally {
    try {
      await lock?.close();
    } finally {
      _activePublications.remove(key);
    }
  }
}

/// Operates in an empty or previously initialized synthetic workspace.
/// Keep the same operation and library IDs on restart.
Future<SyntheticPublicationResult> publishSyntheticMigration(
  File source,
  Directory root, {
  required String operation,
  required String library,
  Map<String, String>? projectIds,
  String? expectedSourceSha256,
  Future<void> Function(PublicationCheckpoint)? onCheckpoint,
}) async {
  if (!_uuid.hasMatch(operation) || !_uuid.hasMatch(library)) {
    return SyntheticPublicationResult._(null, [
      _publicationIssue('invalid_operation_or_library_id'),
    ]);
  }
  var step = 'publication_access_failed';
  try {
    return await _withPublicationLock(root, (layout) async {
      if (await _entryType(source) == FileSystemEntityType.file) {
        final resolved = File(await source.resolveSymbolicLinks()).uri
            .toString();
        final rootUri = layout.root.uri.toString();
        if (Platform.isWindows
            ? resolved.toLowerCase().startsWith(rootUri.toLowerCase())
            : resolved.startsWith(rootUri)) {
          throw const _PublicationRejected('source_inside_publication_root');
        }
      }
      final scan = await _scanPublished(layout.published);
      if (scan.issues.isNotEmpty) {
        return SyntheticPublicationResult._(null, scan.issues);
      }
      final published = scan.batches
          .where((batch) => batch.intent.operation == operation)
          .firstOrNull;
      final stage = _batchDir(layout.staging, operation);
      final staged = await _readStage(stage, operation);
      if (published != null && staged.attempt != null) {
        throw const _PublicationRejected('ambiguous_operation_stage');
      }
      final saved = published?.intent ?? staged.intent;
      final plan = await planSyntheticMigration(
        source,
        library: library,
        projectIds: saved?.projects ?? projectIds,
      );
      if (!plan.passed) {
        throw _PublicationRejected(
          'migration_plan_rejected',
          details: [
            ...plan.issues,
            for (final issue in plan.sourceIssues.where(
              (issue) => issue.blocking,
            ))
              _migrationIssue(
                issue.code,
                table: issue.table,
                record: issue.record,
              ),
          ],
        );
      }
      final intent = _PublicationIntent.fromPlan(operation, plan);
      if (expectedSourceSha256 != null &&
          plan.sourceSha256 != expectedSourceSha256) {
        throw const _PublicationRejected('source_changed_after_preview');
      }
      if ((saved != null && !saved.matches(intent)) ||
          (staged.intent != null && !staged.intent!.matches(intent)) ||
          (projectIds != null &&
              !_sameStringMap(projectIds, intent.projects))) {
        throw const _PublicationRejected('operation_identity_mismatch');
      }
      for (final other in scan.batches) {
        if (other.intent.operation == operation) continue;
        final conflict = _identityConflict(intent, other.intent);
        if (conflict != null) {
          return SyntheticPublicationResult._(null, [
            _publicationIssue(
              conflict,
              operation: operation,
              peerOperation: other.intent.operation,
            ),
          ]);
        }
      }

      final target = _batchDir(layout.published, operation);
      if (published == null) {
        step = 'stage_write_failed';
        await _ensureDirectory(stage);
        if (staged.intent == null) {
          final pending = _batchFile(stage, '$_intentName.tmp');
          if (await _entryType(pending) == FileSystemEntityType.file) {
            await pending.delete();
          }
          await _writeManifest(stage, _intentName, intent.toJson());
        }
        await onCheckpoint?.call(PublicationCheckpoint.beforeStage);
        final ready = await _prepareStage(
          source,
          plan,
          intent,
          stage,
          staged.attempt,
          onCheckpoint,
        );

        step = 'publication_rename_failed';
        await onCheckpoint?.call(PublicationCheckpoint.beforePublish);
        if (await _entryType(target) != FileSystemEntityType.notFound) {
          throw const _PublicationRejected('published_destination_exists');
        }
        try {
          await _requireStandalone(source);
          if ((await _fileHash(source)).toString() != intent.source) {
            throw const _PublicationRejected('operation_identity_mismatch');
          }
          await _requireStandalone(source);
        } on _InputRejected catch (error) {
          throw _PublicationRejected(error.code);
        }
        final checked = await _readCompleted(ready.directory, operation);
        if (jsonEncode(checked.toJson()) != jsonEncode(ready.toJson())) {
          throw const _PublicationRejected('sealed_manifest_changed');
        }
        await ready.directory.rename(target.path);
        await onCheckpoint?.call(PublicationCheckpoint.afterPublish);

        step = 'published_read_failed';
        final actual = await _readCompleted(target, operation);
        if (jsonEncode(actual.toJson()) != jsonEncode(ready.toJson())) {
          throw const _PublicationRejected('published_manifest_changed');
        }
        scan.batches.add(actual);
      } else {
        step = 'published_comparison_failed';
        await _requireFullComparison(source, published, plan);
      }

      step = 'catalog_write_failed';
      await onCheckpoint?.call(PublicationCheckpoint.beforeRegistration);
      await _writeCatalog(
        layout,
        scan,
        duringRegistration: onCheckpoint == null
            ? null
            : () => onCheckpoint(PublicationCheckpoint.duringRegistration),
      );
      await onCheckpoint?.call(PublicationCheckpoint.afterRegistration);
      step = 'final_reopen_failed';
      await onCheckpoint?.call(PublicationCheckpoint.beforeReopen);
      final finalScan = await _scanPublished(layout.published);
      final changed = !_samePublishedBatches(scan, finalScan);
      // Withdraw entries if any batch failed verification between registration
      // and the final reopen. The catalog itself can always be rebuilt.
      if (changed || finalScan.issues.isNotEmpty) {
        await _writeCatalog(layout, finalScan);
        return SyntheticPublicationResult._(null, [
          ...finalScan.issues,
          _publicationIssue(
            'publication_changed_during_registration',
            operation: operation,
          ),
        ]);
      }
      await _confirmCatalog(layout, finalScan);
      await onCheckpoint?.call(PublicationCheckpoint.afterReopen);

      if (await _entryType(stage) == FileSystemEntityType.directory) {
        final savedIntent = _batchFile(stage, _intentName);
        if (await _entryType(savedIntent) == FileSystemEntityType.file) {
          await savedIntent.delete();
        }
        await stage.delete();
      }
      return SyntheticPublicationResult._(target, const []);
    });
  } on _PublicationRejected catch (error) {
    return SyntheticPublicationResult._(null, [
      _rejectionIssue(error, operation),
    ]);
  } on FileSystemException catch (error) {
    return SyntheticPublicationResult._(null, [
      _publicationIssue(_fileFailure(step, error), operation: operation),
    ]);
  } on SqliteException catch (error) {
    return SyntheticPublicationResult._(null, [
      _publicationIssue(_sqliteFailure(step, error), operation: operation),
    ]);
  }
}

bool _sameStringMap(Map<String, String> left, Map<String, String> right) =>
    left.length == right.length &&
    left.entries.every((entry) => right[entry.key] == entry.value);

bool _samePublishedBatches(_PublishedScan first, _PublishedScan second) {
  final expected = {
    for (final batch in first.batches)
      batch.intent.operation: jsonEncode(batch.toJson()),
  };
  return expected.length == second.batches.length &&
      second.batches.every(
        (batch) =>
            expected[batch.intent.operation] == jsonEncode(batch.toJson()),
      );
}

Future<({_PublicationIntent? intent, Directory? attempt})> _readStage(
  Directory stage,
  String operation,
) async {
  final type = await _entryType(stage);
  if (type == FileSystemEntityType.notFound)
    return (intent: null, attempt: null);
  if (type != FileSystemEntityType.directory) {
    throw const _PublicationRejected('invalid_operation_stage');
  }
  final entries = await _listDir(stage).toList();
  final hasIntent = entries.any((entry) => _entryName(entry) == _intentName);
  final attempts = <Directory>[];
  for (final entry in entries) {
    final name = _entryName(entry);
    if (name == _intentName ||
        (!hasIntent &&
            name == '$_intentName.tmp' &&
            await _entryType(entry) == FileSystemEntityType.file)) {
      continue;
    }
    if (!hasIntent ||
        !name.startsWith(_attemptPrefix) ||
        await _entryType(entry) != FileSystemEntityType.directory) {
      throw const _PublicationRejected('invalid_operation_stage');
    }
    attempts.add(_batchDir(stage, name));
  }
  if (attempts.length > 1)
    throw const _PublicationRejected('ambiguous_operation_stage');
  final intent = hasIntent
      ? _PublicationIntent.parse(
          await _readManifest(_batchFile(stage, _intentName)),
        )
      : null;
  if (intent != null && intent.operation != operation) {
    throw const _PublicationRejected('operation_identity_mismatch');
  }
  return (intent: intent, attempt: attempts.firstOrNull);
}

Future<void> _requireFullComparison(
  File source,
  _CompletedBatch completed,
  MigrationPlan plan,
) async {
  final compared = <String, String>{};
  final verification = await _compareProjectDatabases(
    source,
    completed.directory,
    plan,
    publicationFiles: {_completeName},
    comparedDatabase: (project, digest) =>
        compared[_memberPath(project)] = digest.toString(),
  );
  if (!verification.passed) {
    throw _PublicationRejected(
      'full_comparison_failed',
      details: verification.issues,
    );
  }
  if (!_sameStringMap(completed.hashes, compared)) {
    throw const _PublicationRejected('compared_database_changed');
  }
}

Future<_CompletedBatch> _prepareStage(
  File source,
  MigrationPlan plan,
  _PublicationIntent intent,
  Directory stage,
  Directory? previous,
  Future<void> Function(PublicationCheckpoint)? checkpoint,
) async {
  if (previous != null) {
    if (await _entryType(_batchFile(previous, _completeName)) !=
        FileSystemEntityType.notFound) {
      final sealed = await _readCompleted(previous, intent.operation);
      if (!sealed.intent.matches(intent)) {
        throw const _PublicationRejected('operation_identity_mismatch');
      }
      await _requireFullComparison(source, sealed, plan);
      return sealed;
    }
    await previous.delete(recursive: true);
  }
  var writes = 0;
  final compared = <String, String>{};
  final split = await _splitSyntheticDatabase(
    source,
    plan,
    stage,
    comparedDatabase: (project, digest) =>
        compared[_memberPath(project)] = digest.toString(),
    whileWriting: checkpoint == null
        ? null
        : (_) async {
            switch (++writes) {
              case 1:
                await checkpoint(PublicationCheckpoint.firstDatabase);
              case 3:
                await checkpoint(PublicationCheckpoint.laterDatabase);
            }
          },
    duringComparison: checkpoint == null
        ? null
        : () => checkpoint(PublicationCheckpoint.duringComparison),
  );
  final batchDirectory = split.batch;
  if (batchDirectory == null) {
    throw _PublicationRejected(
      'stage_generation_failed',
      details: split.verification.issues,
    );
  }

  final ready = await _inspectBatch(
    batchDirectory,
    intent,
    sealedHashes: compared,
  );
  await _writeManifest(
    ready.directory,
    _completeName,
    ready.toJson(),
    duringWrite: checkpoint == null
        ? null
        : () => checkpoint(PublicationCheckpoint.duringManifest),
  );
  final sealed = await _readCompleted(ready.directory, intent.operation);
  if (jsonEncode(ready.toJson()) != jsonEncode(sealed.toJson())) {
    throw const _PublicationRejected('sealed_manifest_changed');
  }
  return sealed;
}
