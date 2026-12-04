part of 'sqlite_audit.dart';

typedef _Json = Map<String, Object?>;
typedef _Generation = ({String database, String previous});

Uint8List _jsonBytes(Object? value) =>
    Uint8List.fromList(utf8.encode(jsonEncode(value)));
String _hashBytes(List<int> bytes) => sha256.convert(bytes).toString();
String _jsonHash(Object? value) => _hashBytes(_jsonBytes(value));

_Json _exchangeObject(
  Object? value,
  Set<String> keys, [
  String code = 'invalid_exchange_manifest',
]) {
  if (value is! Map<String, dynamic> ||
      !_sameMembers(value.keys.toSet(), keys)) {
    _exchangeFail(code);
  }
  return value;
}

String _exchangeString(
  Object? value, {
  RegExp? pattern,
  String code = 'invalid_exchange_manifest',
}) {
  if (value is! String ||
      value.isEmpty ||
      (pattern != null && pattern.matchAsPrefix(value)?.end != value.length)) {
    _exchangeFail(code);
  }
  return value;
}

Object? _parseExchangeJson(Uint8List data, String code) {
  if (data.isEmpty || data.length > _metadataMax) _exchangeFail(code);
  try {
    final text = utf8.decode(data);
    final value = jsonDecode(text);
    if (jsonEncode(value) != text || utf8.encode(text).length != data.length) {
      _exchangeFail(code);
    }
    return value;
  } on FormatException {
    _exchangeFail(code);
  }
}

class _ExchangeOrigin {
  _ExchangeOrigin(
    this.operation,
    this.library,
    this.work,
    this.project,
    this.source,
    this.sourceVersion,
    this.migrationManifest,
    this.originalDatabase,
  );

  factory _ExchangeOrigin.parse(Object? value) {
    final record = _exchangeObject(value, {
      'operation',
      'library',
      'work',
      'project',
      'sourceSha256',
      'sourceVersion',
      'migrationManifestSha256',
      'originalDatabaseSha256',
    });
    final version = record['sourceVersion'];
    if (version is! int || !const [1, 2, 3].contains(version))
      _exchangeFail('invalid_exchange_origin');
    return _ExchangeOrigin(
      _exchangeString(record['operation'], pattern: _uuid),
      _exchangeString(record['library'], pattern: _uuid),
      _exchangeString(record['work']),
      _exchangeString(record['project'], pattern: _projectUuid),
      _exchangeString(record['sourceSha256'], pattern: _sha256),
      version,
      _exchangeString(record['migrationManifestSha256'], pattern: _sha256),
      _exchangeString(record['originalDatabaseSha256'], pattern: _sha256),
    );
  }

  final String operation;
  final String library;
  final String work;
  final String project;
  final String source;
  final int sourceVersion;
  final String migrationManifest;
  final String originalDatabase;

  _Json toJson() => {
    'operation': operation,
    'library': library,
    'work': work,
    'project': project,
    'sourceSha256': source,
    'sourceVersion': sourceVersion,
    'migrationManifestSha256': migrationManifest,
    'originalDatabaseSha256': originalDatabase,
  };
}

_Json _generationJson(int number, _Generation record) => {
  'number': number,
  'previousSha256': record.previous,
  'databaseSha256': record.database,
};

const _exchangePayloads = {
  'project.sqlite',
  'provenance.json',
  'references.json',
};

class _ExchangeManifest {
  _ExchangeManifest(this.origin, this.generations, this.payloads);

