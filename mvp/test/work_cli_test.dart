import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/editor_project_format.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/reference_store.dart';
import 'package:mvp/store.dart';
import 'package:mvp/work_api.dart';
import 'package:mvp/work_cli.dart';
import 'package:mvp/work_reader.dart';
import 'package:sqlite3/sqlite3.dart';

String _sha256File(File f) => sha256.convert(f.readAsBytesSync()).toString();

Future<({int exitCode, Map<String, Object?> json, String stderr})> _invoke(
  List<String> args,
) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await runWorkCli(args, out: out, err: err);
  final decoded = jsonDecode(out.toString()) as Map<String, Object?>;
  return (exitCode: code, json: decoded, stderr: err.toString());
}

void main() {
  test('CLI covers all read commands, Unicode boundaries, revisions, search cursor expiry, and immutability', () async {
    final dir = Directory.systemTemp.createTempSync('st22-cli-日本語-');
    try {
      final dbFile = File.fromUri(dir.uri.resolve('合成ライブラリ.db'));
      final store = Store.open(dbFile.path, create: true);
      late String workA;
      late String workB;
      late String deletedWork;
      late String doc1;
      late String doc2;
      late String docSameName;
      late String docInTrashFolder;
      late String docOtherWork;
      late String longDoc;

      const bodyV1 = '\uFEFF猫《ねこ》｜海原《うなばら》《《強調》》\r\n家族👨‍👩‍👧‍👦と絵文字😀。\n標的ワード発見。';
      const bodyV2 = '\uFEFF改訂版：猫《ねこ》\r\n家族👨‍👩‍👧‍👦と絵文字😀。\n標的ワード発見1。\n標的ワード発見2。';
      const draftBody = '$bodyV2\n書込み済み下書きの標的ワード発見3。';

      try {
        workA = store.createWork('合成作品A', useTemplate: false);
        workB = store.createWork('合成作品B', useTemplate: false);
        deletedWork = store.createWork('削除済み作品', useTemplate: false);
        store.trashWork(deletedWork, true);

        final folder = store.createNode(workA, null, '第一章フォルダ', true);
        final trashFolder = store.createNode(workA, null, 'ごみ箱フォルダ', true);
        doc1 = store.createNode(workA, folder, '同名章', false);
        docSameName = store.createNode(workA, folder, '同名章', false);
        doc2 = store.createNode(workA, null, '第二章', false);
        docInTrashFolder = store.createNode(workA, trashFolder, '隠れた章', false);
        longDoc = store.createNode(workA, null, '十二万字章', false);
        docOtherWork = store.createNode(workB, null, '別作品章', false);

        // Save rev 1 and rev 2 + anchor/link on doc1, plus persisted draft.
        const anchorRange = (
          start: 1,
          end: 2,
          anchor: '猫',
          status: DecorationStatus.active,
        );
        store.save(
          'k1',
          doc1,
          0,
          bodyV1,
          manuscriptReferences: [
            (id: 'anc1', name: '猫印', target: null, range: anchorRange),
          ],
        );
        store.save(
          'k2',
          doc1,
          1,
          bodyV2,
          manuscriptReferences: [
            (id: 'anc1', name: '猫印', target: null, range: anchorRange),
            (
              id: 'lnk1',
              name: null,
              target: (document: doc2, anchor: null, project: null),
              range: anchorRange,
            ),
          ],
        );
        store.keepDraft('draft-doc1', doc1, 2, draftBody);

        store.save('k3', docSameName, 0, '同名別文書の標的ワード。');
        store.save('k4', doc2, 0, '第二章の本文。標的ワードがここにも。');
        store.save('k5', docInTrashFolder, 0, 'ごみ箱フォルダ配下の標的ワード（検索に出てはならない）。');
        store.trashNode(trashFolder, true);

        // 120k-char manuscript with emoji at chunk boundaries.
        final longBody = List.generate(1200, (i) => '行${i.toString().padLeft(4, '0')}😀${'あ' * 92}').join('\n');
        store.save('k6', longDoc, 0, longBody);
        store.save('k7', docOtherWork, 0, '別作品の本文。');
      } finally {
        store.close();
      }

      // Record SHA-256 before any CLI reads (WAL checkpointed on close).
      final hashBefore = _sha256File(dbFile);

      // 1. help
      final helpRes = await _invoke(['help']);
      expect(helpRes.exitCode, 0);
      expect(helpRes.json['ok'], isTrue);
      expect(helpRes.json['api_version'], workApiVersion);

      // 2. list_works (excludes deleted work)
      final worksRes = await _invoke(['list_works', '--target', dbFile.path]);
      expect(worksRes.exitCode, 0);
      final worksList = (worksRes.json['result'] as Map)['works'] as List;
      expect(worksList.length, 2);
      final wA = worksList.firstWhere((e) => (e as Map)['work_id'] == workA) as Map;
      expect(wA['name'], '合成作品A');
      expect(wA['storage_format'], 'legacy_library');
      expect(wA['document_count'], 4); // doc1, docSameName, doc2, longDoc (excludes trashFolder child)
      expect(wA['folder_count'], 1);

      // 3. list_documents (folder path, order, trash excluded, same name distinguished by id)
      final docsRes = await _invoke([
        'list_documents',
        '--target',
        dbFile.path,
        '--work',
        workA,
      ]);
      expect(docsRes.exitCode, 0);
      final items = (docsRes.json['result'] as Map)['items'] as List;
      expect(items.any((e) => (e as Map)['id'] == docInTrashFolder), isFalse);
      final d1Item = items.firstWhere((e) => (e as Map)['id'] == doc1) as Map;
      final dSameItem = items.firstWhere((e) => (e as Map)['id'] == docSameName) as Map;
      expect(d1Item['name'], '同名章');
      expect(dSameItem['name'], '同名章');
      expect(d1Item['folder_path'], ['第一章フォルダ']);
      expect(d1Item['committed_revision'], 2);
      expect(d1Item['has_persisted_draft'], isTrue);

      // 4. read_document: latest (draft), committed, draft
      final latestRes = await _invoke([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--doc',
        doc1,
        '--full',
      ]);
      expect(latestRes.exitCode, 0);
      final latestMap = latestRes.json['result'] as Map;
      expect(latestMap['body'], draftBody);
      expect(latestMap['source_kind'], 'persisted_draft');
      expect(latestMap['save_state'], 'has_persisted_draft');
      expect(latestMap['gui_unsaved_state'], 'unknown');
      expect(latestMap['body_sha256'], sha256.convert(utf8.encode(draftBody)).toString());

      final committedRes = await _invoke([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--doc',
        doc1,
        '--source',
        'committed',
        '--full',
      ]);
      expect(committedRes.exitCode, 0);
      final committedMap = committedRes.json['result'] as Map;
      expect(committedMap['body'], bodyV2);
      expect(committedMap['source_kind'], 'committed_revision');
      expect(committedMap['save_state'], 'committed_with_persisted_draft');

      // 5. inspect_document
      final inspectRes = await _invoke([
        'inspect_document',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--doc',
        doc1,
      ]);
      expect(inspectRes.exitCode, 0);
      final inspectMap = inspectRes.json['result'] as Map;
      expect(inspectMap['revision_count'], 3); // rev 0, 1, 2
      expect(inspectMap['anchor_count'], 1);
      expect(inspectMap['link_count'], 1);
      expect(inspectMap['has_persisted_draft'], isTrue);

      // 6. Partial read with grapheme/surrogate boundary safety on ZWJ family emoji
      final zwjIndex = bodyV2.indexOf('👨');
      final midEmojiRes = await _invoke([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--doc',
        doc1,
        '--source',
        'committed',
        '--offset',
        '${zwjIndex + 1}', // middle of surrogate pair / ZWJ cluster
        '--length',
        '3',
      ]);
      expect(midEmojiRes.exitCode, 0);
      final midMap = midEmojiRes.json['result'] as Map;
      expect(midMap['range_adjusted'], isTrue);
      expect((midMap['body'] as String).startsWith('👨‍👩‍👧‍👦'), isTrue);

      // 7. Partial read loop reconstructs 120k-char document verbatim
      final fullLongRes = await _invoke([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--doc',
        longDoc,
        '--full',
      ]);
      expect(fullLongRes.exitCode, 0);
      final expectedLongBody = (fullLongRes.json['result'] as Map)['body'] as String;
      final rebuilt = StringBuffer();
      int? nextOffset = 0;
      var chunks = 0;
      while (nextOffset != null) {
        final r = await _invoke([
          'read_document',
          '--target',
          dbFile.path,
          '--work',
          workA,
          '--doc',
          longDoc,
          '--offset',
          '$nextOffset',
          '--length',
          '16384',
        ]);
        expect(r.exitCode, 0);
        final m = r.json['result'] as Map;
        rebuilt.write(m['body'] as String);
        nextOffset = m['next_offset'] as int?;
        chunks++;
      }
      expect(chunks, greaterThan(5));
      expect(rebuilt.toString(), expectedLongBody);

      // 8. search_text with pagination and re-read
      final s1 = await _invoke([
        'search_text',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--query',
        '標的ワード',
        '--limit',
        '2',
      ]);
      expect(s1.exitCode, 0);
      final hits1 = (s1.json['result'] as Map)['hits'] as List;
      expect(hits1.length, 2);
      final cursor = (s1.json['page'] as Map)['next_cursor'] as String?;
      expect(cursor, isNotNull);

      final s2 = await _invoke([
        'search_text',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--query',
        '標的ワード',
        '--limit',
        '10',
        '--cursor',
        cursor!,
      ]);
      expect(s2.exitCode, 0);
      final hits2 = (s2.json['result'] as Map)['hits'] as List;
      expect(hits2.length, 3); // 3rd hit in doc1 draft + docSameName + doc2 (trash excluded)
      expect(hits2.any((h) => (h as Map)['document_id'] == docInTrashFolder), isFalse);

      // 9. list_revisions and read_revision (past revision does not alter current)
      final revListRes = await _invoke([
        'list_revisions',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--doc',
        doc1,
      ]);
      expect(revListRes.exitCode, 0);
      final revs = (revListRes.json['result'] as Map)['revisions'] as List;
      expect(revs.length, 3);
      expect((revs.first as Map)['revision'], 2);
      expect((revs.first as Map)['is_head'], isTrue);

      final rev1Res = await _invoke([
        'read_revision',
        '--target',
        dbFile.path,
        '--work',
        workA,
        '--doc',
        doc1,
        '--revision',
        '1',
        '--full',
      ]);
      expect(rev1Res.exitCode, 0);
      final rev1Map = rev1Res.json['result'] as Map;
      expect(rev1Map['body'], bodyV1);
      expect(rev1Map['source_kind'], 'historical_revision');
      expect(rev1Map['is_head'], isFalse);

      // 10. Error classification checks
      expect(
        (await _invoke(['read_document', '--target', dbFile.path, '--work', workA, '--doc', docOtherWork])).exitCode,
        WorkApiErrorCode.documentNotInWork.exitCode,
      );
      expect(
        (await _invoke(['list_documents', '--target', dbFile.path, '--work', 'no-such-work'])).exitCode,
        WorkApiErrorCode.workNotFound.exitCode,
      );
      expect(
        (await _invoke(['read_revision', '--target', dbFile.path, '--work', workA, '--doc', doc1, '--revision', '99'])).exitCode,
        WorkApiErrorCode.revisionNotFound.exitCode,
      );
      expect(
        (await _invoke(['read_document', '--target', dbFile.path, '--work', workA, '--doc', doc1, '--offset', '999999'])).exitCode,
        WorkApiErrorCode.invalidOffset.exitCode,
      );
      expect(
        (await _invoke(['read_document', '--target', dbFile.path, '--work', workA, '--doc', doc1, '--length', '999999'])).exitCode,
        WorkApiErrorCode.limitExceeded.exitCode,
      );
      expect(
        (await _invoke(['unknown_cmd', '--target', dbFile.path])).exitCode,
        WorkApiErrorCode.invalidArguments.exitCode,
      );

      // Non-existent file must NOT be created!
      final missingPath = File.fromUri(dir.uri.resolve('存在しない.db')).path;
      final missingRes = await _invoke(['list_works', '--target', missingPath]);
      expect(missingRes.exitCode, WorkApiErrorCode.databaseUnreadable.exitCode);
      expect(File(missingPath).existsSync(), isFalse);

      // 11. Immutability: exact DB file SHA-256 and logical table snapshot unchanged.
      expect(_sha256File(dbFile), hashBefore);
      final checkDb = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
      try {
        expect(checkDb.select('SELECT COUNT(*) AS c FROM works').single['c'], 3);
        expect(checkDb.select('SELECT COUNT(*) AS c FROM revisions WHERE doc=?', [doc1]).single['c'], 3);
        expect(checkDb.select('SELECT COUNT(*) AS c FROM drafts WHERE doc=?', [doc1]).single['c'], 1);
      } finally {
        checkDb.close();
      }

      // 12. Cursor invalidation after document update & concurrent GUI-style WAL access.
      final liveStore = Store.open(dbFile.path);
      try {
        liveStore.save('k-live', doc2, 1, '第二章を更新した本文。標的ワードがここにも。');
        // Concurrent read while liveStore holds WAL connection open!
        final concRes = await _invoke([
          'read_document',
          '--target',
          dbFile.path,
          '--work',
          workA,
          '--doc',
          doc2,
          '--full',
        ]);
        expect(concRes.exitCode, 0);
        expect((concRes.json['result'] as Map)['body'], '第二章を更新した本文。標的ワードがここにも。');

        // Old search cursor must now be rejected with CURSOR_EXPIRED.
        final expiredRes = await _invoke([
          'search_text',
          '--target',
          dbFile.path,
          '--work',
          workA,
          '--query',
          '標的ワード',
          '--cursor',
          cursor,
        ]);
        expect(expiredRes.exitCode, WorkApiErrorCode.cursorExpired.exitCode);
        expect((expiredRes.json['error'] as Map)['code'], 'CURSOR_EXPIRED');

        // GUI can still save cleanly after CLI finishes.
        liveStore.save('k-after-cli', doc2, 2, 'CLI読取後のGUI保存。');
      } finally {
        liveStore.close();
      }
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('CLI enforces strict editor_project authenticity, per-tx dirty check, and format vs integrity codes', () async {
    final dir = Directory.systemTemp.createTempSync('st22-proj-');
    try {
      // Unsupported SQLite (wrong application_id) -> UNSUPPORTED_FORMAT (20).
      final alienFile = File.fromUri(dir.uri.resolve('alien.sqlite'));
      final alien = sqlite3.open(alienFile.path);
      alien.execute('CREATE TABLE t(x INT); INSERT INTO t VALUES(1);');
      alien.close();
      final alienRes = await _invoke(['list_works', '--target', alienFile.path]);
      expect(alienRes.exitCode, WorkApiErrorCode.unsupportedFormat.exitCode);

      // Valid legacy v3 schema with foreign key violation -> DATABASE_UNREADABLE (21).
      final corruptLegacy = File.fromUri(dir.uri.resolve('corrupt_legacy.db'));
      final sCorrupt = Store.open(corruptLegacy.path, create: true);
      sCorrupt.close();
      final rawCorrupt = sqlite3.open(corruptLegacy.path);
      rawCorrupt.execute('PRAGMA foreign_keys=OFF');
      rawCorrupt.execute("INSERT INTO nodes VALUES('orphan','missing-work',NULL,'孤立','document',0,0)");
      rawCorrupt.close();
      final corruptRes = await _invoke(['list_works', '--target', corruptLegacy.path]);
      expect(corruptRes.exitCode, WorkApiErrorCode.databaseUnreadable.exitCode);

      // Build authentic editor_project directory with origin.json + provenance.json + 48 triggers.
      final projDir = Directory.fromUri(dir.uri.resolve('proj-1/'))..createSync();
      final provFile = File.fromUri(projDir.uri.resolve('provenance.json'));
      provFile.writeAsStringSync('{"source":"synthetic"}');
      final provSha = sha256.convert(provFile.readAsBytesSync()).toString();
      final originFile = File.fromUri(projDir.uri.resolve('origin.json'));
      originFile.writeAsStringSync(
        jsonEncode({
          'format': 1,
          'origin': {
            'operation': '00000000-0000-4000-8000-000000000001',
            'library': '00000000-0000-4000-8000-000000000002',
            'work': 'w1',
            'project': '00000000-0000-4000-8000-000000000003',
            'sourceSha256': 'a' * 64,
            'sourceVersion': 3,
            'migrationManifestSha256': 'b' * 64,
            'originalDatabaseSha256': 'c' * 64,
          },
          'generations': [],
          'files': {
            'provenance.json': {'sha256': provSha, 'bytes': provFile.lengthSync()},
          },
        }),
      );
      final seal = sha256.convert(originFile.readAsBytesSync()).toString();
      final projDb = File.fromUri(projDir.uri.resolve('project.sqlite'));
      final db = sqlite3.open(projDb.path);
      try {
        db.execute(schema);
        db.execute(decorationSchema);
        db.execute(referenceSchema);
        db.execute('''
          CREATE TABLE migration_metadata(
            project TEXT PRIMARY KEY,
            library TEXT NOT NULL,
            work TEXT NOT NULL,
            source_sha256 TEXT NOT NULL,
            source_version INTEGER NOT NULL
          );
          CREATE TABLE project_import(id TEXT PRIMARY KEY);
        ''');
        db.execute('PRAGMA application_id=$editorProjectApplicationId');
        createEditorProjectState(db, seal);
        db.execute("INSERT INTO works VALUES('w1','プロジェクト作品',0,0)");
        db.execute(
          "INSERT INTO migration_metadata VALUES('00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000002','w1','${'a' * 64}',3)",
        );
        db.execute("INSERT INTO nodes VALUES('d1','w1',NULL,'第一章','document',0,0)");
        db.execute("INSERT INTO documents VALUES('d1',0)");
        db.execute("INSERT INTO revisions VALUES('d1',0,'プロジェクト本文','2026-01-01T00:00:00Z')");
        db.execute('UPDATE editor_state SET ticket=7, dirty=0 WHERE slot=1');
      } finally {
        db.close();
      }

      // Both directory and direct DB file targets succeed and expose project_id/origin_seal/editor_ticket.
      for (final target in [projDir.path, projDb.path]) {
        final projRes = await _invoke([
          'read_document',
          '--target',
          target,
          '--work',
          'w1',
          '--doc',
          'd1',
          '--full',
        ]);
        expect(projRes.exitCode, 0);
        final idMap = (projRes.json['result'] as Map)['identity'] as Map;
        expect(idMap['project_id'], '00000000-0000-4000-8000-000000000003');
        expect(idMap['origin_seal'], seal);
        expect(idMap['editor_ticket'], 7);
      }

      // Per-transaction dirty=1 detection on an already-open reader.
      final openReader = SqliteWorkReader.open(projDb.path);
      try {
        final writer = sqlite3.open(projDb.path);
        try {
          writer.execute('UPDATE editor_state SET dirty=1 WHERE slot=1');
        } finally {
          writer.close();
        }
        expect(
          () => openReader.readDocument('w1', 'd1', full: true),
          throwsA(
            isA<WorkApiException>().having(
              (e) => e.code,
              'code',
              WorkApiErrorCode.storageConflict,
            ),
          ),
        );
      } finally {
        openReader.close();
      }
      // Restore dirty=0, then drop a required trigger -> must reject.
      final fixDb = sqlite3.open(projDb.path);
      fixDb.execute('UPDATE editor_state SET dirty=0 WHERE slot=1');
      fixDb.execute('DROP TRIGGER editor_touch_works_insert');
      fixDb.close();
      expect(
        (await _invoke(['list_works', '--target', projDir.path])).exitCode,
        WorkApiErrorCode.databaseUnreadable.exitCode,
      );

      // Tampering with provenance.json must also reject.
      provFile.writeAsStringSync('{"source":"tampered"}');
      expect(
        (await _invoke(['list_works', '--target', projDir.path])).exitCode,
        WorkApiErrorCode.databaseUnreadable.exitCode,
      );
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('CLI handles Astra adversarial edge cases: long grapheme slices, same-timestamp cursor mutation, NULL body, arg validation order', () async {
    final dir = Directory.systemTemp.createTempSync('st22-astra-');
    try {
      // 1. Argument validation must run before opening target DB.
      final missingWork = await _invoke([
        'list_documents',
        '--target',
        '___missing___',
        '--compact',
      ]);
      expect(missingWork.exitCode, WorkApiErrorCode.invalidArguments.exitCode);

      final swallowedFlag = await _invoke([
        'search_text',
        '--target',
        '___missing___',
        '--work',
        'w1',
        '--query',
        '--compact',
      ]);
      expect(swallowedFlag.exitCode, WorkApiErrorCode.invalidArguments.exitCode);

      final emptySource = await _invoke([
        'read_document',
        '--target',
        '___missing___',
        '--work',
        'w1',
        '--doc',
        'd1',
        '--source=',
      ]);
      expect(emptySource.exitCode, WorkApiErrorCode.invalidArguments.exitCode);

      // 2. Long combining mark grapheme (a + 100 combining acute accents) must slice without overlap.
      final dbFile = File.fromUri(dir.uri.resolve('edge.db'));
      final store = Store.open(dbFile.path, create: true);
      late String w;
      late String dLongCluster;
      late String dCursor;
      late String dNull;
      final longClusterBody = 'a${'\u0301' * 100}bc';
      try {
        w = store.createWork('境界検証', useTemplate: false);
        dLongCluster = store.createNode(w, null, '結合文字章', false);
        dCursor = store.createNode(w, null, 'カーソル章', false);
        dNull = store.createNode(w, null, 'NULL本文章', false);
        store.save('c1', dLongCluster, 0, longClusterBody);
        store.save('c2', dCursor, 0, 'x x x');
        store.keepDraft('dr-fixed', dCursor, 1, 'x x x');
      } finally {
        store.close();
      }
      // Insert a genuine NULL body at rev=0 on dNull (matching legacy migration behavior).
      final raw = sqlite3.open(dbFile.path);
      raw.execute('UPDATE revisions SET body=NULL WHERE doc=? AND rev=0', [dNull]);
      raw.close();

      // Slice longClusterBody with length=1; each start must equal previous end and concat SHA-256 must match.
      final rebuilt = StringBuffer();
      int? offset = 0;
      var prevEnd = 0;
      while (offset != null) {
        final r = await _invoke([
          'read_document',
          '--target',
          dbFile.path,
          '--work',
          w,
          '--doc',
          dLongCluster,
          '--offset',
          '$offset',
          '--length',
          '1',
        ]);
        expect(r.exitCode, 0);
        final m = r.json['result'] as Map;
        expect(m['start_offset'], prevEnd);
        prevEnd = m['end_offset'] as int;
        rebuilt.write(m['body'] as String);
        offset = m['next_offset'] as int?;
      }
      expect(rebuilt.toString(), longClusterBody);
      expect(
        sha256.convert(utf8.encode(rebuilt.toString())).toString(),
        sha256.convert(utf8.encode(longClusterBody)).toString(),
      );

      // 3. Same-id, same-updated draft content mutation ('x x x' -> 'xx x') must expire cursor!
      final p1 = await _invoke([
        'search_text',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--query',
        'x',
        '--limit',
        '1',
      ]);
      expect(p1.exitCode, 0);
      final cur = (p1.json['page'] as Map)['next_cursor'] as String;
      final mut = sqlite3.open(dbFile.path);
      mut.execute("UPDATE drafts SET body='xx x' WHERE id='dr-fixed'");
      mut.close();
      final p2 = await _invoke([
        'search_text',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--query',
        'x',
        '--limit',
        '1',
        '--cursor',
        cur,
      ]);
      expect(p2.exitCode, WorkApiErrorCode.cursorExpired.exitCode);

      // 4. Explicit --query=--compact works via = syntax.
      final dashQuery = await _invoke([
        'search_text',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--query=--compact',
      ]);
      expect(dashQuery.exitCode, 0);

      // 5. NULL body vs empty string is distinguishable via body_is_null.
      final nullRead = await _invoke([
        'read_revision',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--doc',
        dNull,
        '--revision',
        '0',
        '--full',
      ]);
      expect(nullRead.exitCode, 0);
      expect((nullRead.json['result'] as Map)['body'], '');
      expect((nullRead.json['result'] as Map)['body_is_null'], isTrue);
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('CLI search performance on 450k+ UTF-16 units across 100 documents', () async {
    final dir = Directory.systemTemp.createTempSync('st22-perf-');
    try {
      final dbFile = File.fromUri(dir.uri.resolve('large450k.db'));
      final store = Store.open(dbFile.path, create: true);
      late String workId;
      try {
        workId = store.createWork('大規模検索検証作品', useTemplate: false);
        final chunk = '創作机の合成長文テスト文章。' * 300; // ~4,500 chars per doc -> 100 docs = ~450,000+ chars
        for (var i = 0; i < 100; i++) {
          final docId = store.createNode(workId, null, '第${i + 1}話', false);
          final body = i % 5 == 0 ? '${chunk}特殊語句XYZ$chunk' : chunk;
          store.save('s$i', docId, 0, body);
        }
      } finally {
        store.close();
      }

      final reader = SqliteWorkReader.open(dbFile.path);
      try {
        final sw1 = Stopwatch()..start();
        final p1 = await reader.searchText(workId, '特殊語句XYZ', limit: 10);
        sw1.stop();
        expect(p1.hits.length, 10);
        expect(p1.page.nextCursor, isNotNull);

        final sw2 = Stopwatch()..start();
        final p2 = await reader.searchText(
          workId,
          '特殊語句XYZ',
          cursor: p1.page.nextCursor,
          limit: 10,
        );
        sw2.stop();
        expect(p2.hits.length, 10);
        if (p2.page.nextCursor != null) {
          final p3 = await reader.searchText(
            workId,
            '特殊語句XYZ',
            cursor: p2.page.nextCursor,
            limit: 10,
          );
          expect(p3.hits, isEmpty);
          expect(p3.page.hasMore, isFalse);
        }
        // Should complete rapidly well within 5 seconds even in debug test VM.
        expect(sw1.elapsedMilliseconds, lessThan(5000));
        expect(sw2.elapsedMilliseconds, lessThan(5000));
      } finally {
        reader.close();
      }
    } finally {
      dir.deleteSync(recursive: true);
    }
  });
}
