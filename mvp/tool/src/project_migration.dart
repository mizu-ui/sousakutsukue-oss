part of 'sqlite_audit.dart';

enum MigrationScope { project, shared, application, unclassified }

typedef MigrationRecord = ({String table, String key});
typedef MigrationIssue = ({
  String code,
  String? table,
  String? record,
  String? project,
  String? peerLibrary,
  String? column,
});

typedef _Values = Map<String, Object?>;
typedef _Route = ({MigrationScope scope, String? owner, List<String> members});
typedef _Link = ({String? project, String? warning});

class MigrationPlan {
  MigrationPlan._(this.library, this._source);

  final String library;
  final _MigrationSource _source;
  final _projects = <String, String>{};
  final _routes = <MigrationRecord, _Route>{};
  final _links = <MigrationRecord, _Link>{};
  final _requestProjects = <String, List<String>>{};
  final _issues = <MigrationIssue>[];
  final _unclassified = <MigrationRecord, _Values>{};

  Map<String, String> get projects => Map.unmodifiable(_projects);
  List<MigrationIssue> get issues => List.unmodifiable(_issues);
  Map<MigrationRecord, _Values> get unclassified =>
      Map.unmodifiable(_unclassified);
  List<AuditIssue> get sourceIssues => _source.inventory.issues;
  SqliteInventory get inventory => _source.inventory;
  String? get sourceSha256 => _source.digest?.toString();
  Map<String, String> get workNames => Map.unmodifiable({
    for (final entry in _source.byTable('works').entries)
      entry.key: entry.value['name'] as String,
  });
  int get crossProjectReferences => _links.entries.where((entry) {
    final destination = entry.value.project;
    return destination != null && destination != _routes[entry.key]?.owner;
  }).length;
  int get unresolvedReferences => _links.entries
      .where(
        (entry) =>
            _source.rows[entry.key]?['target_doc'] != null &&
            entry.value.project == null,
      )
      .length;
  bool get passed => _issues.isEmpty;

  void _report(String code, {MigrationRecord? row, String? peerLibrary}) {
    _issues.add((
      code: code,
      table: row?.table,
      record: row?.key,
      project: null,
      peerLibrary: peerLibrary,
      column: null,
    ));
  }

  void _rejectRow(MigrationRecord row, String code) {
    _report(code, row: row);
    _unclassified[row] = _source.rows[row]!;
  }

  void _classify(Map<String, String>? projectIds) {
    final works = _source.byTable('works');
    final nodes = _source.byTable('nodes');
    final documents = _source.byTable('documents');
    final drafts = _source.byTable('drafts');
    final intents = _source.byTable('import_intent');
    final receipts = _source.byTable('import_receipt');
    final legacyIds = _entityIds().map((entry) => entry.$2).toSet();
    if (projectIds != null) {
      for (final work in {...works.keys, ...projectIds.keys}) {
        final project = projectIds[work];
        if (!works.containsKey(work) ||
            project == null ||
            !_projectUuid.hasMatch(project) ||
            !legacyIds.add(project)) {
          _report(
            'invalid_project_mapping',
            row: (table: 'works', key: _recordKey([work])),
          );
        }
      }
      if (!passed) return;
      _projects.addAll(projectIds);
    } else {
      for (final work in works.keys) {
        String uuid;
        do {
          uuid = const Uuid().v4();
        } while (!legacyIds.add(uuid));
        _projects[work] = uuid;
      }
    }

    String? projectForNode(Object? node) => _projects[nodes[node]?['work']];
    for (final request in intents.keys) {
      final receipt = receipts[request];
      _requestProjects[request] = List.unmodifiable(
        [
          if (receipt != null)
            for (final work in jsonDecode(receipt['result'] as String) as List)
              _projects[work]!,
        ]..sort(),
      );
    }

    final warnings = {
      for (final issue in sourceIssues)
        if (!issue.blocking && issue.record != null && issue.table != null)
          (table: issue.table!, key: issue.record!): issue.code,
    };
    const selections = {'template', 'work', 'document'};
    for (final MapEntry(key: row, value: values) in _source.rows.entries) {
      List<String>? members;
      String? owner;
      switch (row.table) {
        case 'works':
          owner = _projects[values['id']];
        case 'nodes':
          owner = _projects[values['work']];
        case 'documents':
          owner = projectForNode(values['id']);
        case 'revisions':
        case 'drafts':
        case 'revision_decoration':
        case 'revision_reference':
          owner = projectForNode(values['doc']);
        case 'draft_decoration':
        case 'draft_reference':
          owner = projectForNode(drafts[values['draft']]?['doc']);
        case 'settings':
          final key = values['key'] as String;
          members = selections.contains(key)
              ? const []
              : _requestProjects[key.substring('legacy_warnings:'.length)];
        case 'import_intent':
        case 'import_receipt':
          members = _requestProjects[values['id']];
        case 'normal_import':
          members = _requestProjects[values['request']];
        case 'legacy_raw':
          final requestMembers = _requestProjects[values['request']]!;
          if (values['source_table'] == 'android_metadata') {
            members = requestMembers;
          } else {
            final project = values['source_table'] == 'novel'
                ? _projects[values['target']]
                : projectForNode(values['target']);
            if (requestMembers.contains(project)) owner = project;
          }
      }

      if (owner != null) members = [owner];
      final scope = switch (members?.length) {
        null => MigrationScope.unclassified,
        0 => MigrationScope.application,
        1 => MigrationScope.project,
        _ => MigrationScope.shared,
      };
      if (members == null) {
        _rejectRow(row, 'unclassified_record');
      } else {
        _routes[row] = (
          scope: scope,
          owner: scope == MigrationScope.project ? members.single : null,
          members: List.unmodifiable(members),
        );
      }
      if (_referenceTables.contains(row.table)) {
        final doc = values['target_doc'];
        _links[row] = (
          project: documents.containsKey(doc) ? projectForNode(doc) : null,
          warning: warnings[row],
        );
      }
    }
  }