  factory _ExchangeManifest.parse(Uint8List data) {
    final decoded = _parseExchangeJson(data, 'invalid_exchange_manifest');
    if (decoded is Map<String, dynamic> &&
        decoded.containsKey('format') &&
        (decoded['format'] is! int || decoded['format'] != 1)) {
      _exchangeFail('unsupported_exchange_version');
    }
    final manifest = _exchangeObject(decoded, {
      'format',
      'origin',
      'generations',
      'files',
    });
    final origin = _ExchangeOrigin.parse(manifest['origin']);
    final chain = manifest['generations'];
    if (chain is! List || chain.isEmpty || chain.length > 1024) {
      _exchangeFail('invalid_generation_chain');
    }
    final generations = <_Generation>[];
    var previous = _jsonHash(origin.toJson());
    for (var number = 0; number < chain.length; number++) {
      final record = _exchangeObject(chain[number], {
        'number',
        'previousSha256',
        'databaseSha256',
      }, 'invalid_generation_chain');
      final database = _exchangeString(
        record['databaseSha256'],
        pattern: _sha256,
        code: 'invalid_generation_chain',
      );
      if (record['number'] != number ||
          record['previousSha256'] != previous ||
          (number == 0 && database != origin.originalDatabase) ||
          (number > 0 && database == generations.last.database)) {
        _exchangeFail('invalid_generation_chain');
      }
      generations.add((database: database, previous: previous));
      previous = _jsonHash(record);
    }
    final files = _exchangeObject(manifest['files'], _exchangePayloads);
    final payloads = <String, ({int size, String sha})>{};
    for (final name in _exchangePayloads) {
      final entry = _exchangeObject(files[name], {'size', 'sha256'});
      final size = entry['size'];
      if (size is! int || size <= 0 || size > exchangeMaxBytes)
        _exchangeFail('invalid_manifest_size');
      payloads[name] = (
        size: size,
        sha: _exchangeString(entry['sha256'], pattern: _sha256),
      );
    }
    if (generations.last.database != payloads['project.sqlite']!.sha) {
      _exchangeFail('generation_database_mismatch');
    }
    final parsed = _ExchangeManifest(origin, generations, payloads);
    if (_jsonHash(parsed.toJson()) != _hashBytes(data))
      _exchangeFail('invalid_exchange_manifest');
    return parsed;
  }

  final _ExchangeOrigin origin;
  final List<_Generation> generations;
  final Map<String, ({int size, String sha})> payloads;

  int get generation => generations.length - 1;

  _Json toJson() => {
    'format': 1,
    'origin': origin.toJson(),
    'generations': [
      for (final (number, record) in generations.indexed)
        _generationJson(number, record),
    ],
    'files': {
      for (final name in _exchangePayloads)
        name: {'size': payloads[name]!.size, 'sha256': payloads[name]!.sha},
    },
  };
}

class _ExchangeParts {
  _ExchangeParts(this.manifest, this.entries);

  factory _ExchangeParts.parse(Map<String, Uint8List> entries) {
    final manifest = _ExchangeManifest.parse(entries['manifest.json']!);
    for (final name in _exchangePayloads) {
      final entry = entries[name]!;
      final expected = manifest.payloads[name]!;
      if (entry.length != expected.size || _hashBytes(entry) != expected.sha) {
        _exchangeFail('package_hash_mismatch');
      }
    }
    return _ExchangeParts(manifest, entries);
  }

  factory _ExchangeParts.build(
    _ExchangeOrigin origin,
    List<_Generation> generations,
    Map<String, Uint8List> payloads,
  ) {
    final manifest = _ExchangeManifest(origin, generations, {
      for (final entry in payloads.entries)
        entry.key: (size: entry.value.length, sha: _hashBytes(entry.value)),
    });
    return _ExchangeParts.parse({
      'manifest.json': _jsonBytes(manifest.toJson()),
      ...payloads,
    });
  }

  final _ExchangeManifest manifest;
  final Map<String, Uint8List> entries;

  String get seal => _hashBytes(entries['manifest.json']!);
}

const _sharedOmissions = {
  'complete_receipt',
  'other_works',
  'shared_warnings',
  'shared_raw',
};

