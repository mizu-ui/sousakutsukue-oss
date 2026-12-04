part of 'sqlite_audit.dart';

enum EditorExportPoint { snapshotPinned, snapshotReleased }

class EditorProjectExchange implements ExchangeZip {
  EditorProjectExchange._(
    Uint8List zip,
    this.project,
    this.inventorySha256,
    this.snapshotBytes,
    this.readTransactionUs,
  ) : bytes = zip.asUnmodifiableView();

  @override
  final Uint8List bytes;
  final EditorProjectLocation project;
  final String inventorySha256;
  final int snapshotBytes;
  final int readTransactionUs;
}

typedef EditorProjectInventory = ({
  EditorProjectLocation project,
  String sha256,
  Map<String, int> counts,
});

typedef _EditorContent = ({
  EditorProjectInventory inventory,
  Uint8List references,
  List<ExchangeHistoryOmission> omissions,
});

class _DigestResult implements Sink<Digest> {
  late Digest result;
  @override
  void add(Digest data) => result = data;
  @override
  void close() {}
}

const _editorStateTable = _Table(
  'editor_state',
  ['slot'],
  ['slot', 'origin_seal', 'ticket', 'dirty'],
  integers: {'slot', 'ticket', 'dirty'},
);

T _withEditorReader<T>(File file, T Function(Database db) visit) {
  final db = openSqliteDatabase(file.path, mode: OpenMode.readOnly);
  try {
    db.execute(
      'PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=4000',
    );
    db.execute('BEGIN');
    try {
      return visit(db);
    } finally {
      db.execute('ROLLBACK');
    }
  } finally {
    db.close();
  }
}

