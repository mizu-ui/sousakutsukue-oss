import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_reference.dart';
import 'package:mvp/reference_store.dart' show referenceSchema;
import 'package:mvp/sqlite_open.dart';
import 'package:mvp/store.dart';

import 'src/sqlite_audit.dart';

const _library = 'ae4d213e-5d8b-474a-9798-ceb50218f4fb';
const _operation = '52ca444f-2911-4fd2-b774-2a7ff460e55a';
const _when = '2020-01-01T00:00:00.000Z';

File _file(Directory root, String name) => File.fromUri(root.uri.resolve(name));

void _seed(File file, int documents, String body) {
  final db = openSqliteDatabase(file.path);
  try {
    db.execute(schema);
    db.execute(decorationSchema);
    db.execute(referenceSchema);
    db.execute('PRAGMA application_id=$applicationId; PRAGMA user_version=3');
    db.execute('PRAGMA foreign_keys=ON');
    atomic(db, () {
      db.execute("INSERT INTO works VALUES('w','計測',0,0)");
      for (var doc = 0; doc < documents; doc++) {
        final id = 'd$doc';
        final head = doc == 0 ? 8 : 0;
        db.execute("INSERT INTO nodes VALUES(?,'w',NULL,?,'document',?,0)", [
          id,
          id,
          doc,
        ]);
        db.execute('INSERT INTO documents VALUES(?,?)', [id, head]);
        for (var rev = 0; rev <= head; rev++) {
          db.execute('INSERT INTO revisions VALUES(?,?,?,?)', [
            id,
            rev,
            '$body$rev',
            _when,
          ]);
          if (doc == 0) {
            for (var index = 0; index < 20; index++) {
              db.execute(
                'INSERT INTO revision_reference VALUES(?,?,?,?,?,?,?,?,?,?)',
                [
                  id,
                  rev,
                  'anchor-$index',
                  '位置 $index',
                  null,
                  null,
                  index,
                  index + 1,
                  '海',
                  'active',
                ],
              );
              db.execute(
                'INSERT INTO revision_reference VALUES(?,?,?,?,?,?,?,?,?,?)',
                [
                  id,
                  rev,
                  'link-$index',
                  null,
                  documents == 1 ? 'd0' : 'd1',
                  null,
                  index,
                  index + 1,
                  '海',
                  'active',
                ],
              );
            }
          }
        }
        for (var attempt = 0; attempt < 3; attempt++) {
          db.execute('INSERT INTO drafts VALUES(?,?,?,?,?)', [
            'seed-$doc-$attempt',
            id,
            head,
            '$body$attempt',
            _when,
          ]);
        }
      }
    });
  } finally {
    db.close();
  }
}