List<ExchangeHistoryOmission> _validateProvenance(
  Uint8List bytes,
  _ExchangeOrigin origin,
  Set<String> missing,
) {
  const error = 'invalid_project_provenance';
  final record = _exchangeObject(_parseExchangeJson(bytes, error), {
    'format',
    'work',
    'requests',
  }, error);
  final requests = record['requests'];
  if (record['format'] != 1 ||
      record['work'] != origin.work ||
      requests is! List)
    _exchangeFail(error);
  final seen = <String>{};
  final omissions = <ExchangeHistoryOmission>[];
  for (final item in requests) {
    final row = _exchangeObject(item, {
      'request',
      'sourceSha256',
      'mode',
      'work',
      'scope',
      'canonicalNormal',
      'omitted',
    }, error);
    final id = _exchangeString(row['request'], code: error);
    _exchangeString(row['sourceSha256'], pattern: _sha256, code: error);
    final omitted = row['omitted'];
    if (!seen.add(id) ||
        !missing.contains(id) ||
        row['work'] != origin.work ||
        row['scope'] != 'project_projection' ||
        !{'normal', 'copy'}.contains(row['mode']) ||
        row['canonicalNormal'] is! bool ||
        (row['canonicalNormal'] == true && row['mode'] != 'normal') ||
        omitted is! List ||
        omitted.toSet().length != omitted.length ||
        !omitted.every(_sharedOmissions.contains) ||
        !omitted.contains('complete_receipt') ||
        !omitted.contains('other_works')) {
      _exchangeFail(error);
    }
    omissions.add((
      request: id,
      omitted: List.unmodifiable(omitted.cast<String>()),
    ));
  }
  if (!_sameMembers(missing, seen)) _exchangeFail('missing_project_provenance');
  return omissions;
}

typedef _ExchangeDatabaseContent = ({
  Set<String> missingRequests,
  Uint8List references,
});

Future<_ExchangeDatabaseContent> _inspectExchangeDatabase(
  File file,
  _ExchangeOrigin origin,
  String expectedHash,
) async {
  String? fault;
  _ExchangeDatabaseContent? content;
  await _inspectDetached(file, (code) => fault ??= code, (db, digest) {
    void report(String code, {String? table, String? record, String? column}) =>
        fault ??= code;
    if (digest.toString() != expectedHash) {
      report('exchange_database_changed');
      return;
    }
    if (!_validateMigrationDatabase(db, archive: false, report: report)) return;
    final meta = db.select('SELECT * FROM migration_metadata');
    final works = db.select('SELECT id FROM works');
    if (meta.length != 1 ||
        works.length != 1 ||
        works.single['id'] != origin.work ||
        meta.single['work'] != origin.work ||
        meta.single['project'] != origin.project ||
        meta.single['library'] != origin.library ||
        meta.single['source_sha256'] != origin.source ||
        meta.single['source_version'] != origin.sourceVersion) {
      report('exchange_database_identity_mismatch');
      return;
    }
    content = _checkExchangeContent(db, origin);
  });
  if (fault != null) _exchangeFail(fault!);
  final local = await inspectStandaloneSyntheticProject(file);
  if (local.status == StandaloneProjectStatus.invalid) {
    _exchangeFail(local.issues.first.code);
  }
  return content!;
}