_EditorContent _editorContentAtSnapshot(
  Database db,
  _EditorProjectOrigin evidence,
  Uint8List provenance,
) {
  final project = _editorStateAtSnapshot(db, evidence, checkIntegrity: true);
  final counts = {
    for (final table in _migrationTables(false)) table.name: 0,
    _editorStateTable.name: 0,
  };
  final hash = _DigestResult();
  final sink = sha256.startChunkedConversion(hash);
  void capture(_Table table, String key, _Values row) {
    final target = row['target_project'];
    if (_referenceTables.contains(table.name) &&
        ((target is String &&
                _projectUuid.matchAsPrefix(target)?.end != target.length) ||
            (row['target_doc'] == null &&
                (target != null || row['target_warning'] != null)))) {
      _exchangeFail('invalid_editor_reference_identity');
    }
    counts[table.name] = counts[table.name]! + 1;
    sink.add(
      _jsonBytes([
        table.name,
        key,
        for (final name in table.columns) _fingerprint(row[name]),
      ]),
    );
    sink.add(const [10]);
  }

  final checked = _checkExchangeContent(
    db,
    evidence.identity,
    capture: capture,
  );
  final scan = _AuditScan();
  for (final table in [_metadata, _projectImports, _editorStateTable]) {
    for (final input in db.select(_readRowsSql(table))) {
      final row = scan._decodeRow(table, input);
      if (row == null) _exchangeFail('invalid_editor_metadata');
      capture(table, _migrationKey(table, row), row);
    }
  }
  // For v3/v4 editor projects with AI proposal (and author review) tables,
  // include all ai_* (and author_*) table rows in the logical inventory so
  // ZIP imports never treat differing proposals, audit logs, or author
  // decisions as identical to an existing copy.
  final userVersion = db.select('PRAGMA user_version').single.values.single;
  if (userVersion == editorProjectProposalVersion ||
      userVersion == editorProjectAuthorReviewVersion) {
    // Use CAST(... AS BLOB) on TEXT columns so sqlite3's UTF-8 reader never
    // strips leading U+FEFF BOMs when computing the logical inventory hash.
    const aiTables = <(String, String)>[
      ('ai_content_blobs', 'SELECT sha256, utf16_length, body_fingerprint, CAST(body AS BLOB) AS body, created_at FROM ai_content_blobs ORDER BY sha256'),
      ('ai_change_sets', 'SELECT id, work_id, project_id, CAST(agent_name AS BLOB) AS agent_name, CAST(session_id AS BLOB) AS session_id, CAST(summary AS BLOB) AS summary, CAST(request_ref AS BLOB) AS request_ref, status, generation, schema_version, source_origin_seal, source_editor_ticket, created_request_id, submitted_at, submitted_request_id, submitted_digest, parent_change_set_id, created_at, updated_at FROM ai_change_sets ORDER BY id'),
      ('ai_proposals', 'SELECT id, change_set_id, work_id, kind, target_document_id, proposed_document_id, parent_folder_id, proposed_position, CAST(proposed_title AS BLOB) AS proposed_title, current_version, created_at, updated_at FROM ai_proposals ORDER BY id'),
      ('ai_proposal_versions', 'SELECT proposal_id, version, CAST(rationale AS BLOB) AS rationale, CAST(agent_name AS BLOB) AS agent_name, request_id, base_committed_revision, base_read_revision, base_source_kind, base_draft_id, base_draft_updated_at, base_body_sha256, base_body_fingerprint, base_utf16_length, base_body_is_null, base_origin_seal, base_editor_ticket, CAST(base_decorations_json AS BLOB) AS base_decorations_json, CAST(proposed_title AS BLOB) AS proposed_title, proposed_body_sha256, proposed_body_fingerprint, proposed_utf16_length, CAST(proposed_decorations_json AS BLOB) AS proposed_decorations_json, CAST(conflict_check_json AS BLOB) AS conflict_check_json, created_at FROM ai_proposal_versions ORDER BY proposal_id, version'),
      ('ai_audit_events', 'SELECT id, occurred_at, CAST(session_id AS BLOB) AS session_id, CAST(agent_name AS BLOB) AS agent_name, change_set_id, operation, work_id, document_id, proposed_document_id, proposal_id, proposal_version, request_id, outcome, error_code, CAST(before_identity_json AS BLOB) AS before_identity_json, CAST(after_identity_json AS BLOB) AS after_identity_json, CAST(detail_json AS BLOB) AS detail_json FROM ai_audit_events ORDER BY id'),
      ('ai_idempotency_keys', 'SELECT request_id, command, payload_sha256, CAST(response_json AS BLOB) AS response_json, created_at FROM ai_idempotency_keys ORDER BY request_id'),
    ];
    const authorTables = <(String, String)>[
      ('author_content_blobs', 'SELECT sha256, utf16_length, body_fingerprint, CAST(body AS BLOB) AS body, created_at FROM author_content_blobs ORDER BY sha256'),
      ('author_proposal_events', 'SELECT id, seq, batch_id, request_id, payload_sha256, occurred_at, operation, change_set_id, proposal_id, proposal_version, target_document_id, CAST(selected_hunks_json AS BLOB) AS selected_hunks_json, before_revision, after_revision, before_body_sha256, before_body_is_null, after_body_sha256, after_body_is_null, CAST(before_references_json AS BLOB) AS before_references_json, CAST(after_references_json AS BLOB) AS after_references_json, CAST(before_node_state_json AS BLOB) AS before_node_state_json, CAST(after_node_state_json AS BLOB) AS after_node_state_json, target_event_id, outcome, conflict_code, CAST(reason AS BLOB) AS reason, CAST(detail_json AS BLOB) AS detail_json FROM author_proposal_events ORDER BY seq, id'),
      ('author_proposal_states', 'SELECT proposal_id, change_set_id, state, last_effective_event_id, last_applied_event_id, last_conflict_event_id, last_conflict_code, created_document_id, CAST(selected_hunks_json AS BLOB) AS selected_hunks_json, updated_at FROM author_proposal_states ORDER BY proposal_id'),
    ];
    final extraTables = userVersion == editorProjectAuthorReviewVersion
        ? [...aiTables, ...authorTables]
        : aiTables;
    for (final (tableName, sql) in extraTables) {
      var extraCount = 0;
      for (final row in db.select(sql)) {
        extraCount++;
        sink.add(
          _jsonBytes([
            tableName,
            for (final col in row.keys) _fingerprint(row[col]),
          ]),
        );
        sink.add(const [10]);
      }
      counts[tableName] = extraCount;
    }
  }
  // Include the explicit table set and empty-table counts as well as every key.
  sink.add(_jsonBytes(counts));
  sink.close();
  if (_hashBytes(provenance) !=
      evidence.manifest.payloads['provenance.json']!.sha) {
    _exchangeFail('editor_project_origin_mismatch');
  }
  final omissions = _validateProvenance(
    provenance,
    evidence.identity,
    checked.missingRequests,
  );
  return (
    inventory: (
      project: project,
      sha256: hash.result.toString(),
      counts: Map.unmodifiable(counts),
    ),
    references: checked.references,
    omissions: omissions,
  );
}

