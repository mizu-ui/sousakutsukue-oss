import 'dart:convert';
import 'dart:io';

import 'package:mvp/legacy.dart';

import 'project_ui_workspace.dart';
import 'src/sqlite_audit.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('検証対象のSQLiteファイルを1件指定してください。');
    exitCode = 2;
    return;
  }
  final source = File(args.single);
  if (!await source.exists()) {
    stdout.writeln(
      jsonEncode({'structure': 'UNTESTED', 'migration': 'UNTESTED'}),
    );
    return;
  }
  final scratch = await Directory.systemTemp.createTemp('novel-compatibility-');
  String? before;
  var stage = 'snapshot';
  var structure = 'UNTESTED';
  var migration = 'UNTESTED';
  final evidence = <String, Object?>{};
  try {
    before = await digest(source);
    final input = File.fromUri(scratch.uri.resolve('verification.bak'));
    await copyStandaloneAuditInput(source, input);
    if (await digest(input) != before) throw const FormatException();
    final workspace = ProjectUiWorkspace.open(
      Directory.fromUri(scratch.uri.resolve('isolated-workspace/')),
    );
    try {
      stage = 'structure';
      final preview = await workspace.preview(input);
      final summary = preview.direct;
      if (summary == null) throw const FormatException();
      structure = 'PASS';
      evidence.addAll({
        'works': summary.works,
        'documents': summary.documents,
        'metadata': summary.metadata,
        'bytes': preview.bytes,
      });
      stage = 'migration';
      await workspace.migrate(preview);
      final catalog = await workspace.scan();
      if (catalog.rejected.isNotEmpty ||
          catalog.pending != 0 ||
          catalog.projects.length != summary.works ||
          await digest(input) != before) {
        throw const FormatException();
      }
      migration = 'PASS';
    } finally {
      workspace.close();
    }
  } catch (_) {
    // SQLite errors can include SQL parameters. Keep them out of evidence.
    if (stage == 'migration') {
      migration = 'FAIL';
    } else {
      structure = 'FAIL';
    }
    evidence['failedStage'] = stage;
    exitCode = 1;
  } finally {
    final unchanged = before != null && await digest(source) == before;
    await scratch.delete(recursive: true);
    if (!unchanged) {
      exitCode = 1;
      if (migration == 'PASS') migration = 'FAIL';
    }
    stdout.writeln(
      jsonEncode({
        'structure': structure,
        'migration': migration,
        'sourceUnchanged': unchanged,
        ...evidence,
      }),
    );
  }
}
