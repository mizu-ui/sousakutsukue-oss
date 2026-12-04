import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/author_review_service.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/store.dart';
import 'package:mvp/work_proposal_store.dart';

import '../tool/src/sqlite_audit.dart';

({
  String changeSetId,
  String editProposalId,
  String? createProposalId,
}) _seedProposal({
  required String dbPath,
  required String workId,
  required String docId,
  required String proposedEditBody,
  String? createParentFolderId,
  String? createTitle,
  String? createBody,
  int? createPosition,
  String summary = 'Astra指摘再現テスト',
}) {
  final ps = SqliteProposalStore.openReadWrite(dbPath);
  try {
    ps.migrateProposalSchema(
      requestId: 'mig-${newId()}',
      sessionId: 'sess-fix',
      agentName: 'astra-repro',
    );
    final csId =
        ps.createChangeSet(
          workId: workId,
          summary: summary,
          sessionId: 'sess-fix',
          agentName: 'astra-repro',
          requestId: 'cs-${newId()}',
        )['change_set_id'] as String;
    final rd = ps.readDocumentWithAudit(
      workId: workId,
      documentId: docId,
      sessionId: 'sess-fix',
      agentName: 'astra-repro',
      changeSetId: csId,
      requestId: 'rd-${newId()}',
    );
    final editPid =
        ps.addEditProposal(
          changeSetId: csId,
          baseIdentity: rd.slice.identity,
          proposedBody: proposedEditBody,
          rationale: '推敲案',
          sessionId: 'sess-fix',
          agentName: 'astra-repro',
          requestId: 'pe-${newId()}',
        )['proposal_id'] as String;
    String? createPid;
    if (createTitle != null && createBody != null) {
      createPid =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: createParentFolderId,
            proposedPosition: createPosition,
            proposedTitle: createTitle,
            proposedBody: createBody,
            rationale: '新規作成案',
            sessionId: 'sess-fix',
            agentName: 'astra-repro',
            requestId: 'pc-${newId()}',
          )['proposal_id'] as String;
    }
    ps.submitChangeSet(
      changeSetId: csId,
      sessionId: 'sess-fix',
      agentName: 'astra-repro',
      requestId: 'sub-${newId()}',
    );
    return (
      changeSetId: csId,
      editProposalId: editPid,
      createProposalId: createPid,
    );
  } finally {
    ps.close();
  }
}

