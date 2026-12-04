import 'dart:convert';
import 'dart:io';

import 'src/sqlite_audit.dart';

Future<void> main(List<String> args) async {
  const usage =
      'Usage: dart run tool/sqlite_audit.dart inventory <detached.db>\n'
      '       dart run tool/sqlite_audit.dart compare <before.db> <after.db>';
  final encoder = const JsonEncoder.withIndent('  ');
  if (args.length == 2 && args.first == 'inventory') {
    final report = await inspectSqlite(File(args[1]));
    stdout.writeln(encoder.convert(report.summary()));
    exitCode = report.isValid ? 0 : 1;
    return;
  }
  if (args.length == 3 && args.first == 'compare') {
    final before = await inspectSqlite(File(args[1]));
    final after = await inspectSqlite(File(args[2]));
    final result = compareSqliteInventories(before, after);
    stdout.writeln(
      encoder.convert({
        'passed': result.passed,
        'before': before.summary(),
        'after': after.summary(),
        'differences': result.differences
            .map(
              (item) => {
                'code': item.code,
                'table': item.table,
                'record': item.record,
                'column': item.column,
              },
            )
            .toList(),
      }),
    );
    exitCode = result.passed ? 0 : 1;
    return;
  }
  stderr.writeln(usage);
  exitCode = 2;
}