/// Measures one strategy in a fresh process with an independently generated DB.
Future<void> main(List<String> args) async {
  final [mode, count] = args;
  if (!{'editor', 'snapshot', 'exchange'}.contains(mode))
    throw ArgumentError.value(mode);
  final documents = int.parse(count);
  if (documents != 1 && documents != 10) throw ArgumentError.value(documents);
  final body = '海' * 100000;
  final temp = await Directory.systemTemp.createTemp('editor-performance-');
  Timer? sampleTimer;
  try {
    final source = _file(temp, 'source.sqlite');
    _seed(source, documents, body);
    final migrated = await temp.createTemp('migration-');
    final saved = await publishSyntheticMigration(
      source,
      migrated,
      operation: _operation,
      library: _library,
    );
    if (!saved.passed) throw StateError(saved.issues.toString());
    final discovered = await rebuildSyntheticCatalog(migrated);
    final project = discovered.projects.single.project;
    final package = await buildMigratedProjectExchange(
      migrated,
      operation: _operation,
      project: project,
    );
    final workspace = await temp.createTemp('work-');
    if (mode == 'exchange') {
      await _measureExchange(workspace, project, documents, package, body);
      return;
    }
    final editorMode = mode == 'editor';
    // The default five-page backup steps deliberately sleep between chunks.
    // Use one baseline save at the larger size to bound the measurement time.
    final saveCount = editorMode || documents == 1 ? 5 : 1;
    if (editorMode) {
      await provisionSyntheticEditorProject(workspace, package);
    } else {
      await importProjectExchangeStream(workspace, Stream.value(package.bytes));
    }

    var peakStage = 0;
    var peakSidecars = 0;
    var peakWorking = 0;
    ({int total, int stage, int sidecars, int primary}) footprint() {
      var total = 0;
      var staged = 0;
      var sidecars = 0;
      var primary = 0;
      for (final entry
          in workspace
              .listSync(recursive: true, followLinks: false)
              .whereType<File>()) {
        try {
          final filename = entry.uri.pathSegments.last;
          final size = entry.lengthSync();
          total += size;
          if (entry.uri.pathSegments.contains('.staging')) staged += size;
          if (filename.endsWith('-wal') ||
              filename.endsWith('-shm') ||
              filename.endsWith('-journal'))
            sidecars += size;
          if (filename == 'project.sqlite' &&
              !entry.uri.pathSegments.contains('.staging'))
            primary += size;
        } on FileSystemException {
          // The measured process can close a transient file between samples.
        }
      }
      return (
        total: total,
        stage: staged,
        sidecars: sidecars,
        primary: primary,
      );
    }

    final before = footprint();
    void sample() {
      final measured = footprint();
      if (measured.stage > peakStage) peakStage = measured.stage;
      if (measured.sidecars > peakSidecars) peakSidecars = measured.sidecars;
      if (measured.total > peakWorking) peakWorking = measured.total;
    }

    final workStartRss = ProcessInfo.currentRss;
    final saves = <int>[];
    final drafts = <int>[];
    final broadLookup = <int>[];
    final narrowLookup = <int>[];
    int? annotatedSave;
    int reopen;
    int catalog;
    sampleTimer = Timer.periodic(
      const Duration(milliseconds: 15),
      (_) => sample(),
    );
    if (editorMode) {
      final store = openSyntheticEditorProject(workspace, project);
      try {
        for (var i = 0; i < 10; i++) {
          var watch = Stopwatch()..start();
          final old = store
              .drafts()
              .where((row) => row['doc'] == 'd0' && row['base'] == 8)
              .firstOrNull;
          broadLookup.add(watch.elapsedMicroseconds);
          watch = Stopwatch()..start();
          final filtered = store.pendingDraft('d0', 8);
          narrowLookup.add(watch.elapsedMicroseconds);
          if (old?['id'] != filtered?['id'])
            throw StateError('Draft selection changed');
        }
        var base = 8;
        for (var i = 0; i < saveCount; i++) {
          final watch = Stopwatch()..start();
          base = store.save(
            'series',
            'd0',
            base,
            '$body$i-save',
            manuscriptReferences: const [],
          );
          saves.add(watch.elapsedMicroseconds);
          sample();
        }
        final mark = (
          id: 'draft-mark',
          name: '位置',
          target: null,
          range: (
            start: 0,
            end: 1,
            anchor: '海',
            status: DecorationStatus.active,
          ),
        );
        final references = <ManuscriptReference>[
          mark,
          for (var i = 0; i < 20; i++)
            (
              id: 'draft-link-$i',
              name: null,
              target: (document: 'd0', anchor: 'draft-mark', project: project),
              range: (
                start: i,
                end: i + 1,
                anchor: '海',
                status: DecorationStatus.active,
              ),
            ),
        ];
        for (var i = 0; i < 7; i++) {
          final watch = Stopwatch()..start();
          store.keepDraft(
            'benchmark',
            'd0',
            base,
            '$body$i-draft',
            manuscriptReferences: references,
          );
          drafts.add(watch.elapsedMicroseconds);
          sample();
        }
        final annotatedWatch = Stopwatch()..start();
        final annotatedRevision = store.save(
          'benchmark',
          'd0',
          base,
          '$body-annotated',
          manuscriptReferences: references,
        );
        annotatedSave = annotatedWatch.elapsedMicroseconds;
        if (annotatedRevision != base + 1 ||
            store.references.revision('d0', annotatedRevision).length !=
                references.length) {
          throw StateError('Annotated save did not retain its references');
        }
        sample();
      } finally {
        store.close();
      }
      var watch = Stopwatch()..start();
      openSyntheticEditorProject(workspace, project).close();
      reopen = watch.elapsedMicroseconds;
      watch = Stopwatch()..start();
      final registered = await rebuildEditorProjectCatalog(workspace);
      catalog = watch.elapsedMicroseconds;
      if (registered.projects.single.ticket <= 0)
        throw StateError('Did not rediscover edited project');
    } else {
      for (var i = 0; i < saveCount; i++) {
        final watch = Stopwatch()..start();
        await saveSyntheticExchangeRevision(
          workspace,
          project,
          document: 'd0',
          body: '$body$i-save',
          created: _when,
          onCheckpoint: (_) async => sample(),
        );
        saves.add(watch.elapsedMicroseconds);
        sample();
      }
      var watch = Stopwatch()..start();
      await buildCurrentProjectExchange(workspace, project);
      reopen = watch.elapsedMicroseconds;
      watch = Stopwatch()..start();
      final registered = await rebuildExchangeCatalog(workspace);
      catalog = watch.elapsedMicroseconds;
      if (registered.projects.single.generation != saveCount)
        throw StateError('Incorrect exchange generation');
    }
    sampleTimer.cancel();
    final after = footprint();
    stdout.writeln(
      jsonEncode({
        'mode': mode,
        'documents': documents,
        'charactersPerDocument': body.length,
        'saveUs': saves,
        'draftUs': drafts,
        'annotatedSaveUs': annotatedSave,
        'broadLookupUs': broadLookup,
        'narrowLookupUs': narrowLookup,
        'reopenUs': reopen,
        'catalogUs': catalog,
        'startRssBytes': workStartRss,
        'maxProcessRssBytes': ProcessInfo.maxRss,
        'startWorkspaceBytes': before.total,
        'peakWorkStageBytes': peakStage,
        'peakSidecarBytes': peakSidecars,
        'peakWorkspaceBytes': peakWorking,
        'primaryGrowthBytes': after.primary - before.primary,
        'workspaceGrowthBytes': after.total - before.total,
      }),
    );
  } finally {
    sampleTimer?.cancel();
    await temp.delete(recursive: true);
  }
}