  Iterable<(String, Object, MigrationRecord)> _entityIds() sync* {
    for (final MapEntry(key: row, value: values) in _source.rows.entries) {
      final domain = switch (row.table) {
        'works' => 'work',
        'nodes' => 'node', // Document IDs are also node IDs.
        'drafts' => 'draft',
        'revision_reference' || 'draft_reference' => 'reference',
        'import_intent' => 'import_request',
        _ => null,
      };
      if (domain != null) yield (domain, values['id']!, row);
      if (row.table == 'revision_decoration' ||
          row.table == 'draft_decoration') {
        for (final mark in jsonDecode(values['payload'] as String) as List) {
          yield ('decoration', mark['id'] as String, row);
        }
      }
    }
  }

  void _checkOtherLibraries(Iterable<MigrationPlan> libraries) {
    final ids = {library};
    final ours = _entityIds().toList();
    for (final other in libraries) {
      if (!ids.add(other.library)) {
        _report('duplicate_source_library', peerLibrary: other.library);
      }
      if (!other.passed) {
        _report('invalid_peer_library', peerLibrary: other.library);
        continue;
      }
      final theirs = {
        for (final (domain, id, _) in other._entityIds()) (domain, id),
      };
      final collisions = <MigrationRecord>{};
      for (final (domain, id, row) in ours) {
        if (theirs.contains((domain, id)) && collisions.add(row)) {
          _report('ambiguous_legacy_id', row: row, peerLibrary: other.library);
        }
      }
      final documents = other._source.byTable('documents');
      for (final row in _links.keys) {
        if (_links[row]!.project == null &&
            documents.containsKey(_source.rows[row]!['target_doc'])) {
          _report(
            'ambiguous_external_target',
            row: row,
            peerLibrary: other.library,
          );
        }
      }
    }
  }
}

const _referenceTables = {'revision_reference', 'draft_reference'};

class _MigrationSource {
  _MigrationSource(this.inventory, this.rows, this.digest);

  final SqliteInventory inventory;
  final Map<MigrationRecord, _Values> rows;
  final Digest? digest;

  Map<String, _Values> byTable(String table) => {
    for (final MapEntry(key: row, value: values) in rows.entries)
      if (row.table == table) values['id'] as String: values,
  };
}

Future<_MigrationSource> _readMigrationSource(File file) async {
  final rows = <MigrationRecord, _Values>{};
  final scan = _AuditScan(
    capture: (table, key, row) =>
        rows[(table: table.name, key: key)] = Map.unmodifiable(row),
  );
  Digest? digest;
  await _inspectDetached(file, scan.report, (db, hash) {
    digest = hash;
    scan.inspect(db);
  });
  return _MigrationSource(scan.finish(), rows, digest);
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

final _projectUuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// The caller supplies the persistent identity of each synthetic library.
/// A previously fixed work-to-project assignment can be supplied for a retry.
Future<MigrationPlan> planSyntheticMigration(
  File source, {
  required String library,
  Iterable<MigrationPlan> otherLibraries = const [],
  Map<String, String>? projectIds,
}) async {
  final input = await _readMigrationSource(source);
  final plan = MigrationPlan._(library, input);
  if (!_uuid.hasMatch(library)) plan._report('invalid_source_library_id');
  if (!input.inventory.isValid) {
    plan._report('invalid_source');
    for (final issue in input.inventory.issues.where(
      (issue) => issue.blocking,
    )) {
      final table = issue.table;
      final key = issue.record;
      if (table == null || key == null) continue;
      final row = (table: table, key: key);
      if (input.rows.containsKey(row)) plan._rejectRow(row, issue.code);
    }
    return plan;
  }
  if (plan.passed) plan._classify(projectIds);
  if (plan.passed) plan._checkOtherLibraries(otherLibraries);
  return plan;
}
