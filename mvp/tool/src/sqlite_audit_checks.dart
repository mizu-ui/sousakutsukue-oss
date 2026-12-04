part of 'sqlite_audit.dart';

typedef _Node = ({String work, String? parent, String kind, bool deleted});
typedef _Owner = ({String document, bool isLink});

class _AuditScan {
  _AuditScan({this.capture});

  final void Function(_Table, String, Map<String, Object?>)? capture;
  int? appId;
  int? version;
  bool complete = false;
  final counts = <String, int>{};
  final issues = <AuditIssue>[];
  final rows = <String, Map<String, Map<String, String>>>{};
  final works = <String, bool>{};
  final nodes = <String, _Node>{};
  final documents = <String, int>{};
  final revisions = <String, Set<int>>{};
  final drafts = <String, ({String doc, int base, String updated})>{};
  final intents = <String, ({String source, String mode})>{};
  final receipts = <String>{};
  final references = <String, _Owner>{};
  final decorations = <String, String>{};
  final anchors = <(String, Object, String), String>{};
  final destinations =
      <({String table, String record, String doc, String? anchor})>[];

  void report(
    String code, {
    String? table,
    String? record,
    bool blocking = true,
  }) {
    issues.add((code: code, table: table, record: record, blocking: blocking));
  }

  void increment(String label) =>
      counts.update(label, (value) => value + 1, ifAbsent: () => 1);

  SqliteInventory finish() => SqliteInventory._(
    applicationId: appId,
    schemaVersion: version,
    complete: complete,
    tables: rows,
    counts: counts,
    issues: issues,
  );

  void inspect(Database db) {
    appId = db.select('PRAGMA application_id').single.values.single as int;
    version = db.select('PRAGMA user_version').single.values.single as int;
    if (appId != applicationId) {
      report('unsupported_application_id');
      return;
    }
    if (!const [1, 2, 3].contains(version)) {
      report('unsupported_schema_version');
      return;
    }
    if (db.select('PRAGMA encoding').single.values.single != 'UTF-8') {
      report('unsupported_database_encoding');
      return;
    }
    if (!_matchesSchema(db, version!)) {
      report('unsupported_schema_objects');
      return;
    }

    final integrity = db.select('PRAGMA integrity_check');
    if (integrity.length != 1 || integrity.single.values.single != 'ok') {
      report('sqlite_integrity_failed');
    }
    final foreignKeys = db.select('PRAGMA foreign_key_check');
    counts['foreign_key_violations'] = foreignKeys.length;
    for (final row in foreignKeys) {
      report(
        'foreign_key_violation',
        table: row['table'] as String?,
        record: _recordKey([row['rowid'], row['parent'], row['fkid']]),
      );
    }

    for (final label in [
      'folders',
      'document_nodes',
      'deleted_works',
      'deleted_nodes',
      'deleted_documents',
      'deleted_folders',
      'conflicting_drafts',
      'revision_decoration_items',
      'draft_decoration_items',
      'revision_anchors',
      'draft_anchors',
      'revision_links',
      'draft_links',
      'cross_work_links',
      'unresolved_links',
    ]) {
      counts[label] = 0;
    }
    for (final table in _tables.where((table) => table.since <= version!)) {
      final tableRows = rows[table.name] = {};
      counts[table.name] = 0;
      final statement = db.prepare(_readRowsSql(table));
      final source = _RangeSource(db);
      try {
        final cursor = statement.selectCursor();
        while (cursor.moveNext()) {
          final row = cursor.current;
          increment(table.name);
          final values = _decodeRow(table, row);
          if (values == null) continue;
          final key = _recordKey(
            table.key.map((column) => values[column]).toList(),
          );
          if (tableRows.containsKey(key)) {
            report('duplicate_primary_key', table: table.name, record: key);
            continue;
          }
          tableRows[key] = {
            for (final e in values.entries) e.key: _fingerprint(e.value),
          };
          capture?.call(table, key, values);
          _checkRow(table.name, key, values, source);
        }
      } finally {
        statement.close();
      }
    }

    _checkTree();
    _checkDestinations();
    for (final (id, draft) in drafts.entries.map((e) => (e.key, e.value))) {
      if (draft.base != documents[draft.doc]) {
        increment('conflicting_drafts');
        report(
          'conflicting_draft',
          table: 'drafts',
          record: _recordKey([id]),
          blocking: false,
        );
      }
    }
    for (final id in intents.keys.where((id) => !receipts.contains(id))) {
      report(
        'pending_import',
        table: 'import_intent',
        record: _recordKey([id]),
        blocking: false,
      );
    }
    complete = true;
  }