_EditorContent _inspectWorkingContent(Directory path, String project) {
  final evidence = _readEditorOrigin(path, project);
  return _withEditorReader(
    _batchFile(path, _projectName),
    (db) => _editorContentAtSnapshot(
      db,
      evidence,
      _batchFile(path, 'provenance.json').readAsBytesSync(),
    ),
  );
}

/// A logical, type-sensitive comparison of all rows in one SQLite read view.
EditorProjectInventory inventorySyntheticEditorProject(
  Directory root,
  String project,
) => _inspectWorkingContent(
  editorProjectDatabase(root, project).parent,
  project,
).inventory;

_Json _editedManifest(
  _EditorProjectOrigin evidence,
  _EditorContent content,
  Map<String, Uint8List> files,
) => {
  'format': 2,
  'baseline': evidence.manifest.toJson(),
  'ticket': content.inventory.project.ticket,
  'inventorySha256': content.inventory.sha256,
  'files': {
    for (final name in _exchangePayloads)
      name: {'size': files[name]!.length, 'sha256': _hashBytes(files[name]!)},
  },
};

class _EditorImportParts {
  _EditorImportParts(
    this.evidence,
    this.ticket,
    this.inventorySha256,
    this.entries,
  );

  factory _EditorImportParts.parse(
    Map<String, Uint8List> entries,
    Object? input,
  ) {
    final manifest = _exchangeObject(input, {
      'format',
      'baseline',
      'ticket',
      'inventorySha256',
      'files',
    });
    if (manifest['format'] is! int || manifest['format'] != 2)
      _exchangeFail('unsupported_exchange_version');
    final baseline = _jsonBytes(manifest['baseline']);
    final evidence = _EditorProjectOrigin(
      _ExchangeManifest.parse(baseline),
      _hashBytes(baseline),
    );
    final ticket = manifest['ticket'];
    if (ticket is! int || ticket < 0) _exchangeFail('invalid_editor_ticket');
    final inventory = _exchangeString(
      manifest['inventorySha256'],
      pattern: _sha256,
    );
    final files = _exchangeObject(manifest['files'], _exchangePayloads);
    for (final name in _exchangePayloads) {
      final bytes = entries[name]!;
      final entry = _exchangeObject(files[name], {'size', 'sha256'});
      if (entry['size'] is! int ||
          entry['size'] != bytes.length ||
          _exchangeString(entry['sha256'], pattern: _sha256) !=
              _hashBytes(bytes)) {
        _exchangeFail('package_hash_mismatch');
      }
    }
    return _EditorImportParts(evidence, ticket, inventory, entries);
  }

  final _EditorProjectOrigin evidence;
  final int ticket;
  final String inventorySha256;
  final Map<String, Uint8List> entries;

  Future<_EditorContent> stage(
    Directory directory,
    Future<void> Function(ExchangeCheckpoint)? checkpoint,
  ) async {
    final db = _batchFile(directory, _projectName);
    await _writeExchangePayload(
      directory,
      _projectName,
      entries[_projectName]!,
    );
    await _writeExchangePayload(
      directory,
      'origin.json',
      _jsonBytes(evidence.manifest.toJson()),
    );
    await _writeExchangePayload(
      directory,
      'provenance.json',
      entries['provenance.json']!,
    );
    await checkpoint?.call(ExchangeCheckpoint.extracting);
    return verify(directory, db);
  }

