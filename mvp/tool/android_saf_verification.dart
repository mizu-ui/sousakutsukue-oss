import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:mvp/android_saf.dart';
import 'package:mvp/exclusive_file.dart';
import 'package:mvp/library.dart';
import 'package:mvp/store.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/project_exchange_fixture.dart';
import '../test/fixtures/sqlite_audit_fixture.dart';
import 'src/sqlite_audit.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: _Verification()));
}

class _Verification extends StatefulWidget {
  const _Verification();

  @override
  State<_Verification> createState() => _VerificationState();
}

/// Separate build target. All paths and records belong to this synthetic run.
class _VerificationState extends State<_Verification> {
  late Directory root;
  late Directory sending;
  late Directory receiving;
  late Library library;
  late String project;
  String status = 'Starting';
  bool ready = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    initialize();
  }

  void record(String event, [Map<String, Object?> facts = const {}]) {
    debugPrint('STAGE8 ${jsonEncode({'event': event, ...facts})}');
    if (mounted) setState(() => status = event);
  }

  Future<void> initialize() async {
    try {
      root = await exchangeFolder(
        await getApplicationSupportDirectory(),
        const String.fromEnvironment(
          'STAGE8_FIXTURE',
          defaultValue: 'stage8-synthetic',
        ),
      ).create(recursive: true);
      final legacy = await exchangeFolder(root, 'legacy').create();
      sending = await exchangeFolder(root, 'sending').create();
      receiving = await exchangeFolder(root, 'receiving').create();
      library = await Library.start(legacy);
      if (library.store.works().isEmpty) {
        library.store.setSetting('fixture', 'stage8');
        final work = library.store.createWork(
          'SAF synthetic',
          useTemplate: false,
        );
        library.store.createNode(work, null, '本文😀', false);
      }
      final old = exchangeFile(legacy, 'old.db');
      if (!await old.exists()) {
        final stage = await legacy.createTemp('.stage8-source-');
        try {
          final staged = syntheticDatabase(stage, 'old.db', version: 2);
          if (Store.inspectLibrary(staged) != 2) {
            throw StateError('bad synthetic source');
          }
          publishFileExclusive(staged, old);
        } finally {
          await stage.delete(recursive: true);
        }
      }
      if (Store.inspectLibrary(old) != 2)
        throw StateError('source version changed');

      final existing = await rebuildUnifiedProjectCatalog(sending);
      if (existing.projects.isEmpty) {
        final seed = await seedExchange(
          await exchangeFolder(root, 'seed').create(),
          configure: useEditorDates,
        );
        final receipt = await importEditorProjectExchangeStream(
          sending,
          Stream.value(seed.archive.bytes),
        );
        project = receipt.project!.project;
      } else {
        project = existing.projects.single.project;
      }
      ready = true;
      record('ready', await state());
    } catch (error) {
      record('setup_error', {'error': '$error'});
    }
  }

  Future<Map<String, Object?>> state() async {
    final paths = library.names;
    final active = library.filename;
    final db = library.store.db;
    final received = await rebuildUnifiedProjectCatalog(receiving);
    return {
      'active': active,
      'oldSource': sha256
          .convert(await library.at('old.db').readAsBytes())
          .toString(),
      'files': paths,
      'legacyHex': sha256
          .convert(await library.at(active).readAsBytes())
          .toString(),
      'legacyRows': sha256
          .convert(
            utf8.encode(
              jsonEncode([
                db.select('SELECT * FROM works ORDER BY id'),
                db.select('SELECT * FROM revisions ORDER BY doc,rev'),
                db.select('SELECT * FROM settings ORDER BY key'),
              ]),
            ),
          )
          .toString(),
      'zip': inventorySyntheticEditorProject(sending, project).sha256,
      'received': received.projects.map((entry) => entry.project).toList(),
      'receivedContent': [
        for (final item in received.projects)
          inventorySyntheticEditorProject(receiving, item.project).sha256,
      ],
      'fixture': library.store.setting('fixture'),
    };
  }

  Future<void> attempt(
    String action,
    Future<Object?> Function() operation,
  ) async {
    setState(() => busy = true);
    try {
      final before = await state();
      try {
        final result = await operation();
        final after = await state();
        record(action, {
          'result': result ?? 'cancelled',
          'unchanged': jsonEncode(before) == jsonEncode(after),
          ...after,
        });
      } catch (error) {
        final after = await state();
        record(action, {
          'result': 'rejected',
          'error': '$error',
          'unchanged': jsonEncode(before) == jsonEncode(after),
          ...after,
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Object?> writeDb() async =>
      await AndroidSaf.write('stage8.db', library.store.export) ? 'sent' : null;

  Future<Object?> writeZip() async {
    return await AndroidSaf.write('stage8.zip', (file) async {
          final archive = await buildEditedProjectExchange(sending, project);
          await file.writeAsBytes(archive.bytes, flush: true);
        }, zip: true)
        ? 'sent'
        : null;
  }

  Future<Object?> readZip() => AndroidSaf.read((file) async {
    final receipt = await importEditorProjectExchangeStream(
      receiving,
      file.openRead(),
    );
    final baseline = inventorySyntheticEditorProject(sending, project);
    final restored = inventorySyntheticEditorProject(receiving, project);
    if (restored.sha256 != baseline.sha256)
      throw StateError('inventory mismatch');
    return receipt.status.name;
  }, zip: true);

  Future<Object?> switchOld() async {
    final candidate = library.at('old.db');
    final prior = await candidate.readAsBytes();
    await library.open('old.db');
    if (Store.inspectLibrary(candidate) != 2 ||
        sha256.convert(await candidate.readAsBytes()) !=
            sha256.convert(prior)) {
      throw StateError('source changed');
    }
    return 'converted';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('SAF synthetic verification')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(status),
        for (final (label, operation) in <(String, Future<Object?> Function())>[
          ('WRITE DB', writeDb),
          ('RESTORE DB', () => AndroidSaf.read(library.restore)),
          ('WRITE ZIP', writeZip),
          ('RESTORE ZIP', readZip),
          ('SWITCH OLD', switchOld),
        ])
          FilledButton(
            onPressed: ready && !busy ? () => attempt(label, operation) : null,
            child: Text(label),
          ),
      ],
    ),
  );
}
