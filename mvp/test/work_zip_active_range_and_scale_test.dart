import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/app_l10n.dart';
import 'package:mvp/author_review_service.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/sqlite_open.dart';
import 'package:mvp/store.dart';
import 'package:mvp/work_proposal_store.dart';
import 'package:sqlite3/sqlite3.dart';

import '../tool/project_ui_workspace.dart';
import '../tool/src/sqlite_audit.dart';
import 'fixtures/project_exchange_fixture.dart';
import 'fixtures/sqlite_audit_fixture.dart';

String _sha256Text(String? value) =>
    value == null ? 'NULL' : sha256.convert(utf8.encode(value)).toString();

Map<String, Object?> _captureProjectSnapshot(Store store) {
  final works = store.works().map((w) => Map<String, Object?>.from(w)).toList();
  final docHashes = <String, String>{};
  final nodesByWork = <String, List<Map<String, Object?>>>{};
  final refsByDoc = <String, List<Map<String, Object?>>>{};
  for (final w in works) {
    final wid = w['id'] as String;
    final nodes = store.nodes(wid);
    nodesByWork[wid] = [
      for (final n in nodes)
        {
          'id': n['id'],
          'parent': n['parent'],
          'name': n['name'],
          'kind': n['kind'],
          'position': n['position'],
        },
    ];
    for (final n in nodes) {
      if (n['kind'] == 'document') {
        final docId = n['id'] as String;
        final doc = store.document(docId);
        docHashes[docId] = _sha256Text(doc['body'] as String?);
        final refs = store.references.revision(docId, doc['rev'] as int);
        refsByDoc[docId] = [
          for (final r in refs)
            {
              'id': r.id,
              'name': r.name,
              'target_doc': r.target?.document,
              'target_anchor': r.target?.anchor,
              'start': r.range.start,
              'end': r.range.end,
              'anchor': r.range.anchor,
              'status': r.range.status.name,
            },
        ];
      }
    }
  }
  final revisionsByDoc = <String, List<Map<String, Object?>>>{};
  final draftsByDoc = <String, List<Map<String, Object?>>>{};
  final decorationsByDoc = <String, List<Map<String, Object?>>>{};
  for (final row in store.db.select(
    'SELECT doc, rev, char(1)||body AS preserved_body, created FROM revisions ORDER BY doc, rev',
  )) {
    final docId = row['doc'] as String;
    final body = (row['preserved_body'] as String?)?.substring(1);
    (revisionsByDoc[docId] ??= []).add({
      'rev': row['rev'],
      'bodySha256': _sha256Text(body),
      'created': row['created'],
    });
  }
  for (final row in store.db.select(
    'SELECT id, doc, base, char(1)||body AS preserved_body, updated FROM drafts ORDER BY doc, id',
  )) {
    final docId = row['doc'] as String;
    final body = (row['preserved_body'] as String?)?.substring(1);
    (draftsByDoc[docId] ??= []).add({
      'id': row['id'],
      'base': row['base'],
      'bodySha256': _sha256Text(body),
      'updated': row['updated'],
    });
  }
  for (final row in store.db.select(
    'SELECT doc, rev, char(1)||payload AS preserved_payload FROM revision_decoration ORDER BY doc, rev',
  )) {
    final docId = row['doc'] as String;
    final payload = (row['preserved_payload'] as String).substring(1);
    (decorationsByDoc[docId] ??= []).add({
      'rev': row['rev'],
      'payloadSha256': _sha256Text(payload),
    });
  }
  return {
    'works': [for (final w in works) {'id': w['id'], 'name': w['name']}],
    'nodes': nodesByWork,
    'docHashes': docHashes,
    'refs': refsByDoc,
    'revisions': revisionsByDoc,
    'drafts': draftsByDoc,
    'decorations': decorationsByDoc,
  };
}

String _activeProjectId(WorkspaceCatalog catalog) => catalog.projects.entries
    .firstWhere((e) => e.value.record.work == 'w1')
    .key;

String _createDocWithBody(
  Store store,
  String workId,
  String? parentId,
  String title,
  String body,
) {
  final docId = store.createNode(workId, parentId, title, false);
  if (body.isNotEmpty) {
    store.save('seed-$docId', docId, 0, body);
  }
  return docId;
}

