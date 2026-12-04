part of 'sqlite_audit.dart';

const _intentName = 'intent.json';
const _completeName = 'complete.json';
const _archiveName = 'library.sqlite';
const _projectName = 'project.sqlite';
const _attemptPrefix = '.project-migration-';
final _sha256 = RegExp(r'^[0-9a-f]{64}$');

String _entryName(FileSystemEntity entry) =>
    entry.uri.pathSegments.lastWhere((part) => part.isNotEmpty);

File _batchFile(Directory parent, String name) =>
    File.fromUri(parent.uri.resolve(name));

Directory _batchDir(Directory parent, String name) =>
    Directory.fromUri(parent.uri.resolve('$name/'));

Future<FileSystemEntityType> _entryType(FileSystemEntity entry) =>
    FileSystemEntity.type(entry.path, followLinks: false);

Stream<FileSystemEntity> _listDir(Directory directory) =>
    Directory(windowsLongPath(directory.path)).list(followLinks: false);

Future<void> _ensureDirectory(Directory directory) async {
  if (await _entryType(directory) == FileSystemEntityType.notFound) {
    await directory.create();
  }
  if (await _entryType(directory) != FileSystemEntityType.directory) {
    throw const _PublicationRejected('invalid_directory');
  }
}

bool _sameMembers(Set<String> left, Set<String> right) =>
    left.length == right.length && left.containsAll(right);

String _fileFailure(String step, FileSystemException error) {
  final errno = error.osError?.errorCode;
  if (Platform.isWindows ? errno == 112 || errno == 39 : errno == 28) {
    return '${step}_no_space';
  }
  if (Platform.isWindows ? errno == 5 : errno == 13 || errno == 1) {
    return '${step}_access_denied';
  }
  if (Platform.isWindows
      ? errno == 206
      : (Platform.isMacOS || Platform.isIOS)
      ? errno == 63
      : errno == 36) {
    return '${step}_path_too_long';
  }
  return step;
}

String _sqliteFailure(String step, SqliteException error) =>
    switch (error.resultCode) {
      SqlError.SQLITE_FULL => '${step}_no_space',
      SqlError.SQLITE_READONLY ||
      SqlError.SQLITE_PERM => '${step}_access_denied',
      SqlError.SQLITE_CANTOPEN => '${step}_cantopen',
      _ => step,
    };

String _memberPath(String? project) =>
    project == null ? _archiveName : '$project/$_projectName';

class _PublicationRejected implements Exception {
  const _PublicationRejected(
    this.code, {
    this.project,
    this.details = const [],
  });
  final String code;
  final String? project;
  final List<MigrationIssue> details;
}

Never _badManifest() => throw const _PublicationRejected('invalid_manifest');

Map<String, Object?> _object(Object? value) {
  if (value is! Map<String, dynamic>) _badManifest();
  return value;
}

String _matchingString(Object? value, RegExp regex) {
  if (value is! String || !regex.hasMatch(value)) _badManifest();
  return value;
}

class _PublicationIntent {
  _PublicationIntent({
    required this.operation,
    required this.library,
    required this.source,
    required this.version,
    required this.projects,
    required this.entities,
  });

  factory _PublicationIntent.fromPlan(String operation, MigrationPlan plan) =>
      _PublicationIntent(
        operation: operation,
        library: plan.library,
        source: plan._source.digest.toString(),
        version: plan._source.inventory.schemaVersion!,
        projects: {
          for (final work in plan.projects.keys.toList()..sort())
            work: plan.projects[work]!,
        },
        entities: {
          for (final (domain, id, _) in plan._entityIds())
            _recordKey([domain, id]),
        },
      );

  factory _PublicationIntent.parse(Object? value) {
    final json = _object(value);
    final projectMap = _object(json['projects']);
    final projects = {
      for (final work in projectMap.keys.toList()..sort())
        work: _matchingString(projectMap[work], _projectUuid),
    };
    final entities = json['entities'];
    final version = json['sourceVersion'];
    if (json['format'] != 1 ||
        version is! int ||
        !const [1, 2, 3].contains(version) ||
        entities is! List ||
        projects.containsKey('') ||
        projects.values.toSet().length != projects.length) {
      _badManifest();
    }
    final intent = _PublicationIntent(
      operation: _matchingString(json['operation'], _uuid),
      library: _matchingString(json['library'], _uuid),
      source: _matchingString(json['sourceSha256'], _sha256),
      version: version,
      projects: projects,
      entities: {for (final id in entities) _matchingString(id, _sha256)},
    );
    if (jsonEncode(intent.toJson()) != jsonEncode(json)) _badManifest();
    return intent;
  }

  final String operation;
  final String library;
  final String source;
  final int version;
  final Map<String, String> projects;
  final Set<String> entities;

  Map<String, Object?> toJson() => {
    'format': 1,
    'operation': operation,
    'library': library,
    'sourceSha256': source,
    'sourceVersion': version,
    'projects': projects,
    'entities': entities.toList()..sort(),
  };

  bool matches(_PublicationIntent other) =>
      jsonEncode(toJson()) == jsonEncode(other.toJson());
}

class _CompletedBatch {
  _CompletedBatch(this.directory, this.intent, this.hashes);

  final Directory directory;
  final _PublicationIntent intent;
  final Map<String, String> hashes;

  Map<String, Object?> toJson() => {'intent': intent.toJson(), 'files': hashes};
}

