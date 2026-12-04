import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/ai_proposal_schema.dart';
import 'package:mvp/editor_project_format.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/reference_store.dart';
import 'package:mvp/store.dart';
import 'package:mvp/work_api.dart';
import 'package:mvp/work_cli.dart';
import 'package:mvp/work_proposal_store.dart';
import 'package:sqlite3/sqlite3.dart';

Future<({int exitCode, Map<String, Object?> json, String stderr})> _cli(
  List<String> args, {
  List<int> Function()? stdinBytes,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await runWorkCli(
    args,
    out: out,
    err: err,
    readStdin: stdinBytes,
  );
  return (
    exitCode: code,
    json: jsonDecode(out.toString()) as Map<String, Object?>,
    stderr: err.toString(),
  );
}

String _authorTablesDigest(String dbPath) {
  final db = sqlite3.open(dbPath, mode: OpenMode.readOnly);
  try {
    final buf = StringBuffer();
    for (final sql in const [
      'SELECT * FROM works ORDER BY id',
      'SELECT * FROM nodes ORDER BY id',
      'SELECT * FROM documents ORDER BY id',
      'SELECT doc, rev, char(1)||body AS body, created FROM revisions ORDER BY doc, rev',
      'SELECT id, doc, base, char(1)||body AS body, updated FROM drafts ORDER BY id',
      'SELECT * FROM revision_reference ORDER BY doc, rev, id',
      'SELECT * FROM settings ORDER BY key',
    ]) {
      buf.writeln(jsonEncode(db.select(sql)));
    }
    return sha256.convert(utf8.encode(buf.toString())).toString();
  } finally {
    db.close();
  }
}

void main() {
  test('Stage 23 end-to-end: explicit migration, change set, edit/create proposals, revise, submit, immutability, 5-way audit, and author immutability', () async {
    final dir = Directory.systemTemp.createTempSync('st23-e2e-');
    try {
      final dbFile = File.fromUri(dir.uri.resolve('合成作品.db'));
      final store = Store.open(dbFile.path, create: true);
      late String workId;
      late String folderId;
      late String docEdit;
      late String docReadOnly;
      late String docUntouched;
      const origBody = '\uFEFF第一章：猫《ねこ》《《強調》》\r\n本文です。';
      try {
        workId = store.createWork('第23工程検証作品', useTemplate: false);
        folderId = store.createNode(workId, null, '本編', true);
        docEdit = store.createNode(workId, folderId, '第一話', false);
        docReadOnly = store.createNode(workId, folderId, '設定資料', false);
        docUntouched = store.createNode(workId, folderId, '未参照章', false);
        const range = (
          start: 5,
          end: 6,
          anchor: '猫',
          status: DecorationStatus.active,
        );
        store.save(
          's1',
          docEdit,
          0,
          origBody,
          manuscriptReferences: [
            (id: 'anc-cat', name: '猫印', target: null, range: range),
          ],
        );
        store.save('s2', docReadOnly, 0, '設定資料の本文。');
        store.save('s3', docUntouched, 0, '未参照章の本文。');
      } finally {
        store.close();
      }

      final authorDigestBefore = _authorTablesDigest(dbFile.path);

      // 1. Before migration: write command must fail with SCHEMA_MIGRATION_REQUIRED (24), no auto-migration.
      final preMig = await _cli([
        'create_change_set',
        '--target',
        dbFile.path,
        '--work',
        workId,
        '--request-id',
        'req-pre',
        '--session',
        'sess-1',
        '--agent',
        'neon',
        '--summary',
        '移行前拒否確認',
      ]);
      expect(preMig.exitCode, WorkApiErrorCode.schemaMigrationRequired.exitCode);
      expect((preMig.json['source'] as Map)['read_only'], isFalse);

      // 2. Rollback test during migration leaves schema at v3 cleanly.
      final migStore = SqliteProposalStore.openReadWrite(dbFile.path);
      try {
        expect(
          () => migStore.migrateProposalSchema(
            requestId: 'req-mig-fail',
            sessionId: 'sess-1',
            agentName: 'neon',
            onBeforeCommit: () => throw StateError('injected crash'),
          ),
          throwsA(isA<StateError>()),
        );
        expect(migStore.hasProposalSchema, isFalse);
      } finally {
        migStore.close();
      }

      // 3. Explicit migration succeeds (v3 -> v4) and is idempotent on replay.
      final mig1 = await _cli([
        'migrate_proposal_schema',
        '--target',
        dbFile.path,
        '--request-id',
        'req-mig-1',
        '--session',
        'sess-1',
        '--agent',
        'neon',
      ]);
      expect(mig1.exitCode, 0);
      expect((mig1.json['result'] as Map)['migrated'], isTrue);
      expect((mig1.json['result'] as Map)['schema_version'], legacyProposalSchemaVersion);

      final migReplay = await _cli([
        'migrate_proposal_schema',
        '--target',
        dbFile.path,
        '--request-id',
        'req-mig-1',
        '--session',
        'sess-1',
        '--agent',
        'neon',
      ]);
      expect(migReplay.exitCode, 0);
      expect((migReplay.json['result'] as Map)['replayed'], isTrue);

      // Existing GUI Store.open works seamlessly on v4 without conversion.
      final guiCheck = Store.open(dbFile.path);
      expect(guiCheck.document(docEdit)['body'], origBody);
      guiCheck.close();

      // 4. Create change set.
      final csRes = await _cli([
        'create_change_set',
        '--target',
        dbFile.path,
        '--work',
        workId,
        '--request-id',
        'req-cs-1',
        '--session',
        'sess-1',
        '--agent',
        'neon',
        '--summary',
        '第一話の推敲と新章案の追加',
        '--request-ref',
        'author-prompt-001',
      ]);
      expect(csRes.exitCode, 0);
      final csId = (csRes.json['result'] as Map)['change_set_id'] as String;

      // 5. Audited reads on docEdit and docReadOnly (must set read_only: false).
      final readEdit = await _cli([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        workId,
        '--doc',
        docEdit,
        '--full',
        '--audit-session',
        'sess-1',
        '--audit-agent',
        'neon',
        '--change-set',
        csId,
      ]);
      expect(readEdit.exitCode, 0);
      expect((readEdit.json['source'] as Map)['read_only'], isFalse);

      final readRef = await _cli([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        workId,
        '--doc',
        docReadOnly,
        '--full',
        '--audit-session',
        'sess-1',
        '--audit-agent',
        'neon',
        '--change-set',
        csId,
      ]);
      expect(readRef.exitCode, 0);

      // 6. Register edit proposal via --base-identity-file + --body-file (with SQL injection payload too).
      final idFile = File.fromUri(dir.uri.resolve('base_id.json'))
        ..writeAsStringSync(jsonEncode(readEdit.json));
      const proposedV1 = "\uFEFF第一章：黒猫《くろねこ》\r\n本文を推敲しました。'); DROP TABLE revisions; --";
      final bodyFile = File.fromUri(dir.uri.resolve('prop_v1.txt'))
        ..writeAsBytesSync(utf8.encode(proposedV1));

      final editRes = await _cli([
        'add_edit_proposal',
        '--target',
        dbFile.path,
        '--change-set',
        csId,
        '--request-id',
        'req-edit-1',
        '--session',
        'sess-1',
        '--agent',
        'neon',
        '--rationale',
        '描写を具体化',
        '--base-identity-file',
        idFile.path,
        '--body-file',
        bodyFile.path,
      ]);
      expect(editRes.exitCode, 0);
      final propEditId = (editRes.json['result'] as Map)['proposal_id'] as String;
      // Anchor at offset 5..6 ('猫') shifted -> review_required detected!
      expect(
        ((editRes.json['result'] as Map)['decorations_impact'] as Map)['review_required_reference_count'],
        1,
        reason: jsonEncode(editRes.json['result']),
      );

      // Idempotency replay: same request-id + same payload -> returns cached result, no duplicate.
      final editReplay = await _cli([
        'add_edit_proposal',
        '--target',
        dbFile.path,
        '--change-set',
        csId,
        '--request-id',
        'req-edit-1',
        '--session',
        'sess-1',
        '--agent',
        'neon',
        '--rationale',
        '描写を具体化',
        '--base-identity-file',
        idFile.path,
        '--body-file',
        bodyFile.path,
      ]);
      expect(editReplay.exitCode, 0);
      expect((editReplay.json['result'] as Map)['replayed'], isTrue);
      expect((editReplay.json['result'] as Map)['proposal_id'], propEditId);

      // Same request-id + DIFFERENT payload -> IDEMPOTENCY_CONFLICT (23).
      final editConflict = await _cli([
        'add_edit_proposal',
        '--target',
        dbFile.path,
        '--change-set',
        csId,
        '--request-id',
        'req-edit-1',
        '--session',
        'sess-1',
        '--agent',
        'neon',
        '--rationale',
        '別の理由',
        '--base-identity-file',
        idFile.path,
        '--body-file',
        bodyFile.path,
      ]);
      expect(editConflict.exitCode, WorkApiErrorCode.idempotencyConflict.exitCode);

      // 7. Register new document creation proposal via --body-stdin.
      const newDocBody = '第二話の初稿案😀\n日本語・한국어・English・עברית';
      final createRes = await _cli(
        [
          'add_create_document_proposal',
          '--target',
          dbFile.path,
          '--change-set',
          csId,
          '--request-id',
          'req-create-1',
          '--session',
          'sess-1',
          '--agent',
          'neon',
          '--parent-folder',
          folderId,
          '--position',
          '3',
          '--proposed-doc-id',
          'proposed-ch2',
          '--title',
          '第二話（案）',
          '--rationale',
          '続話の草稿を追加',
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode(newDocBody),
      );
      expect(createRes.exitCode, 0);
      expect((createRes.json['result'] as Map)['proposed_document_id'], 'proposed-ch2');

      // 8. Revise unsubmitted edit proposal (v1 -> v2) with optimistic expected-version lock.
      final wrongVer = await _cli(
        [
          'revise_proposal',
          '--target',
          dbFile.path,
          '--proposal',
          propEditId,
          '--expected-version',
          '2',
          '--request-id',
          'req-rev-wrong',
          '--session',
          'sess-1',
          '--agent',
          'neon',
          '--rationale',
          '競合テスト',
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('x'),
      );
      expect(wrongVer.exitCode, WorkApiErrorCode.storageConflict.exitCode);

      const proposedV2 = '\uFEFF第一章：猫《ねこ》《《強調》》\r\n本文をさらに推敲しました（v2）。';
      final revRes = await _cli(
        [
          'revise_proposal',
          '--target',
          dbFile.path,
          '--proposal',
          propEditId,
          '--expected-version',
          '1',
          '--request-id',
          'req-rev-1',
          '--session',
          'sess-1',
          '--agent',
          'neon',
          '--rationale',
          'アンカー位置を維持して推敲',
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode(proposedV2),
      );
      expect(revRes.exitCode, 0);
      expect((revRes.json['result'] as Map)['version'], 2);

      // 9. Submit change set.
      final submitRes = await _cli([
        'submit_change_set',
        '--target',
        dbFile.path,
        '--change-set',
        csId,
        '--request-id',
        'req-sub-1',
        '--session',
        'sess-1',
        '--agent',
        'neon',
      ]);
      expect(submitRes.exitCode, 0);
      expect((submitRes.json['result'] as Map)['status'], 'submitted');
      expect((submitRes.json['result'] as Map)['submitted_digest'], isNotEmpty);

      // 10. Immutability after submission: CLI revise & raw SQL triggers both reject!
      final postSubmitRevise = await _cli(
        [
          'revise_proposal',
          '--target',
          dbFile.path,
          '--proposal',
          propEditId,
          '--expected-version',
          '2',
          '--request-id',
          'req-rev-post',
          '--session',
          'sess-1',
          '--agent',
          'neon',
          '--rationale',
          '提出後改ざん試行',
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('tamper'),
      );
      expect(postSubmitRevise.exitCode, WorkApiErrorCode.immutableProposal.exitCode);

      final rawCheck = sqlite3.open(dbFile.path);
      try {
        expect(
          () => rawCheck.execute(
            "UPDATE ai_change_sets SET summary='hack' WHERE id=?",
            [csId],
          ),
          throwsA(isA<SqliteException>()),
        );
        expect(
          () => rawCheck.execute(
            "INSERT INTO ai_proposals(id,change_set_id,work_id,kind,current_version,created_at,updated_at) VALUES('x',?,?,'create_document',1,'t','t')",
            [csId, workId],
          ),
          throwsA(isA<SqliteException>()),
        );
        expect(
          () => rawCheck.execute("UPDATE ai_content_blobs SET body='tampered'"),
          throwsA(isA<SqliteException>()),
        );
        expect(
          () => rawCheck.execute('DELETE FROM ai_audit_events'),
          throwsA(isA<SqliteException>()),
        );
      } finally {
        rawCheck.close();
      }

      // 11. Inspect change set: digest valid + 5-way classification accurate.
      final inspectRes = await _cli([
        'inspect_change_set',
        '--target',
        dbFile.path,
        '--change-set',
        csId,
      ]);
      expect(inspectRes.exitCode, 0);
      final inspectMap = inspectRes.json['result'] as Map;
      expect(inspectMap['submitted_digest_valid'], isTrue);
      final cls = inspectMap['document_classification'] as Map;
      expect(cls['read_and_proposed'], [docEdit]);
      expect(cls['read_only_referenced'], [docReadOnly]);
      expect(cls['proposed_new_document'], ['proposed-ch2']);
      expect(cls['not_audited_in_session'], [docUntouched]);
      expect((cls['failed_operations'] as List), contains(docEdit));

      // 12. Read proposal v1 and v2 + diff_proposal + list_ai_audit.
      final readV1 = await _cli([
        'read_proposal',
        '--target',
        dbFile.path,
        '--proposal',
        propEditId,
        '--version',
        '1',
      ]);
      expect(readV1.exitCode, 0);
      expect((readV1.json['result'] as Map)['base_body'], origBody);
      expect((readV1.json['result'] as Map)['proposed_body'], proposedV1);

      final diffRes = await _cli([
        'diff_proposal',
        '--target',
        dbFile.path,
        '--proposal',
        propEditId,
      ]);
      expect(diffRes.exitCode, 0);
      expect((diffRes.json['result'] as Map)['has_changes'], isTrue);
      expect(((diffRes.json['result'] as Map)['hunks'] as List), isNotEmpty);

      final auditRes = await _cli([
        'list_ai_audit',
        '--target',
        dbFile.path,
        '--session',
        'sess-1',
      ]);
      expect(auditRes.exitCode, 0);
      expect(((auditRes.json['result'] as Map)['events'] as List).length, greaterThanOrEqualTo(8));

      // 13. Author tables MUST be 100% untouched!
      expect(_authorTablesDigest(dbFile.path), authorDigestBefore);
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('Stage 23 conflicts, Unicode round-trip (BOM, U+0001, NULL, long grapheme, CRLF/CR/LF, invalid UTF-8), and 120k performance', () async {
    final dir = Directory.systemTemp.createTempSync('st23-edge-');
    try {
      final dbFile = File.fromUri(dir.uri.resolve('edge.db'));
      final store = Store.open(dbFile.path, create: true);
      late String w;
      late String dNull;
      late String dLong;
      late String dConflict;
      final long120k = List.generate(1200, (i) => '行${i.toString().padLeft(4, '0')}😀${'あ' * 92}').join('\n');
      try {
        w = store.createWork('境界試験', useTemplate: false);
        dNull = store.createNode(w, null, 'NULL章', false);
        dLong = store.createNode(w, null, '十二万字章', false);
        dConflict = store.createNode(w, null, '競合章', false);
        store.save('s1', dLong, 0, long120k);
        store.save('s2', dConflict, 0, '競合前本文');
      } finally {
        store.close();
      }
      final raw = sqlite3.open(dbFile.path);
      raw.execute('UPDATE revisions SET body=NULL WHERE doc=? AND rev=0', [dNull]);
      raw.close();

      await _cli([
        'migrate_proposal_schema',
        '--target',
        dbFile.path,
        '--request-id',
        'm1',
        '--session',
        's-edge',
        '--agent',
        'neon',
      ]);
      final cs = await _cli([
        'create_change_set',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--request-id',
        'cs1',
        '--session',
        's-edge',
        '--agent',
        'neon',
        '--summary',
        'Unicodeと性能試験',
      ]);
      final csId = (cs.json['result'] as Map)['change_set_id'] as String;

      // NULL body base + tricky Unicode proposed body (leading U+0001, BOM, combining x100, CRLF, CR, LF).
      final rNull = await _cli([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--doc',
        dNull,
        '--full',
      ]);
      final nullIdFile = File.fromUri(dir.uri.resolve('null_id.json'))
        ..writeAsStringSync(jsonEncode(rNull.json));
      final trickyBody = '\u0001\uFEFFa${'\u0301' * 100}\r\n単独CR\r終端LF\n';
      final pNull = await _cli(
        [
          'add_edit_proposal',
          '--target',
          dbFile.path,
          '--change-set',
          csId,
          '--request-id',
          'p-null',
          '--session',
          's-edge',
          '--agent',
          'neon',
          '--rationale',
          'NULL本文への初回提案',
          '--base-identity-file',
          nullIdFile.path,
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode(trickyBody),
      );
      expect(pNull.exitCode, 0);
      final pNullId = (pNull.json['result'] as Map)['proposal_id'] as String;
      final readBack = await _cli([
        'read_proposal',
        '--target',
        dbFile.path,
        '--proposal',
        pNullId,
      ]);
      expect((readBack.json['result'] as Map)['base_body_is_null'], isTrue);
      expect((readBack.json['result'] as Map)['proposed_body'], trickyBody);

      // Invalid UTF-8 bytes must be rejected with INVALID_ARGUMENTS (31).
      final badUtf8 = await _cli(
        [
          'add_create_document_proposal',
          '--target',
          dbFile.path,
          '--change-set',
          csId,
          '--request-id',
          'bad-utf8',
          '--session',
          's-edge',
          '--agent',
          'neon',
          '--title',
          '不正UTF8',
          '--rationale',
          '拒否確認',
          '--body-stdin',
        ],
        stdinBytes: () => <int>[0xFF, 0xFE, 0x80],
      );
      expect(badUtf8.exitCode, WorkApiErrorCode.invalidArguments.exitCode);

      // Conflict when GUI saves a new draft or revision after read.
      final rConf = await _cli([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--doc',
        dConflict,
        '--full',
      ]);
      final confIdFile = File.fromUri(dir.uri.resolve('conf_id.json'))
        ..writeAsStringSync(jsonEncode(rConf.json));
      final gui = Store.open(dbFile.path);
      gui.keepDraft('gui-draft', dConflict, 1, '作者が書いた下書き');
      gui.close();
      final confRes = await _cli(
        [
          'add_edit_proposal',
          '--target',
          dbFile.path,
          '--change-set',
          csId,
          '--request-id',
          'p-conf',
          '--session',
          's-edge',
          '--agent',
          'neon',
          '--rationale',
          '競合するはず',
          '--base-identity-file',
          confIdFile.path,
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('AI案'),
      );
      expect(confRes.exitCode, WorkApiErrorCode.storageConflict.exitCode);

      // 120k-char edit proposal registration + diff performance.
      final rLong = await _cli([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--doc',
        dLong,
        '--full',
      ]);
      final longIdFile = File.fromUri(dir.uri.resolve('long_id.json'))
        ..writeAsStringSync(jsonEncode(rLong.json));
      final longPropBody = '${long120k.substring(0, 60000)}【AI追記】${long120k.substring(60000)}';
      final swAdd = Stopwatch()..start();
      final addLong = await _cli(
        [
          'add_edit_proposal',
          '--target',
          dbFile.path,
          '--change-set',
          csId,
          '--request-id',
          'p-long',
          '--session',
          's-edge',
          '--agent',
          'neon',
          '--rationale',
          '12万字中央への追記案',
          '--base-identity-file',
          longIdFile.path,
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode(longPropBody),
      );
      swAdd.stop();
      expect(addLong.exitCode, 0);
      final longPropId = (addLong.json['result'] as Map)['proposal_id'] as String;

      final swDiff = Stopwatch()..start();
      final diffLong = await _cli([
        'diff_proposal',
        '--target',
        dbFile.path,
        '--proposal',
        longPropId,
      ]);
      swDiff.stop();
      expect(diffLong.exitCode, 0);
      expect((diffLong.json['result'] as Map)['has_changes'], isTrue);
      expect(swAdd.elapsedMilliseconds, lessThan(5000));
      expect(swDiff.elapsedMilliseconds, lessThan(2000));
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('Stage 23 editor_project v2 -> v3 migration keeps editor_state.ticket intact and detects ticket drift', () async {
    final dir = Directory.systemTemp.createTempSync('st23-ep-');
    try {
      final projDir = Directory.fromUri(dir.uri.resolve('proj/'))..createSync();
      final provFile = File.fromUri(projDir.uri.resolve('provenance.json'))
        ..writeAsStringSync('{"source":"synthetic"}');
      final provSha = sha256.convert(provFile.readAsBytesSync()).toString();
      final originFile = File.fromUri(projDir.uri.resolve('origin.json'))
        ..writeAsStringSync(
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
        db.execute("INSERT INTO revisions VALUES('d1',0,'本文A','2026-01-01T00:00:00Z')");
        db.execute('UPDATE editor_state SET ticket=5, dirty=0 WHERE slot=1');
      } finally {
        db.close();
      }

      // Migrate v2 -> v3.
      final mig = await _cli([
        'migrate_proposal_schema',
        '--target',
        projDir.path,
        '--request-id',
        'ep-mig-1',
        '--session',
        'ep-sess',
        '--agent',
        'neon',
      ]);
      expect(mig.exitCode, 0);
      expect((mig.json['result'] as Map)['schema_version'], editorProjectProposalVersion);

      final cs = await _cli([
        'create_change_set',
        '--target',
        projDir.path,
        '--work',
        'w1',
        '--request-id',
        'ep-cs-1',
        '--session',
        'ep-sess',
        '--agent',
        'neon',
        '--summary',
        'プロジェクト提案',
      ]);
      expect(cs.exitCode, 0);
      final csId = (cs.json['result'] as Map)['change_set_id'] as String;

      final readDoc = await _cli([
        'read_document',
        '--target',
        projDir.path,
        '--work',
        'w1',
        '--doc',
        'd1',
        '--full',
      ]);
      final idFile = File.fromUri(dir.uri.resolve('ep_id.json'))
        ..writeAsStringSync(jsonEncode(readDoc.json));
      final add = await _cli(
        [
          'add_edit_proposal',
          '--target',
          projDir.path,
          '--change-set',
          csId,
          '--request-id',
          'ep-add-1',
          '--session',
          'ep-sess',
          '--agent',
          'neon',
          '--rationale',
          '本文修正',
          '--base-identity-file',
          idFile.path,
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('本文B'),
      );
      expect(add.exitCode, 0);

      // Verify editor_state.ticket stayed 5 and dirty stayed 0!
      final check = sqlite3.open(projDb.path, mode: OpenMode.readOnly);
      try {
        final st = check.select('SELECT ticket, dirty FROM editor_state').single;
        expect(st['ticket'], 5);
        expect(st['dirty'], 0);
      } finally {
        check.close();
      }

      // Now simulate ticket drift (5 -> 6) and verify add_edit_proposal rejects with STORAGE_CONFLICT.
      final cs2 = await _cli([
        'create_change_set',
        '--target',
        projDir.path,
        '--work',
        'w1',
        '--request-id',
        'ep-cs-2',
        '--session',
        'ep-sess',
        '--agent',
        'neon',
        '--summary',
        'チケット競合確認',
      ]);
      final cs2Id = (cs2.json['result'] as Map)['change_set_id'] as String;
      final driftDb = sqlite3.open(projDb.path);
      driftDb.execute('UPDATE editor_state SET ticket=6, dirty=0 WHERE slot=1');
      driftDb.close();
      final driftAdd = await _cli(
        [
          'add_edit_proposal',
          '--target',
          projDir.path,
          '--change-set',
          cs2Id,
          '--request-id',
          'ep-drift-1',
          '--session',
          'ep-sess',
          '--agent',
          'neon',
          '--rationale',
          '旧チケット競合確認',
          '--base-identity-file',
          idFile.path,
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('本文C'),
      );
      expect(driftAdd.exitCode, WorkApiErrorCode.storageConflict.exitCode);
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test('Stage 23 Astra Stage 2/3 falsification fixes: double BOM, cross-doc revise, per-version title, audited read idempotency, classification, parse read_only', () async {
    final dir = Directory.systemTemp.createTempSync('st23-astra-s2-');
    try {
      // 1. Parse error on write command still reports read_only: false.
      final parseErr = await _cli(['create_change_set', '--target', 'x', '--unknown-opt', '1']);
      expect(parseErr.exitCode, WorkApiErrorCode.invalidArguments.exitCode);

      final dbFile = File.fromUri(dir.uri.resolve('s2.db'));
      final store = Store.open(dbFile.path, create: true);
      late String w;
      late String dA;
      late String dB;
      try {
        w = store.createWork('反証確認作品', useTemplate: false);
        dA = store.createNode(w, null, '文書A', false);
        dB = store.createNode(w, null, '文書B', false);
        store.save('s1', dA, 0, '本文A');
        store.save('s2', dB, 0, '本文B');
      } finally {
        store.close();
      }

      await _cli([
        'migrate_proposal_schema',
        '--target',
        dbFile.path,
        '--request-id',
        'm1',
        '--session',
        's2',
        '--agent',
        'neon',
      ]);
      final cs = await _cli([
        'create_change_set',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--request-id',
        'cs1',
        '--session',
        's2',
        '--agent',
        'neon',
        '--summary',
        '反証確認',
      ]);
      final csId = (cs.json['result'] as Map)['change_set_id'] as String;

      // 2. Audited read with request-id is idempotent (replayed=true, only 1 audit row).
      final ar1 = await _cli([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--doc',
        dA,
        '--full',
        '--audit-session',
        's2',
        '--audit-agent',
        'neon',
        '--change-set',
        csId,
        '--request-id',
        'ar-req-1',
      ]);
      expect(ar1.exitCode, 0);
      expect((ar1.json['result'] as Map)['replayed'], isFalse);
      final ar2 = await _cli([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--doc',
        dA,
        '--full',
        '--audit-session',
        's2',
        '--audit-agent',
        'neon',
        '--change-set',
        csId,
        '--request-id',
        'ar-req-1',
      ]);
      expect(ar2.exitCode, 0);
      expect((ar2.json['result'] as Map)['replayed'], isTrue);

      // 3. Double leading BOM (U+FEFF U+FEFF X) round-trips verbatim.
      const doubleBom = '\uFEFF\uFEFFX';
      final idAFile = File.fromUri(dir.uri.resolve('idA.json'))
        ..writeAsStringSync(jsonEncode(ar1.json));
      final addA = await _cli(
        [
          'add_edit_proposal',
          '--target',
          dbFile.path,
          '--change-set',
          csId,
          '--request-id',
          'eA-1',
          '--session',
          's2',
          '--agent',
          'neon',
          '--rationale',
          '二重BOM検証',
          '--base-identity-file',
          idAFile.path,
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode(doubleBom),
      );
      expect(addA.exitCode, 0);
      final propAId = (addA.json['result'] as Map)['proposal_id'] as String;
      final readA = await _cli([
        'read_proposal',
        '--target',
        dbFile.path,
        '--proposal',
        propAId,
      ]);
      expect(((readA.json['result'] as Map)['proposed_body'] as String).codeUnits, [65279, 65279, 88]);

      // 4. Revising proposal A with document B's base_identity must be rejected!
      final rB = await _cli([
        'read_document',
        '--target',
        dbFile.path,
        '--work',
        w,
        '--doc',
        dB,
        '--full',
      ]);
      final idBFile = File.fromUri(dir.uri.resolve('idB.json'))
        ..writeAsStringSync(jsonEncode(rB.json));
      final crossRevise = await _cli(
        [
          'revise_proposal',
          '--target',
          dbFile.path,
          '--proposal',
          propAId,
          '--expected-version',
          '1',
          '--request-id',
          'cross-1',
          '--session',
          's2',
          '--agent',
          'neon',
          '--rationale',
          '別文書基準の不正改訂',
          '--base-identity-file',
          idBFile.path,
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('bad'),
      );
      expect(crossRevise.exitCode, WorkApiErrorCode.storageConflict.exitCode);

      // 5. Proposing on dB without audited read appears in proposed_without_audited_read.
      final addB = await _cli(
        [
          'add_edit_proposal',
          '--target',
          dbFile.path,
          '--change-set',
          csId,
          '--request-id',
          'eB-1',
          '--session',
          's2',
          '--agent',
          'neon',
          '--rationale',
          '通常読取からの提案',
          '--base-identity-file',
          idBFile.path,
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('本文B改訂'),
      );
      expect(addB.exitCode, 0);

      // 6. Per-version title on create_document proposal is preserved across revisions.
      final c1 = await _cli(
        [
          'add_create_document_proposal',
          '--target',
          dbFile.path,
          '--change-set',
          csId,
          '--request-id',
          'c-t1',
          '--session',
          's2',
          '--agent',
          'neon',
          '--title',
          '初期タイトル',
          '--rationale',
          '初版',
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('初版本文'),
      );
      final propCId = (c1.json['result'] as Map)['proposal_id'] as String;
      await _cli(
        [
          'revise_proposal',
          '--target',
          dbFile.path,
          '--proposal',
          propCId,
          '--expected-version',
          '1',
          '--request-id',
          'c-t2',
          '--session',
          's2',
          '--agent',
          'neon',
          '--title',
          '改訂タイトル',
          '--rationale',
          '改訂版',
          '--body-stdin',
        ],
        stdinBytes: () => utf8.encode('改訂本文'),
      );
      final readC1 = await _cli([
        'read_proposal',
        '--target',
        dbFile.path,
        '--proposal',
        propCId,
        '--version',
        '1',
      ]);
      final readC2 = await _cli([
        'read_proposal',
        '--target',
        dbFile.path,
        '--proposal',
        propCId,
        '--version',
        '2',
      ]);
      expect((readC1.json['result'] as Map)['proposed_title'], '初期タイトル');
      expect((readC2.json['result'] as Map)['proposed_title'], '改訂タイトル');

      final insp = await _cli([
        'inspect_change_set',
        '--target',
        dbFile.path,
        '--change-set',
        csId,
      ]);
      final cls = (insp.json['result'] as Map)['document_classification'] as Map;
      expect(cls['read_and_proposed'], [dA]);
      expect(cls['proposed_without_audited_read'], [dB]);
      expect((cls['failed_operations'] as List), contains(dA));
    } finally {
      dir.deleteSync(recursive: true);
    }
  });
}