  Map<String, Object?>? _decodeRow(_Table table, Row row) {
    final result = <String, Object?>{};
    for (final column in table.columns) {
      final raw = row[column];
      final type = row['_type_$column'];
      if ((raw == null && table.nullable.contains(column)) ||
          (type == 'integer' &&
              raw is int &&
              table.integers.contains(column))) {
        result[column] = raw;
      } else if (type == 'text' &&
          raw is Uint8List &&
          !table.integers.contains(column)) {
        try {
          result[column] = _decodeText(raw);
        } on FormatException {
          report('invalid_utf8', table: table.name);
          return null;
        }
      } else {
        report('invalid_column_type', table: table.name);
        return null;
      }
    }
    if (table.key.any((column) => result[column] == '')) {
      report('empty_primary_key', table: table.name);
      return null;
    }
    return result;
  }

  Object? _json(String text) {
    final value = jsonDecode(text);
    // The app writes compact jsonEncode output. Round-tripping prevents
    // duplicate object keys from being silently collapsed by the decoder.
    if (jsonEncode(value) != text)
      throw const FormatException('Noncanonical JSON');
    return value;
  }

  void _checkRow(
    String table,
    String key,
    Map<String, Object?> row,
    _RangeSource source,
  ) {
    void issue(String code, {bool blocking = true}) =>
        report(code, table: table, record: key, blocking: blocking);

    try {
      switch (table) {
        case 'works':
          if (![0, 1].contains(row['deleted'])) issue('invalid_delete_flag');
          works[row['id'] as String] = row['deleted'] == 1;
          if (row['deleted'] == 1) increment('deleted_works');
        case 'nodes':
          final kind = row['kind'] as String;
          if (!['folder', 'document'].contains(kind))
            issue('invalid_node_kind');
          if (![0, 1].contains(row['deleted'])) issue('invalid_delete_flag');
          nodes[row['id'] as String] = (
            work: row['work'] as String,
            parent: row['parent'] as String?,
            kind: kind,
            deleted: row['deleted'] == 1,
          );
          if (['folder', 'document'].contains(kind)) {
            increment(kind == 'folder' ? 'folders' : 'document_nodes');
            if (row['deleted'] == 1) {
              increment('deleted_nodes');
              increment(
                kind == 'folder' ? 'deleted_folders' : 'deleted_documents',
              );
            }
          }
        case 'documents':
          documents[row['id'] as String] = row['head'] as int;
        case 'revisions':
          revisions
              .putIfAbsent(row['doc'] as String, () => {})
              .add(row['rev'] as int);
        case 'drafts':
          drafts[row['id'] as String] = (
            doc: row['doc'] as String,
            base: row['base'] as int,
            updated: row['updated'] as String,
          );
        case 'settings':
          final name = row['key'] as String;
          if (!_knownSetting(name)) {
            issue('unknown_setting');
          } else if (name == 'template' ||
              name.startsWith('legacy_warnings:')) {
            final value = _json(row['value'] as String);
            if (value is! List || value.any((item) => item is! String))
              issue('unsupported_setting_json');
          }
        case 'import_intent':
          final value = _json(row['payload'] as String);
          if (value is List &&
              value.length == 3 &&
              value[0] is int &&
              value[0] == 1 &&
              value[1] is String &&
              _isSha(value[1] as String) &&
              const ['normal', 'copy'].contains(value[2])) {
            intents[row['id'] as String] = (
              source: value[1] as String,
              mode: value[2] as String,
            );
          } else {
            issue('unsupported_import_intent');
          }
        case 'import_receipt':
          final id = row['id'] as String;
          final value = _json(row['result'] as String);
          receipts.add(id);
          if (value is! List ||
              value.any((item) => item is! String) ||
              value.toSet().length != value.length) {
            issue('unsupported_import_receipt');
          } else if (value.any((item) => !works.containsKey(item))) {
            issue('unknown_import_receipt_work');
          }
        case 'normal_import':
          final request = intents[row['request'] as String];
          if (request == null ||
              request.mode != 'normal' ||
              request.source != row['source']) {
            issue('inconsistent_normal_import');
          }
        case 'legacy_raw':
          _checkLegacy(row, issue);
        case 'revision_decoration':
        case 'draft_decoration':
          _checkDecoration(table, row, source, issue);
        case 'revision_reference':
        case 'draft_reference':
          _checkReference(table, key, row, source, issue);
      }
    } on FormatException {
      issue('invalid_or_noncanonical_json');
    }
  }

  bool _isSha(String text) => RegExp(r'^[a-f0-9]{64}$').hasMatch(text);