Future<Object?> _readManifest(File file) async {
  if (await _entryType(file) != FileSystemEntityType.file) _badManifest();
  try {
    final bytes = await file.readAsString();
    final value = jsonDecode(bytes);
    if (jsonEncode(value) != bytes) _badManifest();
    return value;
  } on FormatException {
    _badManifest();
  }
}

Future<void> _writeManifest(
  Directory directory,
  String name,
  Map<String, Object?> value, {
  Future<void> Function()? duringWrite,
}) async {
  final target = _batchFile(directory, name);
  final pending = _batchFile(directory, '$name.tmp');
  if (await _entryType(target) != FileSystemEntityType.notFound ||
      await _entryType(pending) != FileSystemEntityType.notFound) {
    throw const _PublicationRejected('manifest_already_exists');
  }
  await pending.create(exclusive: true);
  final data = utf8.encode(jsonEncode(value));
  final split = data.length ~/ 2;
  final handle = await pending.open(mode: FileMode.writeOnly);
  try {
    await handle.writeFrom(data, 0, split);
    await handle.flush();
    await duringWrite?.call();
    await handle.writeFrom(data, split);
    await handle.flush();
  } finally {
    await handle.close();
  }
  await pending.rename(target.path);
}

Iterable<({String name, String? work, String? project})> _batchMembers(
  _PublicationIntent intent,
) sync* {
  yield (name: _archiveName, work: null, project: null);
  for (final MapEntry(key: work, value: project) in intent.projects.entries) {
    yield (name: '$project/$_projectName', work: work, project: project);
  }
}

Future<_CompletedBatch> _inspectBatch(
  Directory directory,
  _PublicationIntent intent, {
  Map<String, String>? sealedHashes,
  bool manifestPresent = false,
}) async {
  final expected = {
    _archiveName,
    ...intent.projects.values,
    if (manifestPresent) _completeName,
  };
  if (await _entryType(directory) != FileSystemEntityType.directory ||
      !_sameMembers(
        expected,
        (await _listDir(directory).toList())
            .map(_entryName)
            .toSet(),
      )) {
    throw const _PublicationRejected('invalid_batch_membership');
  }

  final hashes = <String, String>{};
  for (final member in _batchMembers(intent)) {
    final project = member.project;
    if (project != null) {
      final folder = _batchDir(directory, project);
      if (await _entryType(folder) != FileSystemEntityType.directory ||
          !_sameMembers(
            {_projectName},
            (await _listDir(folder).toList())
                .map(_entryName)
                .toSet(),
          )) {
        throw _PublicationRejected(
          'invalid_project_membership',
          project: project,
        );
      }
    }
    final issues = <MigrationIssue>[];
    void report(String code, {String? table, String? record, String? column}) {
      issues.add(
        _migrationIssue(
          code,
          table: table,
          record: record,
          column: column,
          project: project,
        ),
      );
    }

    final file = _batchFile(directory, member.name);
    await _inspectDetached(file, report, (db, digest) {
      hashes[member.name] = digest.toString();
      if (sealedHashes != null &&
          sealedHashes[member.name] != hashes[member.name]) {
        report('sealed_database_changed');
        return;
      }
      if (!_validateMigrationDatabase(
        db,
        archive: project == null,
        report: report,
      ))
        return;
      final metadata = db.select('SELECT * FROM migration_metadata');
      if (metadata.length != 1 ||
          metadata.single['library'] != intent.library ||
          metadata.single['source_sha256'] != intent.source ||
          metadata.single['source_version'] != intent.version ||
          metadata.single['project'] != project ||
          metadata.single['work'] != member.work) {
        report('database_identity_mismatch', table: 'migration_metadata');
      }
      if (project == null) {
        final map = db.select(
          'SELECT work,project FROM work_map ORDER BY work',
        );
        if (map.length != intent.projects.length ||
            map.any((row) => intent.projects[row['work']] != row['project'])) {
          report('work_mapping_mismatch', table: 'work_map');
        }
      } else {
        final works = db.select('SELECT id FROM works');
        if (works.length != 1 || works.single['id'] != member.work) {
          report('work_mapping_mismatch', table: 'works');
        }
      }
    });
    if (issues.isNotEmpty) {
      throw _PublicationRejected(
        issues.first.code,
        project: project,
        details: issues,
      );
    }
  }
  return _CompletedBatch(directory, intent, hashes);
}

Future<_CompletedBatch> _readCompleted(
  Directory directory,
  String operation,
) async {
  if (await _entryType(directory) != FileSystemEntityType.directory) {
    throw const _PublicationRejected('invalid_batch_membership');
  }
  final value = _object(
    await _readManifest(_batchFile(directory, _completeName)),
  );
  final intent = _PublicationIntent.parse(value['intent']);
  if (intent.operation != operation ||
      !_sameMembers(value.keys.toSet(), {'intent', 'files'}))
    _badManifest();
  final hashes = _object(value['files']);
  if (!_sameMembers(
    hashes.keys.toSet(),
    _batchMembers(intent).map((member) => member.name).toSet(),
  )) {
    _badManifest();
  }
  return _inspectBatch(
    directory,
    intent,
    manifestPresent: true,
    sealedHashes: {
      for (final MapEntry(key: path, value: digest) in hashes.entries)
        path: _matchingString(digest, _sha256),
    },
  );
}