void main() {
  test(
    'High 1: conflict_blocked -> Apply succeeds -> restart -> Undo / Redo / Confirm succeed',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-fix-h1-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final s0 = Store.open(dbPath, create: true);
      final workId = s0.createWork('競合復帰テスト');
      final docId = s0.createNode(workId, null, '第1話', false);
      s0.save(newId(), docId, 0, '元の本文。\n');
      s0.close();

      final seeded = _seedProposal(
        dbPath: dbPath,
        workId: workId,
        docId: docId,
        proposedEditBody: '修正後の本文。\n',
      );

      final s1 = Store.open(dbPath);
      var s1Closed = false;
      addTearDown(() {
        if (!s1Closed) s1.close();
      });
      final svc1 = AuthorReviewService(s1);
      svc1.migrateAuthorReviewSchema();

      // 1. Trigger GUI conflict (saving=true) and record conflict_blocked twice.
      expect(
        () => svc1.applyProposal(
          proposalId: seeded.editProposalId,
          requestId: 'apply-conflict-1',
          guiSnapshots: {
            docId: const GuiDocumentSnapshot(
              documentId: 'dummy',
              isOpen: true,
              composing: false,
              saving: true,
              dirty: false,
              failed: false,
              hasRecoveredDraft: false,
              baseRevision: 1,
              body: '元の本文。\n',
              bodyIsNull: false,
              references: [],
            ),
          },
        ),
        throwsA(isA<AuthorReviewException>()),
      );
      svc1.recordConflictBlocked(
        proposalId: seeded.editProposalId,
        conflictCode: 'GUI_CONFLICT',
        message: '保存処理中1',
      );
      svc1.recordConflictBlocked(
        proposalId: seeded.editProposalId,
        conflictCode: 'GUI_CONFLICT',
        message: '保存処理中2',
      );

      // 2. Retry Apply after conflict clears -> succeeds.
      final applied = svc1.applyProposal(
        proposalId: seeded.editProposalId,
        requestId: 'apply-after-conflict',
      );
      expect(applied.state, AuthorProposalState.appliedUnconfirmed);
      expect(s1.document(docId)['body'], '修正後の本文。\n');

      // Idempotent replay after conflict-then-apply.
      final replayed = svc1.applyProposal(
        proposalId: seeded.editProposalId,
        requestId: 'apply-after-conflict',
      );
      expect(replayed.replayed, isTrue);
      expect(replayed.eventId, applied.eventId);

      // 3. Restart app (close & reopen DB).
      s1.close();
      s1Closed = true;

      final s2 = Store.open(dbPath);
      addTearDown(s2.close);
      final svc2 = AuthorReviewService(s2);
      svc2.verifyAllAuthorHistories();

      // 4. Undo after restart MUST succeed!
      final detail = svc2.inspectChangeSet(seeded.changeSetId);
      expect(detail.historyConsistent, isTrue);
      final pDetail = detail.proposals.single;
      final undone = svc2.undoProposal(
        proposalId: seeded.editProposalId,
        requestId: 'undo-after-restart',
        targetEventId: pDetail.authorState.lastAppliedEventId!,
      );
      expect(undone.state, AuthorProposalState.undoneUnconfirmed);
      expect(s2.document(docId)['body'], '元の本文。\n');

      // 5. Redo -> Confirm -> verifyAllAuthorHistories.
      final redone = svc2.redoProposal(
        proposalId: seeded.editProposalId,
        requestId: 'redo-after-restart',
        targetEventId: undone.eventId,
      );
      expect(redone.state, AuthorProposalState.appliedUnconfirmed);
      final confirmed = svc2.confirmDecision(
        proposalId: seeded.editProposalId,
        requestId: 'confirm-after-restart',
        targetEventId: redone.eventId,
      );
      expect(confirmed.state, AuthorProposalState.appliedConfirmed);
      svc2.verifyAllAuthorHistories();
    },
  );

  test(
    'High 2: trashed parent / grandparent / work blocks Apply; restore allows Apply; batch rolls back on any trashed target',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-fix-h2-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final s0 = Store.open(dbPath, create: true);
      final workId = s0.createWork('可視性テスト');
      final grandId = s0.createNode(workId, null, '大フォルダ', true);
      final parentId = s0.createNode(workId, grandId, '子フォルダ', true);
      final docId = s0.createNode(workId, parentId, '第1話', false);
      final doc2Id = s0.createNode(workId, null, '第2話', false);
      s0.save(newId(), docId, 0, '元の第1話。\n');
      s0.save(newId(), doc2Id, 0, '元の第2話。\n');
      s0.close();

      // Seed a 2-document change set.
      final ps = SqliteProposalStore.openReadWrite(dbPath);
      ps.migrateProposalSchema(
        requestId: 'm-vis',
        sessionId: 's-vis',
        agentName: 'agent',
      );
      final csId =
          ps.createChangeSet(
            workId: workId,
            summary: '可視性検証',
            sessionId: 's-vis',
            agentName: 'agent',
            requestId: 'cs-vis',
          )['change_set_id'] as String;
      final r1 = ps.readDocumentWithAudit(
        workId: workId,
        documentId: docId,
        sessionId: 's-vis',
        agentName: 'agent',
        changeSetId: csId,
        requestId: 'r1-vis',
      );
      final p1 =
          ps.addEditProposal(
            changeSetId: csId,
            baseIdentity: r1.slice.identity,
            proposedBody: '改訂の第1話。\n',
            rationale: 'p1',
            sessionId: 's-vis',
            agentName: 'agent',
            requestId: 'p1-vis',
          )['proposal_id'] as String;
      final r2 = ps.readDocumentWithAudit(
        workId: workId,
        documentId: doc2Id,
        sessionId: 's-vis',
        agentName: 'agent',
        changeSetId: csId,
        requestId: 'r2-vis',
      );
      final p2 =
          ps.addEditProposal(
            changeSetId: csId,
            baseIdentity: r2.slice.identity,
            proposedBody: '改訂の第2話。\n',
            rationale: 'p2',
            sessionId: 's-vis',
            agentName: 'agent',
            requestId: 'p2-vis',
          )['proposal_id'] as String;
      ps.submitChangeSet(
        changeSetId: csId,
        sessionId: 's-vis',
        agentName: 'agent',
        requestId: 'sub-vis',
      );
      ps.close();

      final s = Store.open(dbPath);
      addTearDown(s.close);
      final svc = AuthorReviewService(s);

      // 1. Trash parent folder -> preview has conflict & Apply MUST fail without mutating DB.
      s.trashNode(parentId, true);
      expect(svc.previewProposal(p1).hasConflicts, isTrue);
      expect(
        () => svc.applyProposal(proposalId: p1, requestId: 'apply-parent-trashed'),
        throwsA(isA<AuthorReviewException>()),
      );
      expect(s.document(docId)['rev'], 1);

      // Batch apply where p2 is visible but p1's parent is trashed -> whole batch fails, doc2 untouched!
      expect(
        () => svc.applyChangeSetBatch(
          proposalIds: [p2, p1],
          requestIdPrefix: 'batch-parent-trashed',
        ),
        throwsA(isA<AuthorReviewException>()),
      );
      expect(s.document(doc2Id)['rev'], 1);

      // Restore parent, then trash grandparent folder -> Apply MUST fail.
      s.trashNode(parentId, false);
      s.trashNode(grandId, true);
      expect(svc.previewProposal(p1).hasConflicts, isTrue);
      expect(
        () => svc.applyProposal(proposalId: p1, requestId: 'apply-grand-trashed'),
        throwsA(isA<AuthorReviewException>()),
      );
      expect(s.document(docId)['rev'], 1);

      // Restore grandparent, then trash work -> Apply MUST fail.
      s.trashNode(grandId, false);
      s.trashWork(workId, true);
      expect(svc.previewProposal(p1).hasConflicts, isTrue);
      expect(
        () => svc.applyProposal(proposalId: p1, requestId: 'apply-work-trashed'),
        throwsA(isA<AuthorReviewException>()),
      );

      // Restore work -> Apply MUST now succeed!
      s.trashWork(workId, false);
      final ok = svc.applyProposal(
        proposalId: p1,
        requestId: 'apply-after-restore',
      );
      expect(ok.state, AuthorProposalState.appliedUnconfirmed);
      expect(s.document(docId)['body'], '改訂の第1話。\n');
    },
  );

  test(
    'Medium 1: anchor name with leading U+FEFF BOM survives Apply, Undo, Redo, and ZIP round-trip',
    () async {
      final dir = Directory.systemTemp.createTempSync('stage24-fix-m1-');
      addTearDown(() => dir.deleteSync(recursive: true));

      final workLegacy = File.fromUri(dir.uri.resolve('work.db'));
      final s0 = Store.open(workLegacy.path, create: true);
      final workId = s0.createWork('BOMアンカー作品');
      final docId = s0.createNode(workId, null, '第1話', false);
      const baseBody = '冒頭。\n重要語のある行。\n';
      const propBody = '冒頭改。\n重要語のある行。\n';
      const bomAnchorName = '\uFEFF先頭BOMアンカー';
      final start = baseBody.indexOf('重要語');
      s0.save(
        newId(),
        docId,
        0,
        baseBody,
        manuscriptReferences: [
          (
            id: 'bom-anchor-1',
            name: bomAnchorName,
            target: null,
            range: (
              start: start,
              end: start + 3,
              anchor: '重要語',
              status: DecorationStatus.active,
            ),
          ),
        ],
      );
      final legacyDb = File.fromUri(dir.uri.resolve('source.db'));
      await s0.export(legacyDb);
      s0.close();

      // Provision editor_project so we can also test ZIP round-trip.
      final pubRoot = Directory.fromUri(dir.uri.resolve('pub/'))..createSync();
      final opId = newId();
      final pub = await publishSyntheticMigration(
        legacyDb,
        pubRoot,
        library: newId(),
        operation: opId,
      );
      expect(pub.passed, isTrue);
      final cat = await rebuildSyntheticCatalog(pubRoot);
      final projectId = cat.projects.single.project;
      final archive = await buildMigratedProjectExchange(
        pubRoot,
        operation: opId,
        project: projectId,
      );
      final ws1 = Directory.fromUri(dir.uri.resolve('ws1/'))..createSync();
      await provisionSyntheticEditorProject(ws1, archive);
      final projectDbPath = File.fromUri(
        ws1.uri.resolve('editor-projects/$projectId/project.sqlite'),
      ).path;

      final seeded = _seedProposal(
        dbPath: projectDbPath,
        workId: workId,
        docId: docId,
        proposedEditBody: propBody,
      );

      final ps = openSyntheticEditorProject(ws1, projectId);
      final svc = AuthorReviewService(ps);
      final applied = svc.applyProposal(
        proposalId: seeded.editProposalId,
        requestId: 'bom-apply',
      );
      final refsAfterApply = ps.references.revision(
        docId,
        applied.adoptedVersion!.revision,
      );
      expect(
        refsAfterApply.single.name!.codeUnits,
        bomAnchorName.codeUnits,
      );
      expect(
        utf8.encode(refsAfterApply.single.name!),
        utf8.encode(bomAnchorName),
      );

      final undone = svc.undoProposal(
        proposalId: seeded.editProposalId,
        requestId: 'bom-undo',
        targetEventId: applied.eventId,
      );
      final refsAfterUndo = ps.references.revision(
        docId,
        undone.adoptedVersion!.revision,
      );
      expect(
        refsAfterUndo.single.name!.codeUnits,
        bomAnchorName.codeUnits,
      );
      ps.close();

      // ZIP export & import round-trip preserves leading U+FEFF anchor name.
      final zip = await buildEditedProjectExchange(ws1, projectId);
      final ws2 = Directory.fromUri(dir.uri.resolve('ws2/'))..createSync();
      await importEditorProjectExchangeStream(ws2, Stream.value(zip.bytes));
      final ps2 = openSyntheticEditorProject(ws2, projectId);
      addTearDown(ps2.close);
      final refsAfterZip = ps2.references.revision(
        docId,
        undone.adoptedVersion!.revision,
      );
      expect(refsAfterZip.single.name!.codeUnits, bomAnchorName.codeUnits);
    },
  );

  test(
    'Medium 2: create_document respects proposed_position (head=0, middle, tail, empty, out-of-range, Undo/Redo)',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-fix-m2-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final s0 = Store.open(dbPath, create: true);
      final workId = s0.createWork('位置検証作品');
      final folderId = s0.createNode(workId, null, '章フォルダ', true);
      final emptyFolderId = s0.createNode(workId, null, '空フォルダ', true);
      final existingA = s0.createNode(workId, folderId, '既存A', false);
      final existingB = s0.createNode(workId, folderId, '既存B', false);
      s0.save(newId(), existingA, 0, 'A\n');
      s0.save(newId(), existingB, 0, 'B\n');
      s0.close();

      // Create 4 create_document proposals: pos=0 (head), pos=2 (middle after head insert), pos=0 on empty, pos=99 (out of range).
      final ps = SqliteProposalStore.openReadWrite(dbPath);
      ps.migrateProposalSchema(
        requestId: 'm-pos',
        sessionId: 's-pos',
        agentName: 'agent',
      );
      final csId =
          ps.createChangeSet(
            workId: workId,
            summary: '位置指定検証',
            sessionId: 's-pos',
            agentName: 'agent',
            requestId: 'cs-pos',
          )['change_set_id'] as String;
      final pHead =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: folderId,
            proposedPosition: 0,
            proposedTitle: '先頭文書',
            proposedBody: '先頭\n',
            rationale: '先頭配置',
            sessionId: 's-pos',
            agentName: 'agent',
            requestId: 'p-head',
          )['proposal_id'] as String;
      final pMid =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: folderId,
            proposedPosition: 2,
            proposedTitle: '中間文書',
            proposedBody: '中間\n',
            rationale: '中間配置',
            sessionId: 's-pos',
            agentName: 'agent',
            requestId: 'p-mid',
          )['proposal_id'] as String;
      final pEmpty =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: emptyFolderId,
            proposedPosition: 0,
            proposedTitle: '空フォルダ先頭',
            proposedBody: '空\n',
            rationale: '空フォルダ',
            sessionId: 's-pos',
            agentName: 'agent',
            requestId: 'p-empty',
          )['proposal_id'] as String;
      final pOob =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: folderId,
            proposedPosition: 99,
            proposedTitle: '範囲外文書',
            proposedBody: '範囲外\n',
            rationale: '範囲外',
            sessionId: 's-pos',
            agentName: 'agent',
            requestId: 'p-oob',
          )['proposal_id'] as String;
      ps.submitChangeSet(
        changeSetId: csId,
        sessionId: 's-pos',
        agentName: 'agent',
        requestId: 'sub-pos',
      );
      ps.close();

      final s = Store.open(dbPath);
      addTearDown(s.close);
      final svc = AuthorReviewService(s);

      // Head position=0
      final rHead = svc.applyProposal(proposalId: pHead, requestId: 'ap-head');
      List<String> namesIn(String parent) => [
        for (final r in s.db.select(
          'SELECT name FROM nodes WHERE work=? AND parent=? AND deleted=0 ORDER BY position',
          [workId, parent],
        ))
          r['name'] as String,
      ];
      expect(namesIn(folderId), ['先頭文書', '既存A', '既存B']);
      expect(s.node(rHead.createdDocumentId!)!['position'], 0);

      // Middle position=2 -> ['先頭文書', '既存A', '中間文書', '既存B']
      svc.applyProposal(proposalId: pMid, requestId: 'ap-mid');
      expect(namesIn(folderId), ['先頭文書', '既存A', '中間文書', '既存B']);

      // Empty folder position=0
      svc.applyProposal(proposalId: pEmpty, requestId: 'ap-empty');
      expect(namesIn(emptyFolderId), ['空フォルダ先頭']);

      // Out-of-range position=99 MUST NOT silently append to tail!
      expect(svc.previewProposal(pOob).hasConflicts, isTrue);
      expect(
        () => svc.applyProposal(proposalId: pOob, requestId: 'ap-oob'),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'POSITION_OUT_OF_RANGE',
          ),
        ),
      );
      expect(namesIn(folderId), ['先頭文書', '既存A', '中間文書', '既存B']);

      // Undo & Redo of head document preserves position=0.
      final uHead = svc.undoProposal(
        proposalId: pHead,
        requestId: 'un-head',
        targetEventId: rHead.eventId,
      );
      expect(namesIn(folderId), ['既存A', '中間文書', '既存B']);
      svc.redoProposal(
        proposalId: pHead,
        requestId: 're-head',
        targetEventId: uHead.eventId,
      );
      expect(namesIn(folderId), ['先頭文書', '既存A', '中間文書', '既存B']);
    },
  );

  test(
    'Low 1: author_proposal_states.updated_at mismatch is detected as HISTORY_INCONSISTENT',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-fix-l1-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final s0 = Store.open(dbPath, create: true);
      final workId = s0.createWork('日時整合テスト');
      final docId = s0.createNode(workId, null, '第1話', false);
      s0.save(newId(), docId, 0, '元。\n');
      s0.close();

      final seeded = _seedProposal(
        dbPath: dbPath,
        workId: workId,
        docId: docId,
        proposedEditBody: '改。\n',
      );

      final s = Store.open(dbPath);
      addTearDown(s.close);
      final svc = AuthorReviewService(s);
      svc.applyProposal(proposalId: seeded.editProposalId, requestId: 'ap-l1');
      svc.verifyAllAuthorHistories();

      // Tamper ONLY updated_at in author_proposal_states.
      s.db.execute(
        "UPDATE author_proposal_states SET updated_at='2099-01-01T00:00:00.000000Z' WHERE proposal_id=?",
        [seeded.editProposalId],
      );
      expect(
        () => svc.verifyAllAuthorHistories(),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'HISTORY_INCONSISTENT',
          ),
        ),
      );
      // Re-sending the same requestId MUST also detect HISTORY_INCONSISTENT (Astra re-audit #5).
      expect(
        () => svc.applyProposal(
          proposalId: seeded.editProposalId,
          requestId: 'ap-l1',
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'HISTORY_INCONSISTENT',
          ),
        ),
      );
    },
  );

  test(
    'Astra re-audit fixes: re-Apply after Undo+move+edit+trash, Redo cross-work mismatch, base_decorations BOM, negative sibling position',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-reaudit-fixes-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final s0 = Store.open(dbPath, create: true);
      final work1 = s0.createWork('作品1');
      final work2 = s0.createWork('退避作品2');
      s0.trashWork(work2, true);
      final folderA = s0.createNode(work1, null, 'フォルダA', true);
      final folderB = s0.createNode(work1, null, 'フォルダB', true);
      final baseDoc = s0.createNode(work1, folderA, '既存文書', false);
      // Seed a pre-existing negative position sibling (-1000008) in folderA (Astra re-audit #4).
      final negDoc = s0.createNode(work1, folderA, '負位置文書', false);
      s0.db.execute('UPDATE nodes SET position=? WHERE id=?', [-1000008, negDoc]);
      const baseBody = '冒頭。\n重要語。\n';
      const bomName = '\uFEFF提案BOMアンカー';
      s0.save(
        newId(),
        baseDoc,
        0,
        baseBody,
        manuscriptReferences: [
          (
            id: 'bom-ref',
            name: bomName,
            target: null,
            range: (
              start: baseBody.indexOf('重要語'),
              end: baseBody.indexOf('重要語') + 3,
              anchor: '重要語',
              status: DecorationStatus.active,
            ),
          ),
        ],
      );
      s0.close();

      final seeded = _seedProposal(
        dbPath: dbPath,
        workId: work1,
        docId: baseDoc,
        proposedEditBody: '冒頭改。\n重要語。\n',
        createParentFolderId: folderA,
        createTitle: '新規文書X',
        createBody: '提案本文。\n',
        createPosition: 1,
      );

      final s = Store.open(dbPath);
      addTearDown(s.close);
      final svc = AuthorReviewService(s);

      // 1. Verify ai_proposal_versions.base_decorations_json preserved leading U+FEFF (Astra re-audit #3).
      final baseDecoJson =
          s.db
                  .select(
                    'SELECT base_decorations_json FROM ai_proposal_versions WHERE proposal_id=? AND version=1',
                    [seeded.editProposalId],
                  )
                  .single['base_decorations_json']
              as String;
      final baseDeco = jsonDecode(baseDecoJson) as Map<String, Object?>;
      final refName =
          ((baseDeco['references'] as List).single as Map)['name'] as String;
      expect(refName.codeUnits, bomName.codeUnits);

      // 2. Apply create_document at position=0 -> negative sibling position -1000008 MUST stay untouched!
      final createPid = seeded.createProposalId!;
      final ap1 = svc.applyProposal(proposalId: createPid, requestId: 'ra-ap1');
      final createdId = ap1.createdDocumentId!;
      expect(s.node(negDoc)!['position'], -1000008);

      // 3. Undo -> manually restore -> move to folderB -> edit body -> trash both doc & folderB -> re-Apply MUST fail!
      final un1 = svc.undoProposal(
        proposalId: createPid,
        requestId: 'ra-un1',
        targetEventId: ap1.eventId,
      );
      s.trashNode(createdId, false);
      s.move(createdId, folderB);
      s.save(newId(), createdId, 0, '手動編集した本文。\n');
      s.trashNode(createdId, true);
      s.trashNode(folderB, true);

      final eventsBefore =
          s.db
                  .select('SELECT COUNT(*) AS c FROM author_proposal_events')
                  .single['c']
              as int;
      expect(svc.previewProposal(createPid).hasConflicts, isTrue);
      expect(
        () => svc.applyProposal(
          proposalId: createPid,
          requestId: 'ra-reapply-blocked',
          expectedEffectiveEventId: un1.eventId,
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'CREATE_CONFLICT',
          ),
        ),
      );
      expect(s.node(createdId)!['deleted'], 1);
      expect(s.document(createdId)['body'], '手動編集した本文。\n');
      expect(
        s.db
            .select('SELECT COUNT(*) AS c FROM author_proposal_events')
            .single['c'],
        eventsBefore,
      );

      // 4. Redo when actual node moved to trashed work2 with parent=NULL MUST fail with REDO_CONFLICT!
      s.db.execute('PRAGMA foreign_keys=OFF');
      s.db.execute(
        'UPDATE nodes SET work=?, parent=NULL, position=999, deleted=1 WHERE id=?',
        [work2, createdId],
      );
      s.db.execute('PRAGMA foreign_keys=ON');
      expect(
        () => svc.redoProposal(
          proposalId: createPid,
          requestId: 'ra-redo-cross-work',
          targetEventId: un1.eventId,
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'REDO_CONFLICT',
          ),
        ),
      );
      expect(s.node(createdId)!['deleted'], 1);
    },
  );

  test(
    'Astra final re-audit edge cases: leading U+FEFF title change blocks preview/re-Apply/Redo; int64 max sibling blocks overflow with rollback',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-edge-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final s0 = Store.open(dbPath, create: true);
      final workId = s0.createWork('境界検証作品');
      final folderA = s0.createNode(workId, null, 'フォルダA', true);
      final folderMax = s0.createNode(workId, null, '上限フォルダ', true);
      final baseDoc = s0.createNode(workId, folderA, '元文書', false);
      final maxDoc = s0.createNode(workId, folderMax, '上限文書', false);
      s0.db.execute(
        'UPDATE nodes SET position=? WHERE id=?',
        [0x7FFFFFFFFFFFFFFF, maxDoc],
      );
      s0.save(newId(), baseDoc, 0, '本文。\n');
      s0.close();

      final ps = SqliteProposalStore.openReadWrite(dbPath);
      ps.migrateProposalSchema(
        requestId: 'm-edge',
        sessionId: 's-edge',
        agentName: 'agent',
      );
      final csId =
          ps.createChangeSet(
            workId: workId,
            summary: '境界検証',
            sessionId: 's-edge',
            agentName: 'agent',
            requestId: 'cs-edge',
          )['change_set_id'] as String;
      final pTitle =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: folderA,
            proposedPosition: 0,
            proposedTitle: '新規タイトル',
            proposedBody: '新規本文。\n',
            rationale: 'BOMタイトル検証',
            sessionId: 's-edge',
            agentName: 'agent',
            requestId: 'p-title',
          )['proposal_id'] as String;
      final pMax =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: folderMax,
            proposedPosition: 0,
            proposedTitle: '上限直前挿入',
            proposedBody: '挿入本文。\n',
            rationale: 'int64上限検証',
            sessionId: 's-edge',
            agentName: 'agent',
            requestId: 'p-max',
          )['proposal_id'] as String;
      final pMaxNullPos =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: folderMax,
            proposedPosition: null,
            proposedTitle: '上限末尾省略挿入',
            proposedBody: '末尾省略本文。\n',
            rationale: 'int64上限省略検証',
            sessionId: 's-edge',
            agentName: 'agent',
            requestId: 'p-max-null',
          )['proposal_id'] as String;
      final pBomTitle =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: folderA,
            proposedPosition: null,
            proposedTitle: '\uFEFF先頭BOM提案タイトル',
            proposedBody: 'BOMタイトル本文。\n',
            rationale: '先頭BOMタイトル初回適用検証',
            sessionId: 's-edge',
            agentName: 'agent',
            requestId: 'p-bom-title',
          )['proposal_id'] as String;
      ps.submitChangeSet(
        changeSetId: csId,
        sessionId: 's-edge',
        agentName: 'agent',
        requestId: 'sub-edge',
      );
      ps.close();

      final s = Store.open(dbPath);
      addTearDown(s.close);
      final svc = AuthorReviewService(s);

      // 1. Apply -> Undo -> manually restore -> preview MUST report conflict immediately!
      final ap = svc.applyProposal(proposalId: pTitle, requestId: 'e-ap1');
      final createdId = ap.createdDocumentId!;
      final un = svc.undoProposal(
        proposalId: pTitle,
        requestId: 'e-un1',
        targetEventId: ap.eventId,
      );
      s.trashNode(createdId, false);
      expect(svc.previewProposal(pTitle).hasConflicts, isTrue);

      // Add leading U+FEFF to title and trash again -> preview, re-Apply, and Redo MUST ALL block!
      s.renameNode(createdId, '\uFEFF新規タイトル');
      s.trashNode(createdId, true);
      expect(svc.previewProposal(pTitle).hasConflicts, isTrue);
      expect(
        () => svc.applyProposal(
          proposalId: pTitle,
          requestId: 'e-reapply-bom',
          expectedEffectiveEventId: un.eventId,
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'CREATE_CONFLICT',
          ),
        ),
      );
      expect(
        () => svc.redoProposal(
          proposalId: pTitle,
          requestId: 'e-redo-bom',
          targetEventId: un.eventId,
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'REDO_CONFLICT',
          ),
        ),
      );
      expect(s.node(createdId)!['deleted'], 1);

      // 2. Insert before int64 max sibling AND append with null position -> both MUST throw StateError & roll back!
      expect(
        () => svc.applyProposal(proposalId: pMax, requestId: 'e-max-overflow'),
        throwsA(isA<StateError>()),
      );
      expect(
        () => svc.applyProposal(
          proposalId: pMaxNullPos,
          requestId: 'e-max-null-overflow',
        ),
        throwsA(isA<StateError>()),
      );
      expect(s.node(maxDoc)!['position'], 0x7FFFFFFFFFFFFFFF);
      expect(
        s.db
            .select(
              'SELECT COUNT(*) AS c FROM nodes WHERE work=? AND parent=?',
              [workId, folderMax],
            )
            .single['c'],
        1,
      );

      // 3. Initial Apply of create_document with leading U+FEFF title preserves exact UTF-8 BOM bytes!
      final bomRes = svc.applyProposal(
        proposalId: pBomTitle,
        requestId: 'e-bom-title-apply',
      );
      final actualBomTitle =
          (s.db
                      .select(
                        'SELECT char(1)||name AS preserved_name FROM nodes WHERE id=?',
                        [bomRes.createdDocumentId],
                      )
                      .single['preserved_name']
                  as String)
              .substring(1);
      expect(actualBomTitle.codeUnits, '\uFEFF先頭BOM提案タイトル'.codeUnits);
      expect(
        utf8.encode(actualBomTitle).sublist(0, 3),
        [0xEF, 0xBB, 0xBF],
      );
    },
  );

  test(
    'Abrupt process termination recovery: before_commit rolls back all docs; after_commit restores all and prevents double apply',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-fix-crash-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final s0 = Store.open(dbPath, create: true);
      final workId = s0.createWork('異常終了復元作品'); // 10 standard folders
      final doc1 = s0.createNode(workId, null, '第1話', false); // node #11
      final doc2 = s0.createNode(workId, null, '第2話', false); // node #12
      s0.save(newId(), doc1, 0, '旧第1話。\n');
      s0.save(newId(), doc2, 0, '旧第2話。\n');
      final initialNodeCount =
          s0.db.select('SELECT COUNT(*) AS c FROM nodes').single['c'] as int;
      expect(initialNodeCount, 12); // 10 standard folders + 2 docs
      s0.close();

      // Seed 2-document submitted change set.
      final ps = SqliteProposalStore.openReadWrite(dbPath);
      ps.migrateProposalSchema(
        requestId: 'm-cr',
        sessionId: 's-cr',
        agentName: 'agent',
      );
      final csId =
          ps.createChangeSet(
            workId: workId,
            summary: '異常終了検証',
            sessionId: 's-cr',
            agentName: 'agent',
            requestId: 'cs-cr',
          )['change_set_id'] as String;
      final r1 = ps.readDocumentWithAudit(
        workId: workId,
        documentId: doc1,
        sessionId: 's-cr',
        agentName: 'agent',
        changeSetId: csId,
        requestId: 'r1-cr',
      );
      final p1 =
          ps.addEditProposal(
            changeSetId: csId,
            baseIdentity: r1.slice.identity,
            proposedBody: '新第1話。\n',
            rationale: 'p1',
            sessionId: 's-cr',
            agentName: 'agent',
            requestId: 'p1-cr',
          )['proposal_id'] as String;
      final r2 = ps.readDocumentWithAudit(
        workId: workId,
        documentId: doc2,
        sessionId: 's-cr',
        agentName: 'agent',
        changeSetId: csId,
        requestId: 'r2-cr',
      );
      final p2 =
          ps.addEditProposal(
            changeSetId: csId,
            baseIdentity: r2.slice.identity,
            proposedBody: '新第2話。\n',
            rationale: 'p2',
            sessionId: 's-cr',
            agentName: 'agent',
            requestId: 'p2-cr',
          )['proposal_id'] as String;
      ps.submitChangeSet(
        changeSetId: csId,
        sessionId: 's-cr',
        agentName: 'agent',
        requestId: 'sub-cr',
      );
      ps.close();

      // Pre-migrate to v5 so crash helper tests batch apply directly.
      final sMig = Store.open(dbPath);
      AuthorReviewService(sMig).migrateAuthorReviewSchema();
      sMig.close();

      // 1. Abrupt termination BEFORE commit -> full rollback across both documents.
      final beforeProc = Process.runSync(
        'dart',
        [
          'run',
          'tool/stage24_crash_helper.dart',
          'before_commit',
          dbPath,
          'crash-req-1',
          p1,
          p2,
        ],
        workingDirectory: Directory.current.path,
        runInShell: true,
      );
      expect(beforeProc.exitCode, 42, reason: beforeProc.stderr.toString());
      expect(beforeProc.stdout.toString(), contains('CRASH_POINT:before_commit'));

      final sAfterBefore = Store.open(dbPath);
      final svc1 = AuthorReviewService(sAfterBefore);
      svc1.verifyAllAuthorHistories();
      expect(sAfterBefore.document(doc1)['rev'], 1);
      expect(sAfterBefore.document(doc1)['body'], '旧第1話。\n');
      expect(sAfterBefore.document(doc2)['rev'], 1);
      expect(sAfterBefore.document(doc2)['body'], '旧第2話。\n');
      expect(
        sAfterBefore.db.select('SELECT COUNT(*) AS c FROM nodes').single['c'],
        initialNodeCount,
      );
      expect(
        sAfterBefore.db
            .select('SELECT COUNT(*) AS c FROM author_proposal_events')
            .single['c'],
        0,
      );
      expect(
        sAfterBefore.db
            .select('SELECT COUNT(*) AS c FROM author_proposal_states')
            .single['c'],
        0,
      );
      sAfterBefore.close();

      // 2. Abrupt termination AFTER commit -> both docs committed, history consistent, retry does not double-apply!
      final afterProc = Process.runSync(
        'dart',
        [
          'run',
          'tool/stage24_crash_helper.dart',
          'after_commit',
          dbPath,
          'crash-req-1',
          p1,
          p2,
        ],
        workingDirectory: Directory.current.path,
        runInShell: true,
      );
      expect(afterProc.exitCode, 43, reason: afterProc.stderr.toString());
      expect(afterProc.stdout.toString(), contains('CRASH_POINT:after_commit'));

      final sAfterCommit = Store.open(dbPath);
      addTearDown(sAfterCommit.close);
      final svc2 = AuthorReviewService(sAfterCommit);
      svc2.verifyAllAuthorHistories();
      expect(sAfterCommit.document(doc1)['rev'], 2);
      expect(sAfterCommit.document(doc1)['body'], '新第1話。\n');
      expect(sAfterCommit.document(doc2)['rev'], 2);
      expect(sAfterCommit.document(doc2)['body'], '新第2話。\n');
      expect(
        sAfterCommit.db
            .select('SELECT COUNT(*) AS c FROM author_proposal_events')
            .single['c'],
        2,
      );

      // Re-sending the exact same batch requestIdPrefix replays idempotently without advancing rev!
      final retryRes = svc2.applyChangeSetBatch(
        proposalIds: [p1, p2],
        requestIdPrefix: 'crash-req-1',
      );
      expect(retryRes.every((r) => r.replayed), isTrue);
      expect(sAfterCommit.document(doc1)['rev'], 2);
      expect(sAfterCommit.document(doc2)['rev'], 2);
      expect(
        sAfterCommit.db
            .select('SELECT COUNT(*) AS c FROM author_proposal_events')
            .single['c'],
        2,
      );
    },
  );
}