  void _checkLegacy(
    Map<String, Object?> row,
    void Function(String, {bool blocking}) issue,
  ) {
    const columns = {
      'novel': {'id', 'title', 'number', 'lwt', 'ct'},
      'chapter': {
        'id',
        'name',
        'category',
        'number',
        'version',
        'committime',
        'parent_id',
        'body',
      },
      'android_metadata': {'locale'},
    };
    final expected = columns[row['source_table']];
    final raw = _json(row['data'] as String);
    if (expected == null ||
        raw is! Map<String, dynamic> ||
        !raw.keys.toSet().containsAll(expected) ||
        raw.values.any((value) => !_isLegacyScalar(value))) {
      issue('unsupported_legacy_record');
      return;
    }
    if (raw.keys.toSet().difference(expected).isNotEmpty) {
      issue('extra_legacy_columns_preserved', blocking: false);
    }
    final target = row['target'];
    switch (row['source_table']) {
      case 'novel':
        if (!works.containsKey(target) ||
            raw['id'] is! int ||
            raw['id'] != row['legacy_id']) {
          issue('invalid_legacy_target');
        }
      case 'chapter':
        if (!documents.containsKey(target) ||
            raw['id'] is! int ||
            raw['id'] != row['legacy_id']) {
          issue('invalid_legacy_target');
        }
      case 'android_metadata':
        if (target != null) issue('invalid_legacy_target');
    }
    if (!receipts.contains(row['request'])) issue('legacy_without_receipt');
  }

  bool _isLegacyScalar(Object? value) {
    if (value == null || value is num || value is String) return true;
    if (value is! Map || value.length != 1 || value['blob'] is! String)
      return false;
    final encoded = value['blob'] as String;
    return base64Encode(base64Decode(encoded)) == encoded;
  }

  void _checkDecoration(
    String table,
    Map<String, Object?> row,
    _RangeSource source,
    void Function(String, {bool blocking}) issue,
  ) {
    final payload = _json(row['payload'] as String);
    if (payload is! List) {
      issue('unsupported_decoration_json');
      return;
    }
    final ids = <String>{};
    const keys = {'id', 'kind', 'start', 'end', 'anchor', 'reading', 'status'};
    final doc = _documentFor(row);
    for (final mark in payload) {
      increment('${table}_items');
      if (mark is! Map<String, dynamic> ||
          mark.length != keys.length ||
          !mark.keys.toSet().containsAll(keys) ||
          mark['id'] is! String ||
          (mark['id'] as String).isEmpty ||
          !const ['ruby', 'emphasisDot', 'underline'].contains(mark['kind']) ||
          (mark['kind'] == 'ruby'
              ? mark['reading'] is! String ||
                    (mark['reading'] as String).trim().isEmpty
              : mark['reading'] != null)) {
        issue('unsupported_decoration_json');
        continue;
      }
      final id = mark['id'] as String;
      if (!ids.add(id) ||
          (doc != null && decorations.putIfAbsent(id, () => doc) != doc)) {
        issue('duplicate_decoration_id');
      }
      _checkRange(
        row,
        mark['start'],
        mark['end'],
        mark['anchor'],
        mark['status'],
        source,
        issue,
      );
    }
  }

  String? _documentFor(Map<String, Object?> row) =>
      row['doc'] as String? ?? drafts[row['draft']]?.doc;

  void _checkReference(
    String table,
    String key,
    Map<String, Object?> row,
    _RangeSource source,
    void Function(String, {bool blocking}) issue,
  ) {
    final id = row['id'] as String;
    final doc = _documentFor(row);
    final target = row['target_doc'] as String?;
    final anchor = row['target_anchor'] as String?;
    final isLink = target != null;
    if (doc != null) {
      final owner = (document: doc, isLink: isLink);
      if (references.putIfAbsent(id, () => owner) != owner)
        issue('duplicate_reference_id');
    }
    final phase = row['draft'] == null ? 'revision' : 'draft';
    increment(isLink ? '${phase}_links' : '${phase}_anchors');
    if (isLink) {
      if (target.isEmpty || anchor == '' || row['name'] != null)
        issue('invalid_reference_shape');
      if (nodes[doc]?.work != null &&
          nodes[target]?.work != null &&
          nodes[doc]!.work != nodes[target]!.work) {
        increment('cross_work_links');
      }
      destinations.add((
        table: table,
        record: key,
        doc: target,
        anchor: anchor,
      ));
    } else {
      final name = row['name'] as String?;
      if (name == null || name.trim().isEmpty || anchor != null)
        issue('invalid_reference_shape');
      if (doc != null)
        anchors[(doc, (row['draft'] ?? row['rev'])!, id)] =
            row['status'] as String;
    }
    _checkRange(
      row,
      row['start'],
      row['end'],
      row['quote'],
      row['status'],
      source,
      issue,
    );
  }

