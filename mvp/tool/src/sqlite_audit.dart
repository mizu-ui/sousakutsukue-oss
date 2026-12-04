import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:mvp/ai_proposal_schema.dart';
import 'package:mvp/author_diff.dart'
    show normalizeHistoricalAiDecorationPayload;
import 'package:mvp/author_review_schema.dart';
import 'package:mvp/editor_project_format.dart';
import 'package:mvp/exclusive_file.dart' show publishFileExclusive;
import 'package:mvp/manuscript_decoration.dart' show graphemeBoundaries;
import 'package:mvp/reference_store.dart' show referenceSchema;
import 'package:mvp/sqlite_open.dart';
import 'package:mvp/store.dart'
    show applicationId, schema, decorationSchema, Store, atomic;
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

part 'sqlite_audit_schema.dart';
part 'sqlite_audit_checks.dart';
part 'project_migration.dart';
part 'project_migration_storage.dart';
part 'project_publication.dart';
part 'project_publication_manifest.dart';
part 'project_publication_catalog.dart';
part 'project_exchange_zip.dart';
part 'project_exchange_manifest.dart';
part 'project_exchange.dart';
part 'project_exchange_io.dart';
part 'editor_project_workspace.dart';
part 'editor_project_exchange.dart';
part 'unified_project_catalog.dart';

typedef AuditIssue = ({
  String code,
  String? table,
  String? record,
  bool blocking,
});

typedef AuditDifference = ({
  String code,
  String? table,
  String? record,
  String? column,
});

class SqliteInventory {
  SqliteInventory._({
    required this.applicationId,
    required this.schemaVersion,
    required this.complete,
    required Map<String, Map<String, Map<String, String>>> tables,
    required Map<String, int> counts,
    required List<AuditIssue> issues,
  }) : records = Map.unmodifiable({
         for (final table in tables.entries)
           table.key: Map<String, Map<String, String>>.unmodifiable({
             for (final row in table.value.entries)
               row.key: Map<String, String>.unmodifiable(row.value),
           }),
       }),
       counts = Map.unmodifiable(counts),
       issues = List.unmodifiable(issues);

  final int? applicationId;
  final int? schemaVersion;
  final bool complete;
  final Map<String, int> counts;
  final List<AuditIssue> issues;

  /// Table, opaque primary-key digest, column, and typed value fingerprint.
  final Map<String, Map<String, Map<String, String>>> records;

  bool get isValid => complete && !issues.any((issue) => issue.blocking);

  Map<String, Object?> summary() => {
    'applicationId': applicationId,
    'schemaVersion': schemaVersion,
    'complete': complete,
    'valid': isValid,
    'counts': counts,
    'issues': issues
        .map(
          (issue) => {
            'code': issue.code,
            'table': issue.table,
            'record': issue.record,
            'blocking': issue.blocking,
          },
        )
        .toList(),
  };
}

class AuditComparison {
  AuditComparison._(
    List<AuditDifference> differences,
    List<AuditDifference> accepted,
  ) : differences = List.unmodifiable(differences),
      accepted = List.unmodifiable(accepted);

  final List<AuditDifference> differences;
  final List<AuditDifference> accepted;
  bool get passed => differences.isEmpty;
}

/// An explicit contract for a new setting, such as a future project UUID.
/// It cannot permit a change to an existing setting or any other field.
typedef ExpectedSettingAddition = ({String key, String value});

AuditComparison compareSqliteInventories(
  SqliteInventory before,
  SqliteInventory after, {
  bool allowKnownVersionUpgrade = false,
  List<ExpectedSettingAddition> expectedNewSettings = const [],
}) {
  final differences = <AuditDifference>[];
  final accepted = <AuditDifference>[];
  void add(
    String code, {
    String? table,
    String? record,
    String? column,
    bool approved = false,
  }) {
    (approved ? accepted : differences).add((
      code: code,
      table: table,
      record: record,
      column: column,
    ));
  }

  final approved = <String, String>{};
  for (final setting in expectedNewSettings) {
    final key = _recordKey([setting.key]);
    if (approved.containsKey(key) ||
        _knownSetting(setting.key) ||
        before.records['settings']?.containsKey(key) == true) {
      add('invalid_addition_rule', table: 'settings', record: key);
    }
    approved[key] = _fingerprint(setting.value);
  }

  bool approvedSetting(String key) =>
      approved.containsKey(key) &&
      before.records['settings']?.containsKey(key) != true &&
      after.records['settings']?[key]?['value'] == approved[key];

  if (!before.isValid) add('invalid_source');
  if (!after.complete ||
      after.issues.any(
        (issue) =>
            issue.blocking &&
            !(issue.code == 'unknown_setting' &&
                issue.record != null &&
                approvedSetting(issue.record!)),
      )) {
    add('invalid_destination');
  }
  if (before.applicationId != after.applicationId)
    add('application_id_changed');
  if (before.schemaVersion != after.schemaVersion) {
    final allowed =
        allowKnownVersionUpgrade &&
        before.complete &&
        after.complete &&
        before.schemaVersion! < after.schemaVersion!;
    add('schema_version_changed', approved: allowed);
  }
  for (final key in approved.keys) {
    if (!approvedSetting(key))
      add('expected_addition_missing_or_wrong', table: 'settings', record: key);
  }

  for (final table in {
    ...before.records.keys,
    ...after.records.keys,
  }.toList()..sort()) {
    final left = before.records[table] ?? const {};
    final right = after.records[table] ?? const {};
    for (final key in {...left.keys, ...right.keys}.toList()..sort()) {
      final original = left[key];
      final candidate = right[key];
      if (original == null) {
        add(
          'record_added',
          table: table,
          record: key,
          approved: table == 'settings' && approvedSetting(key),
        );
      } else if (candidate == null) {
        add('record_missing', table: table, record: key);
      } else {
        for (final column in {
          ...original.keys,
          ...candidate.keys,
        }.toList()..sort()) {
          if (original[column] != candidate[column]) {
            add('field_changed', table: table, record: key, column: column);
          }
        }
      }
    }
  }
  return AuditComparison._(differences, accepted);
}

