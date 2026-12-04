part of 'sqlite_audit.dart';

class _Table {
  const _Table(
    this.name,
    this.key,
    this.columns, {
    this.integers = const {},
    this.nullable = const {},
    this.since = 1,
  });

  final String name;
  final List<String> key;
  final List<String> columns;
  final Set<String> integers;
  final Set<String> nullable;
  final int since;
}

const _tables = [
  _Table(
    'works',
    ['id'],
    ['id', 'name', 'position', 'deleted'],
    integers: {'position', 'deleted'},
  ),
  _Table(
    'nodes',
    ['id'],
    ['id', 'work', 'parent', 'name', 'kind', 'position', 'deleted'],
    integers: {'position', 'deleted'},
    nullable: {'parent'},
  ),
  _Table('documents', ['id'], ['id', 'head'], integers: {'head'}),
  _Table(
    'revisions',
    ['doc', 'rev'],
    ['doc', 'rev', 'body', 'created'],
    integers: {'rev'},
    nullable: {'body'},
  ),
  _Table(
    'drafts',
    ['id'],
    ['id', 'doc', 'base', 'body', 'updated'],
    integers: {'base'},
  ),
  _Table('settings', ['key'], ['key', 'value']),
  _Table('import_intent', ['id'], ['id', 'payload']),
  _Table('import_receipt', ['id'], ['id', 'result']),
  _Table('normal_import', ['source'], ['source', 'request']),
  _Table(
    'legacy_raw',
    ['request', 'source_table', 'legacy_id'],
    ['request', 'source_table', 'legacy_id', 'target', 'data'],
    integers: {'legacy_id'},
    nullable: {'target'},
  ),
  _Table(
    'revision_decoration',
    ['doc', 'rev'],
    ['doc', 'rev', 'payload'],
    integers: {'rev'},
    since: 2,
  ),
  _Table('draft_decoration', ['draft'], ['draft', 'payload'], since: 2),
  _Table(
    'revision_reference',
    ['doc', 'rev', 'id'],
    [
      'doc',
      'rev',
      'id',
      'name',
      'target_doc',
      'target_anchor',
      'start',
      'end',
      'quote',
      'status',
    ],
    integers: {'rev', 'start', 'end'},
    nullable: {'name', 'target_doc', 'target_anchor'},
    since: 3,
  ),
  _Table(
    'draft_reference',
    ['draft', 'id'],
    [
      'draft',
      'id',
      'name',
      'target_doc',
      'target_anchor',
      'start',
      'end',
      'quote',
      'status',
    ],
    integers: {'start', 'end'},
    nullable: {'name', 'target_doc', 'target_anchor'},
    since: 3,
  ),
];

const _schemaQuery =
    'SELECT type,name,tbl_name,sql FROM sqlite_schema ORDER BY type,name';

bool _matchesSchema(Database source, int version) {
  final expected = sqlite3.openInMemory();
  try {
    expected.execute(schema);
    if (version >= 2) expected.execute(decorationSchema);
    if (version >= 3) expected.execute(referenceSchema);
    return jsonEncode(expected.select(_schemaQuery)) ==
        jsonEncode(source.select(_schemaQuery));
  } finally {
    expected.close();
  }
}

bool _knownSetting(String key) =>
    const {'template', 'work', 'document'}.contains(key) ||
    (key.startsWith('legacy_warnings:') &&
        key.length > 'legacy_warnings:'.length);

String _readRowsSql(_Table table) {
  final columns = [
    for (final column in table.columns) ...[
      'typeof("$column") AS "_type_$column"',
      '''CASE WHEN typeof("$column")='text' THEN CAST("$column" AS BLOB)
         ELSE "$column" END AS "$column"''',
    ],
  ].join(',');
  final order = table.key.map((column) => '"$column"').join(',');
  return 'SELECT $columns FROM "${table.name}" ORDER BY $order';
}