Future<void> _measureExchange(
  Directory workspace,
  String project,
  int documents,
  ProjectExchangeArchive package,
  String body,
) async {
  await provisionSyntheticEditorProject(workspace, package);
  final store = openSyntheticEditorProject(workspace, project);
  final samples = <Map<String, int>>[];
  final staging = Directory.fromUri(workspace.uri.resolve('.staging/'));
  var peakStage = 0;
  Timer? sampler;
  try {
    store.save(
      'measurement',
      'd0',
      8,
      '$body-edited',
      manuscriptReferences: const [],
    );
    final expected = inventorySyntheticEditorProject(workspace, project);
    sampler = Timer.periodic(const Duration(milliseconds: 5), (_) {
      try {
        final bytes = staging
            .listSync(recursive: true)
            .whereType<File>()
            .fold(0, (sum, file) => sum + file.lengthSync());
        if (bytes > peakStage) peakStage = bytes;
      } on FileSystemException {
        // A temporary file disappeared between enumeration and reading size.
      }
    });
    for (var retry = 0; retry < 3; retry++) {
      final watch = Stopwatch()..start();
      final snapshot = await buildEditedProjectExchange(workspace, project);
      if (snapshot.inventorySha256 != expected.sha256)
        throw StateError('Snapshot rows changed');
      if (snapshot.snapshotBytes > peakStage)
        peakStage = snapshot.snapshotBytes;
      samples.add({
        'elapsedUs': watch.elapsedMicroseconds,
        'pinnedUs': snapshot.readTransactionUs,
        'snapshotBytes': snapshot.snapshotBytes,
        'zipBytes': snapshot.bytes.length,
      });
    }
    if (Directory.fromUri(workspace.uri.resolve('.staging/'))
        .listSync()
        .isNotEmpty) {
      throw StateError('Unexpected retained snapshot');
    }
    stdout.writeln(
      jsonEncode({
        'mode': 'exchange',
        'documents': documents,
        'samples': samples,
        'processPeakRssBytes': ProcessInfo.maxRss,
        'peakStageBytes': peakStage,
        'retainedStageBytes': 0,
      }),
    );
  } finally {
    sampler?.cancel();
    store.close();
  }
}