  Future<_EditorContent> verify(Directory directory, File database) async {
    await _requireStandalone(database);
    await _validateHeader(database);
    if ((await _fileHash(database)).toString() !=
        _hashBytes(entries[_projectName]!)) {
      _exchangeFail('package_hash_mismatch');
    }
    final state = _inspectWorkingContent(directory, evidence.identity.project);
    if (state.inventory.project.originSeal != evidence.seal ||
        state.inventory.project.ticket != ticket ||
        state.inventory.sha256 != inventorySha256) {
      _exchangeFail('editor_exchange_inventory_mismatch');
    }
    if (_hashBytes(state.references) !=
        _hashBytes(entries['references.json']!)) {
      _exchangeFail('exchange_reference_mismatch');
    }
    return state;
  }
}

/// Creates one standalone snapshot only on explicit export. The worker does
/// not accept a live Store or hold the filesystem catalog lock.
Future<EditorProjectExchange> buildEditedProjectExchange(
  Directory root,
  String project, {
  Future<void> Function(EditorExportPoint)? checkpoint,
}) => _exchangeOperation('editor_exchange_export_failed', () {
  if (checkpoint != null)
    return _buildEditedProjectExchange(root.path, project, checkpoint);
  return Isolate.run(
    () => _buildEditedProjectExchange(root.path, project, null),
  );
});

Future<EditorProjectExchange> _buildEditedProjectExchange(
  String rootPath,
  String project,
  Future<void> Function(EditorExportPoint)? checkpoint,
) async {
  final root = Directory(rootPath);
  final sourceFile = editorProjectDatabase(root, project);
  final evidence = _readEditorOrigin(sourceFile.parent, project);
  final stages = _batchDir(root, '.staging');
  if (await _entryType(stages) != FileSystemEntityType.directory) {
    _exchangeFail('invalid_editor_project_directory');
  }
  final stage = await stages.createTemp('.editor-export-');
  try {
    final snapshot = _batchFile(stage, _projectName);
    final copied = await _copyEditorReadSnapshot(
      sourceFile,
      snapshot,
      evidence,
      checkpoint,
    );
    await checkpoint?.call(EditorExportPoint.snapshotReleased);
    _normalizeLegacyAiDecorationsOnSnapshot(snapshot);
    await _requireStandalone(snapshot);
    await _validateHeader(snapshot);

    final provenance = await _boundedFile(
      _batchFile(sourceFile.parent, 'provenance.json'),
      _metadataMax,
    );
    final state = _withEditorReader(
      snapshot,
      (db) => _editorContentAtSnapshot(db, evidence, provenance),
    );
    if (state.inventory.project.ticket != copied.ticket)
      _exchangeFail('editor_snapshot_ticket_mismatch');
    final database = await _boundedFile(snapshot, exchangeMaxBytes);
    final parts = {
      _projectName: database,
      'provenance.json': provenance,
      'references.json': state.references,
    };
    final manifest = _jsonBytes(_editedManifest(evidence, state, parts));
    // Use the same ZIP bounds, central-directory and checksum validation as import.
    final zip = _encodeExchangeZip({'manifest.json': manifest, ...parts});
    _decodeExchangeZip(zip);
    return EditorProjectExchange._(
      zip,
      state.inventory.project,
      state.inventory.sha256,
      database.length,
      copied.readUs,
    );
  } finally {
    await stage.delete(recursive: true);
  }
}

