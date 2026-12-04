import 'dart:convert';
import 'dart:io';

import 'package:mvp/work_cli.dart';

Future<void> main(List<String> args) async {
  stdout.encoding = utf8;
  stderr.encoding = utf8;
  exitCode = await runWorkCli(args, out: stdout, err: stderr);
}