class _InputRejected implements Exception {
  const _InputRejected(this.code);
  final String code;
}

Future<void> _requireStandalone(File file) async {
  if (await FileSystemEntity.type(file.path, followLinks: false) !=
      FileSystemEntityType.file) {
    throw const _InputRejected('not_regular_file');
  }
  for (final suffix in ['-wal', '-shm', '-journal']) {
    if (await FileSystemEntity.type(file.path + suffix, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw const _InputRejected('sidecar_present');
    }
  }
}

Future<Digest> _fileHash(File file) => sha256.bind(file.openRead()).first;

Future<void> _validateHeader(File file) async {
  final handle = await file.open(mode: FileMode.read);
  try {
    final header = await handle.read(100);
    if (header.isEmpty) throw const _InputRejected('empty_file');
    const magic = 'SQLite format 3\u0000';
    if (header.length != 100 ||
        !List.generate(
          magic.length,
          (i) => header[i] == magic.codeUnitAt(i),
        ).every((matches) => matches)) {
      throw const _InputRejected('invalid_sqlite_header');
    }
    if (header[18] != 1 || header[19] != 1) {
      throw const _InputRejected('unsupported_journal_header');
    }
  } finally {
    await handle.close();
  }
}

Future<Digest> _copyDetached(File source, File temporary) async {
  await _requireStandalone(source);
  await _validateHeader(source);
  final before = await _fileHash(source);
  await source.openRead().pipe(temporary.openWrite());
  await _validateHeader(temporary);
  final copied = await _fileHash(temporary);
  final after = await _fileHash(source);
  await _requireStandalone(source);
  if (before != copied || before != after)
    throw const _InputRejected('input_changed');
  return copied;
}

/// Detach the input before a caller opens it with SQLite.
Future<void> copyStandaloneAuditInput(File source, File temporary) =>
    _exchangeOperation('legacy_snapshot_failed', () async {
      await temporary.create(exclusive: true);
      await _copyDetached(source, temporary);
    });

/// The input is a quiescent, standalone backup. SQLite only sees the private copy.
Future<SqliteInventory> inspectSqlite(File input) async {
  final scan = _AuditScan();
  await _inspectDetached(input, scan.report, (db, _) => scan.inspect(db));
  return scan.finish();
}

Future<void> _inspectDetached(
  File input,
  void Function(String) report,
  void Function(Database, Digest) inspect,
) async {
  Directory? temp;
  try {
    temp = await Directory.systemTemp.createTemp('sousakutsukue-audit-');
    final copy = File.fromUri(temp.uri.resolve('input.db'));
    final digest = await _copyDetached(input, copy);
    final db = openSqliteDatabase(copy.path, mode: OpenMode.readOnly);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('PRAGMA query_only=ON');
      inspect(db, digest);
    } finally {
      db.close();
    }
  } on _InputRejected catch (error) {
    report(error.code);
  } on FileSystemException {
    report('file_access_failed');
  } on SqliteException {
    report('sqlite_read_failed');
  } on FormatException {
    report('invalid_text_or_value');
  } finally {
    if (temp != null) {
      try {
        await for (final file in temp.list(followLinks: false)) {
          await file.delete();
        }
        await temp.delete();
      } on FileSystemException {
        report('temporary_cleanup_failed');
      }
    }
  }
}

String _recordKey(List<Object?> values) =>
    sha256.convert(utf8.encode(jsonEncode(values))).toString();

String _decodeText(Uint8List bytes) {
  final value = utf8.decode(bytes);
  // Dart's UTF-8 decoder strips an initial BOM. In a SQLite TEXT that BOM is
  // a character of the value and must participate in equality and offsets.
  if (bytes.length >= 3 &&
      bytes[0] == 0xef &&
      bytes[1] == 0xbb &&
      bytes[2] == 0xbf) {
    return String.fromCharCode(0xfeff) + value;
  }
  return value;
}

String _fingerprint(Object? value) => switch (value) {
  null => 'null',
  String text => 'text:${sha256.convert(utf8.encode(text))}',
  int number => 'integer:${_recordKey([number])}',
  double number => 'real:${_recordKey([number.toString()])}',
  Uint8List bytes => 'blob:${sha256.convert(bytes)}',
  _ => throw const FormatException('Unsupported SQLite storage class'),
};
