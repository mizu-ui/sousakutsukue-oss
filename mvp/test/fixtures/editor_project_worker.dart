import 'dart:io';

import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_reference.dart';

import '../../tool/src/sqlite_audit.dart';
import 'project_exchange_fixture.dart';

const interruptedBody = '停止試験😀《《原文》》';
List<ManuscriptReference> stopReferences(String project) => [
  (
    id: 'forced-anchor',
    name: '停止点',
    target: null,
    range: (start: 0, end: 1, anchor: '停', status: DecorationStatus.active),
  ),
  (
    id: 'forced-link',
    name: null,
    target: (document: 'd1', anchor: 'forced-anchor', project: project),
    range: (start: 1, end: 2, anchor: '止', status: DecorationStatus.active),
  ),
];

Future<void> main(List<String> args) async {
  final [mode, root, project, point, signal, ...extra] = args;
  void pause() {
    File(signal).writeAsStringSync('$pid', flush: true);
    stdin.readLineSync();
  }

  if (mode == 'register') {
    final package = await buildMigratedProjectExchange(
      Directory(extra.single),
      operation: exchangeOperation,
      project: project,
    );
    await provisionSyntheticEditorProject(
      Directory(root),
      package,
      checkpoint: (phase) async {
        if (phase.name == point) pause();
      },
    );
    return;
  }
  final store = openSyntheticEditorProject(
    Directory(root),
    project,
    checkpoint: (phase) {
      if (phase.name == point) pause();
    },
  );
  try {
    if (mode == 'draft') {
      store.keepDraft(
        'forced',
        'd1',
        2,
        interruptedBody,
        manuscriptReferences: stopReferences(project),
      );
    } else if (mode == 'after-draft' || mode == 'memory-only') {
      store.keepDraft(
        'forced',
        'd1',
        2,
        interruptedBody,
        manuscriptReferences: stopReferences(project),
      );
      if (mode == 'memory-only') {
        // The child holds a different body while it is blocked at the marker.
        // Only the earlier body has passed through SQLite.
        final volatileBody = '揮発変更$interruptedBody';
        pause();
        if (volatileBody.isEmpty) throw StateError('Test body is empty');
      } else {
        pause();
      }
    } else if (mode == 'revision' || mode == 'after-save') {
      store.save(
        'forced',
        'd1',
        2,
        interruptedBody,
        manuscriptReferences: stopReferences(project),
      );
      if (mode == 'after-save') pause();
    } else {
      throw ArgumentError.value(mode);
    }
  } finally {
    store.close();
  }
}