_ExchangeDatabaseContent _checkExchangeContent(
  Database db,
  _ExchangeOrigin origin, {
  void Function(_Table, String, _Values)? capture,
}) {
  final missing = db
      .select('''
      SELECT request FROM project_import p
      WHERE NOT EXISTS(SELECT 1 FROM import_receipt r WHERE p.request=r.id)
      ORDER BY request
    ''')
      .map((row) => row['request'] as String)
      .toSet();
  final logical = _AuditScan();
  final source = _RangeSource(db);
  logical.receipts.addAll(missing);
  for (final table in _tables) {
    final stored = _destinationTable(table);
    final statement = db.prepare(_readRowsSql(stored));
    try {
      final cursor = statement.selectCursor();
      while (cursor.moveNext()) {
        final row = logical._decodeRow(stored, cursor.current);
        if (row == null) continue;
        final key = _migrationKey(stored, row);
        logical._checkRow(stored.name, key, row, source);
        capture?.call(stored, key, row);
      }
    } finally {
      statement.close();
    }
  }
  logical._checkTree();
  final blocking = logical.issues.where((issue) => issue.blocking).firstOrNull;
  if (blocking != null) {
    _exchangeFail(blocking.code);
  }
  final untracked = db.select('''
        SELECT request FROM legacy_raw
        WHERE NOT EXISTS (SELECT 1 FROM project_import p WHERE p.request=legacy_raw.request)
        UNION ALL
        SELECT id FROM import_receipt
        WHERE NOT EXISTS (SELECT 1 FROM project_import p WHERE p.request=import_receipt.id)
      ''');
  if (untracked.isNotEmpty) {
    _exchangeFail('untracked_project_provenance');
  }
  final refs = <_Json>[];
  for (final table in _tables.where(
    (table) => _referenceTables.contains(table.name),
  )) {
    final fields = table.key.join(',');
    for (final row in db.select(
      '''
        SELECT $fields,target_doc,target_anchor,target_project,target_warning
        FROM "${table.name}"
        WHERE target_doc IS NOT NULL AND (target_project IS NULL OR target_project<>?)
        ORDER BY $fields
      ''',
      [origin.project],
    )) {
      refs.add({
        'table': table.name,
        'record': _recordKey(table.key.map((key) => row[key]).toList()),
        'targetProject': row['target_project'],
        'targetDocument': row['target_doc'],
        'targetAnchor': row['target_anchor'],
        'warning': row['target_warning'] ?? 'external_project_not_loaded',
      });
    }
  }
  return (
    missingRequests: missing,
    references: _jsonBytes({'format': 1, 'links': refs}),
  );
}

Future<Uint8List> _projectProvenance(
  _CompletedBatch batch,
  _ExchangeOrigin origin,
  Set<String> missing,
) async {
  String? fault;
  final requests = <_Json>[];
  await _inspectDetached(
    _batchFile(batch.directory, _archiveName),
    (code) => fault ??= code,
    (db, digest) {
      if (digest.toString() != batch.hashes[_archiveName]) {
        fault = 'exchange_provenance_changed';
        return;
      }
      for (final id in missing.toList()..sort()) {
        final rows = db.select(
          '''
          SELECT i.payload,r.result FROM import_intent i JOIN import_receipt r USING(id)
          WHERE i.id=?
        ''',
          [id],
        );
        if (rows.length != 1) {
          fault = 'missing_project_provenance';
          return;
        }
        final payload = jsonDecode(rows.single['payload'] as String) as List;
        final receipt = jsonDecode(rows.single['result'] as String) as List;
        if (receipt.length < 2 || !receipt.contains(origin.work)) {
          fault = 'invalid_project_provenance';
          return;
        }
        final warnings = db.select('SELECT 1 FROM settings WHERE key=?', [
          'legacy_warnings:$id',
        ]);
        final raw = db.select(
          'SELECT 1 FROM legacy_raw WHERE request=? LIMIT 1',
          [id],
        );
        final normal = db.select(
          'SELECT 1 FROM normal_import WHERE source=? AND request=?',
          [payload[1], id],
        );
        requests.add({
          'request': id,
          'sourceSha256': payload[1],
          'mode': payload[2],
          'work': origin.work,
          'scope': 'project_projection',
          'canonicalNormal': normal.isNotEmpty,
          'omitted': [
            'complete_receipt',
            'other_works',
            if (warnings.isNotEmpty) 'shared_warnings',
            if (raw.isNotEmpty) 'shared_raw',
          ],
        });
      }
    },
  );
  if (fault != null) _exchangeFail(fault!);
  return _jsonBytes({'format': 1, 'work': origin.work, 'requests': requests});
}