/// Normalizes stale `active` legacy `revision_decoration` marks ONLY on the
/// isolated export snapshot copy (never on the live workspace DB) for revisions
/// produced by historical `author_proposal_events` applies.
///
/// Marks whose UTF-16 range or quoted anchor no longer matches the revision's
/// body are demoted from `active` to `needsReview` while preserving all
/// original fields (`id`, `kind`, `start`, `end`, `anchor`, `reading`) verbatim.
void _normalizeLegacyAiDecorationsOnSnapshot(File snapshot) {
  final db = openSqliteDatabase(snapshot.path, mode: OpenMode.readWrite);
  try {
    db.execute(
      'PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; PRAGMA busy_timeout=4000',
    );
    final hasEvents = db
        .select(
          "SELECT 1 FROM sqlite_master WHERE type='table' AND name='author_proposal_events'",
        )
        .isNotEmpty;
    if (!hasEvents) return;

    final rows = db.select('''
      SELECT rd.doc AS doc, rd.rev AS rev,
             char(1)||rd.payload AS preserved_payload,
             char(1)||r.body AS preserved_body,
             ape.operation AS operation,
             char(1)||ape.before_references_json AS preserved_before_refs,
             char(1)||ape.selected_hunks_json AS preserved_selected_hunks,
             ape.before_body_sha256 AS before_body_sha256,
             ape.after_body_sha256 AS after_body_sha256
      FROM revision_decoration rd
      JOIN revisions r ON r.doc = rd.doc AND r.rev = rd.rev
      JOIN author_proposal_events ape
        ON ape.target_document_id = rd.doc
       AND ape.after_revision = rd.rev
       AND ape.outcome = 'success'
      ORDER BY rd.doc, rd.rev, ape.seq DESC
    ''');
    if (rows.isEmpty) return;

    final seen = <(String, int)>{};
    final updates = <(String, int, String)>[];
    for (final row in rows) {
      final doc = row['doc'] as String;
      final rev = row['rev'] as int;
      if (!seen.add((doc, rev))) continue;
      final payload = (row['preserved_payload'] as String).substring(1);
      final body = (row['preserved_body'] as String?)?.substring(1);
      if (body == null) continue;
      final normalized = normalizeHistoricalAiDecorationPayload(
        payload: payload,
        resultBody: body,
        operation: row['operation'] as String?,
        beforeReferencesJson:
            (row['preserved_before_refs'] as String?)?.substring(1),
        selectedHunksJson:
            (row['preserved_selected_hunks'] as String?)?.substring(1),
        beforeBodySha256: row['before_body_sha256'] as String?,
        afterBodySha256: row['after_body_sha256'] as String?,
      );
      if (normalized != null && normalized != payload) {
        updates.add((doc, rev, normalized));
      }
    }
    if (updates.isEmpty) return;

    db.execute('BEGIN IMMEDIATE');
    try {
      final stmt = db.prepare(
        'UPDATE revision_decoration SET payload=? WHERE doc=? AND rev=?',
      );
      try {
        for (final (doc, rev, nextPayload) in updates) {
          stmt.execute([nextPayload, doc, rev]);
        }
      } finally {
        stmt.close();
      }
      // Restore clean snapshot state (keeping origin_seal and ticket unchanged).
      db.execute('UPDATE editor_state SET dirty=0 WHERE slot=1');
      db.execute('COMMIT');
    } catch (_) {
      if (!db.autocommit) db.execute('ROLLBACK');
      rethrow;
    }
  } finally {
    db.close();
  }
}

Future<({int ticket, int readUs})> _copyEditorReadSnapshot(
  File source,
  File destination,
  _EditorProjectOrigin evidence,
  Future<void> Function(EditorExportPoint)? checkpoint,
) async {
  final output = openSqliteDatabase(destination.path);
  try {
    final input = openSqliteDatabase(source.path, mode: OpenMode.readOnly);
    final int ticket;
    final watch = Stopwatch();
    try {
      input.execute(
        'PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=4000',
      );
      input.execute('BEGIN');
      watch.start();
      try {
        // The first read fixes the WAL snapshot before any competing save.
        ticket = _editorStateAtSnapshot(
          input,
          evidence,
          checkIntegrity: false,
        ).ticket;
        final pages =
            input.select('PRAGMA page_count').single.values.single as int;
        final pageSize =
            input.select('PRAGMA page_size').single.values.single as int;
        if (pages > exchangeMaxBytes ~/ pageSize)
          _exchangeFail('exchange_size_exceeded');
        await checkpoint?.call(EditorExportPoint.snapshotPinned);
        final deadline = Stopwatch()..start();
        await for (final _ in input.backup(output, nPage: -1)) {
          if (deadline.elapsed > const Duration(seconds: 5)) {
            _exchangeFail('editor_snapshot_busy');
          }
        }
      } finally {
        input.execute('ROLLBACK');
        watch.stop();
      }
    } finally {
      input.close();
    }
    if (output.select('PRAGMA journal_mode=DELETE').single.values.single !=
        'delete') {
      _exchangeFail('editor_snapshot_not_standalone');
    }
    return (ticket: ticket, readUs: watch.elapsedMicroseconds);
  } finally {
    output.close();
  }
}