void main() {
  test(
    'AI proposal apply transforms legacy revision_decoration marks and Work ZIP exports & re-imports cleanly',
    () async {
      final temp = Directory.systemTemp.createTempSync('iar-fix-');
      try {
        final seedDir = Directory('${temp.path}${Platform.pathSeparator}seed')
          ..createSync();
        final legacyDb = syntheticDatabase(seedDir, 'sample.db');
        changeDatabase(legacyDb, useEditorDates);

        final wsDir = Directory('${temp.path}${Platform.pathSeparator}ws1');
        final ws = ProjectUiWorkspace.open(wsDir);
        late final String projectId;
        late final String dbPath;
        late final String workId;
        late final String docId;
        late final File zipFile;

        try {
          final preview = await ws.preview(legacyDb);
          await ws.migrate(preview);
          final catalog = await ws.scan();
          projectId = _activeProjectId(catalog);
          dbPath = editorProjectDatabase(
            catalog.projects[projectId]!.root,
            projectId,
          ).path;

          final lib = await ws.openProject(projectId);
          try {
            workId = lib.store.works().first['id'] as String;
            final baseBody =
                '冒頭の「漢字」表現。\n中盤の削除対象語句と😀絵文字。\r\n末尾のルビ対象語句。';
            docId = _createDocWithBody(
              lib.store,
              workId,
              null,
              '装飾検証章',
              baseBody,
            );
            final rev1 = lib.store.document(docId)['rev'] as int;

            // Seed 3 active legacy decoration marks:
            // 1. Before edit ("漢字") -> should stay active at same offset
            // 2. Covered by edit ("削除対象語句") -> should become rangeLost
            // 3. After edit ("ルビ対象語句") -> should shift & stay active
            final s1 = baseBody.indexOf('漢字');
            final s2 = baseBody.indexOf('削除対象語句');
            final s3 = baseBody.indexOf('ルビ対象語句');
            final marks = jsonEncode([
              {
                'id': 'm-before',
                'kind': 'ruby',
                'start': s1,
                'end': s1 + 2,
                'anchor': '漢字',
                'reading': 'かんじ',
                'status': 'active',
              },
              {
                'id': 'm-deleted',
                'kind': 'emphasisDot',
                'start': s2,
                'end': s2 + 6,
                'anchor': '削除対象語句',
                'reading': null,
                'status': 'active',
              },
              {
                'id': 'm-shifted',
                'kind': 'ruby',
                'start': s3,
                'end': s3 + 6,
                'anchor': 'ルビ対象語句',
                'reading': 'るび',
                'status': 'active',
              },
            ]);
            lib.store.db.execute(
              'INSERT OR REPLACE INTO revision_decoration(doc,rev,payload) VALUES(?,?,?)',
              [docId, rev1, marks],
            );
            lib.store.db.execute(
              'UPDATE editor_state SET dirty=0 WHERE slot=1',
            );
          } finally {
            lib.close();
          }

          // Submit & apply AI proposal that modifies the middle line (shifting the 3rd mark).
          final ps = SqliteProposalStore.openReadWrite(dbPath);
          late final String proposalId;
          try {
            ps.migrateProposalSchema(
              requestId: 'mig-1',
              sessionId: 'sess-1',
              agentName: 'test-agent',
            );
            final csId = ps.createChangeSet(
              workId: workId,
              summary: 'decorations shift test',
              requestId: 'cs-1',
              sessionId: 'sess-1',
              agentName: 'test-agent',
            )['change_set_id'] as String;
            final readRes = ps.readDocumentWithAudit(
              workId: workId,
              documentId: docId,
              sessionId: 'sess-1',
              agentName: 'test-agent',
              changeSetId: csId,
              requestId: 'read-1',
            );
            final proposedBody =
                '冒頭の「漢字」表現。\n中盤を短縮。\r\n末尾のルビ対象語句。';
            proposalId = ps.addEditProposal(
              changeSetId: csId,
              baseIdentity: readRes.slice.identity,
              proposedBody: proposedBody,
              rationale: 'shorten middle',
              requestId: 'prop-1',
              sessionId: 'sess-1',
              agentName: 'test-agent',
            )['proposal_id'] as String;
            ps.submitChangeSet(
              changeSetId: csId,
              requestId: 'sub-1',
              sessionId: 'sess-1',
              agentName: 'test-agent',
            );
          } finally {
            ps.close();
          }

          final libApply = await ws.openProject(projectId);
          late final int appliedRev;
          try {
            final svc = AuthorReviewService(libApply.store);
            svc.migrateAuthorReviewSchema();
            final applied = svc.applyProposal(
              proposalId: proposalId,
              requestId: 'apply-1',
            );
            appliedRev = applied.adoptedVersion!.revision;
          } finally {
            libApply.close();
          }

          // Verify transformed marks on the new revision.
          final checkDb = openSqliteDatabase(dbPath, mode: OpenMode.readOnly);
          try {
            final row = checkDb
                .select(
                  'SELECT payload FROM revision_decoration WHERE doc=? AND rev=?',
                  [docId, appliedRev],
                )
                .single;
            final body = (checkDb
                    .select(
                      'SELECT char(1)||body AS b FROM revisions WHERE doc=? AND rev=?',
                      [docId, appliedRev],
                    )
                    .single['b'] as String)
                .substring(1);
            final list =
                (jsonDecode(row['payload'] as String) as List)
                    .cast<Map<String, dynamic>>();
            final byId = {for (final m in list) m['id'] as String: m};
            expect(byId['m-before']!['status'], 'active');
            expect(byId['m-deleted']!['status'], 'rangeLost');
            expect(byId['m-shifted']!['status'], 'active');
            final ns = byId['m-shifted']!['start'] as int;
            final ne = byId['m-shifted']!['end'] as int;
            expect(body.substring(ns, ne), 'ルビ対象語句');
          } finally {
            checkDb.close();
          }

          // Export Work ZIP -> must succeed without invalid_active_range!
          final exported = await ws.exportZip(projectId);
          zipFile = File('${temp.path}${Platform.pathSeparator}exported.zip')
            ..writeAsBytesSync(exported.bytes, flush: true);
        } finally {
          ws.close();
        }

        // Import exported ZIP into a brand-new isolated workspace.
        final ws2 = ProjectUiWorkspace.open(
          Directory('${temp.path}${Platform.pathSeparator}ws2'),
        );
        try {
          expect(await ws2.importZip(zipFile), isTrue);
          final cat2 = await ws2.scan();
          expect(cat2.projects.containsKey(projectId), isTrue);
          expect(cat2.rejected, isEmpty);
        } finally {
          ws2.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  test(
    'historical AI-applied stale revision_decoration exports safely without mutating source DB, while non-AI invalid_active_range is still strictly rejected',
    () async {
      final temp = Directory.systemTemp.createTempSync('iar-hist-');
      try {
        final seedDir = Directory('${temp.path}${Platform.pathSeparator}seed')
          ..createSync();
        final legacyDb = syntheticDatabase(seedDir, 'sample.db');
        changeDatabase(legacyDb, useEditorDates);

        final ws = ProjectUiWorkspace.open(
          Directory('${temp.path}${Platform.pathSeparator}ws1'),
        );
        try {
          final preview = await ws.preview(legacyDb);
          await ws.migrate(preview);
          final catalog = await ws.scan();
          final projectId = _activeProjectId(catalog);
          final dbPath = editorProjectDatabase(
            catalog.projects[projectId]!.root,
            projectId,
          ).path;
          late final String workId;
          late final String docId;
          late final int appliedRev;
          final lib = await ws.openProject(projectId);
          try {
            workId = lib.store.works().first['id'] as String;
            docId = _createDocWithBody(
              lib.store,
              workId,
              null,
              '履歴装飾検証章',
              '旧本文テキストです。',
            );
          } finally {
            lib.close();
          }

          final ps = SqliteProposalStore.openReadWrite(dbPath);
          late final String pid;
          try {
            ps.migrateProposalSchema(
              requestId: 'm1',
              sessionId: 's1',
              agentName: 'agent',
            );
            final csId = ps.createChangeSet(
              workId: workId,
              summary: 'historical stale deco test',
              requestId: 'cs1',
              sessionId: 's1',
              agentName: 'agent',
            )['change_set_id'] as String;
            final readRes = ps.readDocumentWithAudit(
              workId: workId,
              documentId: docId,
              sessionId: 's1',
              agentName: 'agent',
              changeSetId: csId,
              requestId: 'r1',
            );
            pid = ps.addEditProposal(
              changeSetId: csId,
              baseIdentity: readRes.slice.identity,
              proposedBody: '短い新本文。',
              rationale: 'shorten',
              requestId: 'p1',
              sessionId: 's1',
              agentName: 'agent',
            )['proposal_id'] as String;
            ps.submitChangeSet(
              changeSetId: csId,
              requestId: 'sub1',
              sessionId: 's1',
              agentName: 'agent',
            );
          } finally {
            ps.close();
          }

          final libApply = await ws.openProject(projectId);
          try {
            final svc = AuthorReviewService(libApply.store);
            svc.migrateAuthorReviewSchema();
            appliedRev = svc
                .applyProposal(proposalId: pid, requestId: 'a1')
                .adoptedVersion!
                .revision;
          } finally {
            libApply.close();
          }

          // Simulate pre-fix buggy DB state: stale active decoration on AI revision.
          final stalePayload = jsonEncode([
            {
              'id': 'stale-ai-mark',
              'kind': 'ruby',
              'start': 0,
              'end': 3,
              'anchor': '旧本文',
              'reading': 'きゅう',
              'status': 'active',
            },
          ]);
          final db = openSqliteDatabase(dbPath, mode: OpenMode.readWrite);
          try {
            db.execute(
              'INSERT OR REPLACE INTO revision_decoration(doc,rev,payload) VALUES(?,?,?)',
              [docId, appliedRev, stalePayload],
            );
            db.execute('UPDATE editor_state SET dirty=0 WHERE slot=1');
          } finally {
            db.close();
          }

          // Export must succeed AND source DB must remain completely unmodified!
          final exported = await ws.exportZip(projectId);
          final srcCheck = openSqliteDatabase(dbPath, mode: OpenMode.readOnly);
          try {
            final unchanged = srcCheck
                .select(
                  'SELECT payload FROM revision_decoration WHERE doc=? AND rev=?',
                  [docId, appliedRev],
                )
                .single['payload'];
            expect(unchanged, stalePayload);
          } finally {
            srcCheck.close();
          }

          // Import into ws2 and verify the stale mark was demoted to needsReview with all fields intact.
          final zipFile = File('${temp.path}${Platform.pathSeparator}hist.zip')
            ..writeAsBytesSync(exported.bytes, flush: true);
          final ws2 = ProjectUiWorkspace.open(
            Directory('${temp.path}${Platform.pathSeparator}ws2'),
          );
          try {
            expect(await ws2.importZip(zipFile), isTrue);
            final lib2 = await ws2.openProject(projectId);
            try {
              final row = lib2.store.db
                  .select(
                    'SELECT payload FROM revision_decoration WHERE doc=? AND rev=?',
                    [docId, appliedRev],
                  )
                  .single;
              final mark =
                  (jsonDecode(row['payload'] as String) as List).single
                      as Map<String, dynamic>;
              expect(mark['id'], 'stale-ai-mark');
              expect(mark['anchor'], '旧本文');
              expect(mark['reading'], 'きゅう');
              expect(mark['status'], 'needsReview');
            } finally {
              lib2.close();
            }
          } finally {
            ws2.close();
          }

          // Now verify NON-AI invalid_active_range is STILL strictly rejected!
          final db2 = openSqliteDatabase(dbPath, mode: OpenMode.readWrite);
          try {
            db2.execute(
              'INSERT OR REPLACE INTO revision_decoration(doc,rev,payload) VALUES(?,?,?)',
              [docId, 0, stalePayload],
            );
            db2.execute('UPDATE editor_state SET dirty=0 WHERE slot=1');
          } finally {
            db2.close();
          }
          await expectLater(
            ws.exportZip(projectId),
            throwsA(
              isA<ExchangeException>().having(
                (e) => e.code,
                'code',
                'invalid_active_range',
              ),
            ),
          );
        } finally {
          ws.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  test(
    'production-scale 300k-char and 1M-char synthetic round-trip export/import preserves exact body SHA-256, hierarchy, references, and works under 126-char Japanese Windows path',
    () async {
      final temp = Directory.systemTemp.createTempSync('scale-rt-');
      try {
        final seedDir = Directory('${temp.path}${Platform.pathSeparator}seed')
          ..createSync();
        final legacyDb = syntheticDatabase(seedDir, 'sample.db');
        changeDatabase(legacyDb, useEditorDates);

        // Build a 126+ char root with Japanese characters.
        final jpSuffix =
            '${Platform.pathSeparator}日本語フォルダ${Platform.pathSeparator}Novelwork-Eval013';
        final needed = 126 - temp.path.length - jpSuffix.length - 3;
        final pad = needed > 0 ? 'x' * needed : '';
        final deepRoot1 = Directory(
          '${temp.path}${Platform.pathSeparator}w1$pad$jpSuffix',
        );
        final deepRoot2 = Directory(
          '${temp.path}${Platform.pathSeparator}w2$pad$jpSuffix',
        );
        expect(deepRoot1.path.length, greaterThanOrEqualTo(126));

        // 1. 300k-char multi-folder, mixed-script, references, drafts, empty-doc round-trip.
        final ws1 = ProjectUiWorkspace.open(deepRoot1);
        late final String projId;
        late final Map<String, Object?> beforeSnapshot;
        late final File zip300k;
        late final String targetDocId;
        try {
          await ws1.migrate(await ws1.preview(legacyDb));
          final cat = await ws1.scan();
          projId = _activeProjectId(cat);
          final lib = await ws1.openProject(projId);
          try {
            final workId = lib.store.works().first['id'] as String;
            final storyFolder = lib.store.createNode(
              workId,
              null,
              '本編フォルダ',
              true,
            );
            final subFolder = lib.store.createNode(
              workId,
              storyFolder,
              '第一章配下',
              true,
            );
            final settingFolder = lib.store.createNode(
              workId,
              null,
              '設定資料',
              true,
            );
            // Empty doc
            lib.store.createNode(workId, settingFolder, '空のメモ', false);
            // Short mixed-script doc (Japanese, ASCII, Korean, emoji, surrogate pair, combining mark, CRLF/LF)
            final mixedBody =
                '先頭語句。ASCII text. 한국어 테스트. 😀👨‍👩‍👧‍👦 か\u3099\r\n改行後末尾。';
            final mixedDoc = _createDocWithBody(
              lib.store,
              workId,
              settingFolder,
              '多言語設定',
              mixedBody,
            );
            // Add valid active anchor on mixedDoc
            final anchorId = 'anc-mixed-1';
            lib.store.save(
              'd-mixed',
              mixedDoc,
              lib.store.document(mixedDoc)['rev'] as int,
              mixedBody,
              manuscriptReferences: [
                (
                  id: anchorId,
                  name: '多言語アンカー',
                  target: null,
                  range: (
                    start: 0,
                    end: 4,
                    anchor: '先頭語句',
                    status: DecorationStatus.active,
                  ),
                ),
              ],
            );

            // Generate ~300,000 Japanese characters across 30 chapters (~10,000 chars each).
            final unitPara = '森の奥深くで風が揺れ、静かな足音が苔の上を通り抜けていった。' * 10; // 290 chars
            final chapterBody = List.generate(35, (i) => '第$i段落：$unitPara').join('\n'); // ~10,300 chars
            for (var c = 0; c < 30; c++) {
              final d = _createDocWithBody(
                lib.store,
                workId,
                c.isEven ? storyFolder : subFolder,
                '本文_${c.toString().padLeft(2, '0')}',
                chapterBody,
              );
              if (c == 0) {
                targetDocId = d;
                // Add link referencing mixedDoc's anchor + keep a draft
                final revBefore = lib.store.document(d)['rev'] as int;
                final revAfter = lib.store.save(
                  'd-link',
                  d,
                  revBefore,
                  chapterBody,
                  manuscriptReferences: [
                    (
                      id: 'lnk-0',
                      name: null,
                      target: (document: mixedDoc, anchor: anchorId, project: null),
                      range: (
                        start: 0,
                        end: 4,
                        anchor: chapterBody.substring(0, 4),
                        status: DecorationStatus.active,
                      ),
                    ),
                  ],
                );
                lib.store.keepDraft('draft-open', d, revAfter, '$chapterBody\n未保存下書き追記');
              }
            }
            beforeSnapshot = _captureProjectSnapshot(lib.store);
          } finally {
            lib.close();
          }

          final exported = await ws1.exportZip(projId);
          zip300k = File('${temp.path}${Platform.pathSeparator}scale_300k.zip')
            ..writeAsBytesSync(exported.bytes, flush: true);
        } finally {
          ws1.close();
        }

        // Import into deepRoot2, compare full snapshot, edit+save, restart, verify!
        const postImportEdit = 'インポート後の新規編集保存テスト。😀\r\n最終行。';
        final ws2 = ProjectUiWorkspace.open(deepRoot2);
        try {
          expect(await ws2.importZip(zip300k), isTrue);
          final lib2 = await ws2.openProject(projId);
          try {
            final afterSnapshot = _captureProjectSnapshot(lib2.store);
            expect(jsonEncode(afterSnapshot), jsonEncode(beforeSnapshot));
            final cur = lib2.store.document(targetDocId);
            lib2.store.save('post-edit', targetDocId, cur['rev'] as int, postImportEdit);
          } finally {
            lib2.close();
          }
        } finally {
          ws2.close();
        }

        // Restart ws2 and verify persisted edit.
        final ws2Restart = ProjectUiWorkspace.open(deepRoot2);
        try {
          final libRestart = await ws2Restart.openProject(projId);
          try {
            expect(libRestart.store.document(targetDocId)['body'], postImportEdit);
          } finally {
            libRestart.close();
          }
        } finally {
          ws2Restart.close();
        }

        // 2. ~1,000,000-char export & re-import round-trip check under 126+ char Japanese path.
        final deepRoot1m1 = Directory(
          '${temp.path}${Platform.pathSeparator}m1$pad$jpSuffix',
        );
        final deepRoot1m2 = Directory(
          '${temp.path}${Platform.pathSeparator}m2$pad$jpSuffix',
        );
        expect(deepRoot1m1.path.length, greaterThanOrEqualTo(126));
        final ws1m = ProjectUiWorkspace.open(deepRoot1m1);
        late final String proj1m;
        late final Map<String, Object?> snap1m;
        late final File zip1m;
        try {
          await ws1m.migrate(await ws1m.preview(legacyDb));
          proj1m = _activeProjectId(await ws1m.scan());
          final lib = await ws1m.openProject(proj1m);
          try {
            final wid = lib.store.works().first['id'] as String;
            final bigBlock = '長い小説本文の合成検証用段落文字列です。' * 50; // 1,000 chars
            final chapter20k = List.generate(20, (i) => '[$i]$bigBlock').join('\n'); // ~20,100 chars
            for (var c = 0; c < 50; c++) {
              _createDocWithBody(lib.store, wid, null, '百万字章_$c', chapter20k);
            }
            snap1m = _captureProjectSnapshot(lib.store);
          } finally {
            lib.close();
          }
          final exp1m = await ws1m.exportZip(proj1m);
          zip1m = File('${temp.path}${Platform.pathSeparator}scale_1m.zip')
            ..writeAsBytesSync(exp1m.bytes, flush: true);
        } finally {
          ws1m.close();
        }

        final ws1mImp = ProjectUiWorkspace.open(deepRoot1m2);
        try {
          expect(await ws1mImp.importZip(zip1m), isTrue);
          final libImp = await ws1mImp.openProject(proj1m);
          try {
            expect(jsonEncode(_captureProjectSnapshot(libImp.store)), jsonEncode(snap1m));
          } finally {
            libImp.close();
          }
        } finally {
          ws1mImp.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'historical AI apply with duplicate word shifts ruby mark to exact original occurrence and supports clean Undo/Redo after ZIP round-trip',
    () async {
      final temp = Directory.systemTemp.createTempSync('iar-dup-undo-');
      try {
        final seedDir = Directory('${temp.path}${Platform.pathSeparator}seed')
          ..createSync();
        final legacyDb = syntheticDatabase(seedDir, 'sample.db');
        changeDatabase(legacyDb, useEditorDates);

        final ws1 = ProjectUiWorkspace.open(
          Directory('${temp.path}${Platform.pathSeparator}ws1'),
        );
        late final String projectId;
        late final String dbPath;
        late final String workId;
        late final String docId;
        late final String proposalId;
        late final String applyEventId;
        late final int appliedRev;
        late final File zipFile;
        const baseBody = '甲\n猫\n猫\n末';
        const proposedBody = '猫\n猫\n末';
        final rawLegacyMarks = jsonEncode([
          {
            'id': 'ruby-first-cat',
            'kind': 'ruby',
            'start': 2,
            'end': 3,
            'anchor': '猫',
            'reading': 'ねこ',
            'status': 'active',
          },
        ]);

        try {
          await ws1.migrate(await ws1.preview(legacyDb));
          final cat = await ws1.scan();
          projectId = _activeProjectId(cat);
          dbPath = editorProjectDatabase(
            cat.projects[projectId]!.root,
            projectId,
          ).path;

          final lib = await ws1.openProject(projectId);
          try {
            workId = lib.store.works().first['id'] as String;
            docId = _createDocWithBody(lib.store, workId, null, '重複語句章', baseBody);
            final rev1 = lib.store.document(docId)['rev'] as int;
            lib.store.db.execute(
              'INSERT OR REPLACE INTO revision_decoration(doc,rev,payload) VALUES(?,?,?)',
              [docId, rev1, rawLegacyMarks],
            );
            lib.store.db.execute('UPDATE editor_state SET dirty=0 WHERE slot=1');
          } finally {
            lib.close();
          }

          // Submit & apply AI proposal deleting "甲\n".
          final ps = SqliteProposalStore.openReadWrite(dbPath);
          try {
            ps.migrateProposalSchema(
              requestId: 'mig-dup',
              sessionId: 'sess-dup',
              agentName: 'test-agent',
            );
            final csId = ps.createChangeSet(
              workId: workId,
              summary: 'delete leading line before duplicate word',
              requestId: 'cs-dup',
              sessionId: 'sess-dup',
              agentName: 'test-agent',
            )['change_set_id'] as String;
            final readRes = ps.readDocumentWithAudit(
              workId: workId,
              documentId: docId,
              sessionId: 'sess-dup',
              agentName: 'test-agent',
              changeSetId: csId,
              requestId: 'read-dup',
            );
            proposalId = ps.addEditProposal(
              changeSetId: csId,
              baseIdentity: readRes.slice.identity,
              proposedBody: proposedBody,
              rationale: 'remove leading line',
              requestId: 'prop-dup',
              sessionId: 'sess-dup',
              agentName: 'test-agent',
            )['proposal_id'] as String;
            ps.submitChangeSet(
              changeSetId: csId,
              requestId: 'sub-dup',
              sessionId: 'sess-dup',
              agentName: 'test-agent',
            );
          } finally {
            ps.close();
          }

          final libApply = await ws1.openProject(projectId);
          try {
            final svc = AuthorReviewService(libApply.store);
            svc.migrateAuthorReviewSchema();
            final applied = svc.applyProposal(
              proposalId: proposalId,
              requestId: 'apply-dup',
            );
            applyEventId = applied.eventId;
            appliedRev = applied.adoptedVersion!.revision;
          } finally {
            libApply.close();
          }

          // Simulate pre-fix historical DB state: overwrite applied revision's
          // decoration AND after_references_json with the untransformed [2,3)
          // payload (which accidentally matches the 2nd "猫" in "猫\n猫\n末").
          const recreateNoUpdateTrigger = '''
CREATE TRIGGER author_proposal_events_no_update BEFORE UPDATE ON author_proposal_events
BEGIN
  SELECT RAISE(ABORT, 'author_proposal_events is append-only');
END;
''';
          final rawDb = openSqliteDatabase(dbPath, mode: OpenMode.readWrite);
          try {
            final evRow = rawDb
                .select(
                  'SELECT before_references_json FROM author_proposal_events WHERE id=?',
                  [applyEventId],
                )
                .single;
            rawDb.execute('DROP TRIGGER author_proposal_events_no_update');
            try {
              rawDb.execute(
                'UPDATE revision_decoration SET payload=? WHERE doc=? AND rev=?',
                [rawLegacyMarks, docId, appliedRev],
              );
              rawDb.execute(
                'UPDATE author_proposal_events SET after_references_json=? WHERE id=?',
                [evRow['before_references_json'], applyEventId],
              );
            } finally {
              rawDb.execute(recreateNoUpdateTrigger);
            }
            rawDb.execute('UPDATE editor_state SET dirty=0 WHERE slot=1');
          } finally {
            rawDb.close();
          }

          final exported = await ws1.exportZip(projectId);
          zipFile = File('${temp.path}${Platform.pathSeparator}dup_undo.zip')
            ..writeAsBytesSync(exported.bytes, flush: true);

          // Source DB must remain untouched (strictly read-only export).
          final srcCheck = openSqliteDatabase(dbPath, mode: OpenMode.readOnly);
          try {
            expect(
              srcCheck
                  .select(
                    'SELECT payload FROM revision_decoration WHERE doc=? AND rev=?',
                    [docId, appliedRev],
                  )
                  .single['payload'],
              rawLegacyMarks,
            );
          } finally {
            srcCheck.close();
          }

          // Also verify fallback when selected_hunks_json is null OR has an
          // empty selected_hunks array despite body change: active mark must
          // be demoted to needsReview rather than staying attached to 2nd "猫".
          for (final badHunksJson in <String?>[
            null,
            jsonEncode({'selected_hunks': <Object?>[]}),
          ]) {
            final rawDbNoHunks = openSqliteDatabase(
              dbPath,
              mode: OpenMode.readWrite,
            );
            try {
              rawDbNoHunks.execute(
                'DROP TRIGGER author_proposal_events_no_update',
              );
              try {
                rawDbNoHunks.execute(
                  'UPDATE author_proposal_events SET selected_hunks_json=? WHERE id=?',
                  [badHunksJson, applyEventId],
                );
              } finally {
                rawDbNoHunks.execute(recreateNoUpdateTrigger);
              }
              rawDbNoHunks.execute('UPDATE editor_state SET dirty=0 WHERE slot=1');
            } finally {
              rawDbNoHunks.close();
            }
            final exportedNoHunks = await ws1.exportZip(projectId);
            final tag = badHunksJson == null ? 'null' : 'empty';
            final zipNoHunks =
                File('${temp.path}${Platform.pathSeparator}dup_$tag.zip')
                  ..writeAsBytesSync(exportedNoHunks.bytes, flush: true);
            final wsNoHunks = ProjectUiWorkspace.open(
              Directory('${temp.path}${Platform.pathSeparator}ws_$tag'),
            );
            try {
              expect(await wsNoHunks.importZip(zipNoHunks), isTrue);
              final libNH = await wsNoHunks.openProject(projectId);
              try {
                final p = libNH.store.db
                    .select(
                      'SELECT payload FROM revision_decoration WHERE doc=? AND rev=?',
                      [docId, appliedRev],
                    )
                    .single['payload'] as String;
                final list =
                    (jsonDecode(p) as List).cast<Map<String, dynamic>>();
                expect(list.single['status'], 'needsReview');
              } finally {
                libNH.close();
              }
            } finally {
              wsNoHunks.close();
            }
          }
        } finally {
          ws1.close();
        }

        // Import the primary exported ZIP into a fresh workspace and verify:
        // 1. Ruby mark shifted accurately to [0, 1) (the 1st "猫"), NOT [2, 3).
        // 2. Undo without manual edits succeeds and restores "甲\n猫\n猫\n末" + [2, 3).
        // 3. Redo succeeds and restores "猫\n猫\n末" + [0, 1), and exports cleanly.
        // 4. Manual decoration edit STILL fails Undo with UNDO_BODY_CONFLICT.
        final ws2 = ProjectUiWorkspace.open(
          Directory('${temp.path}${Platform.pathSeparator}ws2'),
        );
        try {
          expect(await ws2.importZip(zipFile), isTrue);
          final lib2 = await ws2.openProject(projectId);
          late final String redoEventId;
          late final int redoRev;
          try {
            final importedPayload = lib2.store.db
                .select(
                  'SELECT payload FROM revision_decoration WHERE doc=? AND rev=?',
                  [docId, appliedRev],
                )
                .single['payload'] as String;
            final importedMarks =
                (jsonDecode(importedPayload) as List).cast<Map<String, dynamic>>();
            expect(importedMarks.single['status'], 'active');
            expect(importedMarks.single['start'], 0);
            expect(importedMarks.single['end'], 1);
            expect(proposedBody.substring(0, 1), '猫');

            final svc = AuthorReviewService(lib2.store);
            final undoRes = svc.undoProposal(
              proposalId: proposalId,
              requestId: 'undo-after-import',
              targetEventId: applyEventId,
            );
            expect(undoRes.adoptedVersion!.body, baseBody);
            final undoMarks = (jsonDecode(
              lib2.store.db
                  .select(
                    'SELECT payload FROM revision_decoration WHERE doc=? AND rev=?',
                    [docId, undoRes.adoptedVersion!.revision],
                  )
                  .single['payload'] as String,
            ) as List)
                .cast<Map<String, dynamic>>();
            expect(undoMarks.single['start'], 2);
            expect(undoMarks.single['end'], 3);
            expect(undoMarks.single['status'], 'active');

            final redoRes = svc.redoProposal(
              proposalId: proposalId,
              requestId: 'redo-after-import',
              targetEventId: undoRes.eventId,
            );
            redoEventId = redoRes.eventId;
            redoRev = redoRes.adoptedVersion!.revision;
            expect(redoRes.adoptedVersion!.body, proposedBody);
            final redoMarks = (jsonDecode(
              lib2.store.db
                  .select(
                    'SELECT payload FROM revision_decoration WHERE doc=? AND rev=?',
                    [docId, redoRev],
                  )
                  .single['payload'] as String,
            ) as List)
                .cast<Map<String, dynamic>>();
            expect(redoMarks.single['start'], 0);
            expect(redoMarks.single['end'], 1);
            expect(redoMarks.single['status'], 'active');

            // Manually tamper with decoration -> Undo MUST still fail with UNDO_BODY_CONFLICT.
            lib2.store.db.execute(
              'UPDATE revision_decoration SET payload=? WHERE doc=? AND rev=?',
              [
                jsonEncode([
                  {
                    'id': 'ruby-first-cat',
                    'kind': 'ruby',
                    'start': 0,
                    'end': 1,
                    'anchor': '猫',
                    'reading': 'たま',
                    'status': 'active',
                  },
                ]),
                docId,
                redoRev,
              ],
            );
            lib2.store.db.execute('UPDATE editor_state SET dirty=0 WHERE slot=1');
            expect(
              () => svc.undoProposal(
                proposalId: proposalId,
                requestId: 'undo-manual-conflict',
                targetEventId: redoEventId,
              ),
              throwsA(
                isA<AuthorReviewException>().having(
                  (e) => e.code,
                  'code',
                  'UNDO_BODY_CONFLICT',
                ),
              ),
            );
          } finally {
            lib2.close();
          }
        } finally {
          ws2.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  test('projectErrInvalidActiveRange is clearly localized in ja, en, zh_Hant', () {
    for (final locale in const [
      Locale('ja'),
      Locale('en'),
      Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    ]) {
      final l10n = lookupAppLocalizations(locale);
      expect(l10n.projectErrInvalidActiveRange, contains('invalid_active_range'));
    }
  });
}