  void _checkRange(
    Map<String, Object?> row,
    Object? start,
    Object? end,
    Object? quote,
    Object? status,
    _RangeSource source,
    void Function(String, {bool blocking}) issue,
  ) {
    if (start is! int ||
        end is! int ||
        start < 0 ||
        start >= end ||
        quote is! String ||
        !const ['active', 'needsReview', 'rangeLost'].contains(status)) {
      issue('invalid_range_shape');
      return;
    }
    if (status != 'active') return;
    final ({String body, Set<int> edges})? data;
    try {
      data = source.forRow(row);
    } on FormatException {
      issue('invalid_body_text_for_range');
      return;
    }
    if (data == null ||
        !data.edges.contains(start) ||
        !data.edges.contains(end) ||
        data.body.substring(start, end) != quote) {
      issue('invalid_active_range');
    }
  }

  void _checkTree() {
    final classified = <String>{};
    for (final id in nodes.keys) {
      final node = nodes[id]!;
      if ((node.kind == 'document') != documents.containsKey(id)) {
        report(
          'document_kind_mismatch',
          table: 'nodes',
          record: _recordKey([id]),
        );
      }
      final chain = <String>{};
      String? cursor = id;
      while (cursor != null && !classified.contains(cursor)) {
        if (!chain.add(cursor)) {
          report('node_cycle', table: 'nodes', record: _recordKey([id]));
          break;
        }
        final item = nodes[cursor];
        final parent = nodes[item?.parent];
        if (item?.parent != null &&
            (parent == null ||
                parent.kind != 'folder' ||
                parent.work != node.work)) {
          report(
            'invalid_node_parent',
            table: 'nodes',
            record: _recordKey([id]),
          );
          break;
        }
        cursor = item?.parent;
      }
      classified.addAll(chain);
    }
    for (final entry in documents.entries) {
      final versions = revisions[entry.key] ?? const <int>{};
      if (versions.length != entry.value + 1 ||
          versions.any((rev) => rev < 0 || rev > entry.value)) {
        report(
          'revision_gap_or_wrong_head',
          table: 'documents',
          record: _recordKey([entry.key]),
        );
      }
    }
  }

  void _checkDestinations() {
    final recent = <String, String>{};
    for (final entry in drafts.entries) {
      final draft = entry.value;
      if (documents[draft.doc] != draft.base) continue;
      final current = recent[draft.doc];
      if (current == null ||
          draft.updated.compareTo(drafts[current]!.updated) > 0 ||
          (draft.updated == drafts[current]!.updated &&
              entry.key.compareTo(current) < 0)) {
        recent[draft.doc] = entry.key;
      }
    }
    final availability = <String, bool>{};
    for (final target in destinations) {
      final head = documents[target.doc];
      final anchor = target.anchor;
      final String? reason;
      if (head == null) {
        reason = 'missing_target_document';
      } else if (!availability.putIfAbsent(
        target.doc,
        () => _isAvailable(target.doc),
      )) {
        reason = 'unavailable_target_document';
      } else if (anchor != null) {
        final status =
            anchors[(target.doc, recent[target.doc] ?? head, anchor)];
        reason = status == null
            ? 'missing_target_anchor'
            : status == 'active'
            ? null
            : 'unavailable_target_anchor';
      } else {
        reason = null;
      }
      if (reason != null) {
        increment('unresolved_links');
        report(
          reason,
          table: target.table,
          record: target.record,
          blocking: false,
        );
      }
    }
  }

  bool _isAvailable(String doc) {
    final visited = <String>{};
    String? cursor = doc;
    while (cursor != null && visited.add(cursor)) {
      final row = nodes[cursor];
      if (row == null || row.deleted || works[row.work] != false) return false;
      cursor = row.parent;
    }
    return cursor == null;
  }
}

class _RangeSource {
  _RangeSource(this.db);
  final Database db;
  (Object?, Object?)? _lastKey;
  ({String body, Set<int> edges})? _lastValue;

  ({String body, Set<int> edges})? forRow(Map<String, Object?> row) {
    final draft = row['draft'];
    final key = draft == null ? (row['doc'], row['rev']) : (draft, null);
    if (key == _lastKey) return _lastValue;
    final found = draft == null
        ? db.select(
            'SELECT CAST(body AS BLOB) AS body FROM revisions WHERE doc=? AND rev=?',
            [key.$1, key.$2],
          )
        : db.select(
            'SELECT CAST(body AS BLOB) AS body FROM drafts WHERE id=?',
            [draft],
          );
    _lastKey = key;
    _lastValue = null;
    if (found.isNotEmpty) {
      final bytes = found.single['body'] as Uint8List?;
      final body = bytes == null ? '' : _decodeText(bytes);
      _lastValue = (body: body, edges: graphemeBoundaries(body));
    }
    return _lastValue;
  }
}
