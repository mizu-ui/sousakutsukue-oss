import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'project_exchange_fixture.dart';

Future<void> stopWorker(
  Directory temp,
  List<String> args, {
  List<String> extra = const [],
  String script = 'test/fixtures/editor_project_worker.dart',
}) async {
  final dart = dartSdkExecutable();
  final marker = exchangeFile(temp, 'child.pid');
  final worker = await Process.start(dart, [
    'run',
    script,
    ...args,
    marker.path,
    ...extra,
  ]);
  final stdout = worker.stdout.drain<void>();
  final stderr = utf8.decoder.bind(worker.stderr).join();
  int? exit;
  worker.exitCode.then((value) => exit = value);
  int? child;
  try {
    final watch = Stopwatch()..start();
    while (watch.elapsed < const Duration(seconds: 60) && exit == null) {
      if (await marker.exists()) {
        child = int.tryParse(await marker.readAsString());
        if (child != null) break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    if (child == null) {
      final error = exit == null ? '' : await stderr;
      fail('Child did not reach ${args.last} (exit $exit)\n$error');
    }
    expect(Process.killPid(child, ProcessSignal.sigkill), isTrue);
    child = null;
    expect(
      await worker.exitCode.timeout(const Duration(seconds: 15)),
      isNot(0),
    );
    await Future.wait([stdout, stderr]);
  } finally {
    if (child != null) Process.killPid(child, ProcessSignal.sigkill);
    worker.kill(ProcessSignal.sigkill);
  }
}

String dartSdkExecutable() {
  final executable = Platform.isWindows ? 'dart.exe' : 'dart';
  var directory = File(Platform.resolvedExecutable).parent;
  var dart = executable;
  while (directory.path != directory.parent.path) {
    final candidate = exchangeFile(directory, 'dart-sdk/bin/$executable');
    if (candidate.existsSync()) {
      dart = candidate.path;
      break;
    }
    directory = directory.parent;
  }
  return dart;
}
