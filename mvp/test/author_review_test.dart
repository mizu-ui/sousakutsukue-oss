import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/author_diff.dart';
import 'package:mvp/author_review_panel.dart';
import 'package:mvp/author_review_service.dart';
import 'package:mvp/author_review_schema.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_reference.dart';
import 'package:mvp/store.dart';
import 'package:mvp/work_cli.dart';
import 'package:mvp/work_proposal_store.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import '../tool/src/sqlite_audit.dart';

/// Helper to create a submitted AI change set via Stage 23 SqliteProposalStore.
({
  String changeSetId,
  String editProposalId,
  String createProposalId,
}) _seedSubmittedProposals({
  required String dbPath,
  required String workId,
  required String docId,
  required String parentFolderId,
  required String proposedEditBody,
  required String createTitle,
  required String createBody,
  String summary = '第24工程テスト変更セット',
  bool submit = true,
}) {
  final ps = SqliteProposalStore.openReadWrite(dbPath);
  try {
    ps.migrateProposalSchema(
      requestId: 'mig-${newId()}',
      sessionId: 'sess-test',
      agentName: 'neon-test',
    );
    final cs = ps.createChangeSet(
      workId: workId,
      summary: summary,
      sessionId: 'sess-test',
      agentName: 'neon-test',
      requestId: 'cs-${newId()}',
    );
    final csId = cs['change_set_id'] as String;

    final read = ps.readDocumentWithAudit(
      workId: workId,
      documentId: docId,
      sessionId: 'sess-test',
      agentName: 'neon-test',
      changeSetId: csId,
      requestId: 'rd-${newId()}',
    );
    final editRes = ps.addEditProposal(
      changeSetId: csId,
      baseIdentity: read.slice.identity,
      proposedBody: proposedEditBody,
      rationale: '描写を推敲し、台詞を自然にしました。',
      sessionId: 'sess-test',
      agentName: 'neon-test',
      requestId: 'pe-${newId()}',
    );
    final editPid = editRes['proposal_id'] as String;

    final createRes = ps.addCreateDocumentProposal(
      changeSetId: csId,
      parentFolderId: parentFolderId,
      proposedTitle: createTitle,
      proposedBody: createBody,
      rationale: '登場人物の設定メモを新規追加します。',
      sessionId: 'sess-test',
      agentName: 'neon-test',
      requestId: 'pc-${newId()}',
    );
    final createPid = createRes['proposal_id'] as String;

    if (submit) {
      ps.submitChangeSet(
        changeSetId: csId,
        sessionId: 'sess-test',
        agentName: 'neon-test',
        requestId: 'sub-${newId()}',
      );
    }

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
    'Stage 24 end-to-end: partial apply, Undo/Redo, Confirm/Unconfirm, create_document, reject, and restart persistence',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-e2e-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final store = Store.open(dbPath, create: true);
      final workId = store.createWork('合成作品・第24工程');
      final folderId = store.createNode(workId, null, '設定資料', true);
      final docId = store.createNode(workId, null, '第1話', false);
      const originalBody =
          '第一章の始まり。\n'
          '「おはよう」と太郎は言った。\n'
          '窓の外は晴れだった。\n'
          '机の上には古いノートがある。\n'
          '物語は静かに動き出す。\n';
      const proposedBody =
          '第一章の始まり。\n'
          '「おはよう、よく眠れた？」と太郎は言った。\n'
          '窓の外は晴れだった。\n'
          '机の上には革表紙の古いノートがある。\n'
          '物語は静かに動き出す。\n';
      store.save(newId(), docId, 0, originalBody);
      store.close();

      final seeded = _seedSubmittedProposals(
        dbPath: dbPath,
        workId: workId,
        docId: docId,
        parentFolderId: folderId,
        proposedEditBody: proposedBody,
        createTitle: '太郎の設定',
        createBody: '主人公。朝に弱い。\n',
      );

      // Reopen via Store (legacy v4 -> explicit migrate to v5).
      final reopened = Store.open(dbPath);
      var reopenedClosed = false;
      addTearDown(() {
        if (!reopenedClosed) reopened.close();
      });
      final svc = AuthorReviewService(reopened);
      expect(svc.hasAiProposalSchema, isTrue);
      expect(svc.hasAuthorReviewSchema, isFalse);

      final sets = svc.listChangeSets(workId: workId);
      expect(sets.length, 1);
      expect(sets.single.isSubmitted, isTrue);
      expect(sets.single.submittedDigestValid, isTrue);
      expect(sets.single.editProposalCount, 1);
      expect(sets.single.createProposalCount, 1);

      // Preview diff: should have 2 independent hunks.
      final preview = svc.previewProposal(seeded.editProposalId);
      expect(preview.hasConflicts, isFalse);
      expect(preview.diff!.hunks.length, 2);

      // Partial apply: select ONLY hunk 0 (dialogue), leave hunk 1 (notebook) untouched.
      final hunk0 = preview.diff!.hunks[0].hunkId;
      final applyRes = svc.applyProposal(
        proposalId: seeded.editProposalId,
        requestId: 'req-partial-1',
        selectedHunkIds: {hunk0},
      );
      expect(svc.hasAuthorReviewSchema, isTrue);
      expect(svc.currentSchemaVersion, legacyAuthorReviewSchemaVersion);
      expect(applyRes.operation, 'partial_apply');
      expect(applyRes.state, AuthorProposalState.appliedUnconfirmed);

      const expectedPartialBody =
          '第一章の始まり。\n'
          '「おはよう、よく眠れた？」と太郎は言った。\n'
          '窓の外は晴れだった。\n'
          '机の上には古いノートがある。\n'
          '物語は静かに動き出す。\n';
      expect(reopened.document(docId)['body'], expectedPartialBody);

      // Confirm -> Unconfirm (append-only, confirm event remains intact) -> Undo -> Redo.
      final confRes = svc.confirmDecision(
        proposalId: seeded.editProposalId,
        requestId: 'req-confirm-1',
        targetEventId: applyRes.eventId,
      );
      expect(confRes.state, AuthorProposalState.appliedConfirmed);

      final unconfRes = svc.unconfirmDecision(
        proposalId: seeded.editProposalId,
        requestId: 'req-unconfirm-1',
        targetEventId: confRes.eventId,
      );
      expect(unconfRes.state, AuthorProposalState.appliedUnconfirmed);

      // Simulate app restart before Undo!
      reopened.close();
      reopenedClosed = true;
      final afterRestart = Store.open(dbPath);
      addTearDown(afterRestart.close);
      final svc2 = AuthorReviewService(afterRestart);
      svc2.verifyAllAuthorHistories();

      final detailAfterRestart = svc2.inspectChangeSet(seeded.changeSetId);
      final editDetail = detailAfterRestart.proposals.firstWhere(
        (p) => p.proposalId == seeded.editProposalId,
      );
      expect(editDetail.authorState.state, AuthorProposalState.appliedUnconfirmed);
      expect(editDetail.events.map((e) => e.operation).toList(), [
        'partial_apply',
        'confirm',
        'unconfirm',
      ]);

      // Undo after restart!
      final undoRes = svc2.undoProposal(
        proposalId: seeded.editProposalId,
        requestId: 'req-undo-1',
        targetEventId: editDetail.authorState.lastAppliedEventId!,
      );
      expect(undoRes.state, AuthorProposalState.undoneUnconfirmed);
      expect(afterRestart.document(docId)['body'], originalBody);

      // Redo after Undo: must reproduce the exact partial apply result!
      final redoRes = svc2.redoProposal(
        proposalId: seeded.editProposalId,
        requestId: 'req-redo-1',
        targetEventId: undoRes.eventId,
      );
      expect(redoRes.state, AuthorProposalState.appliedUnconfirmed);
      expect(afterRestart.document(docId)['body'], expectedPartialBody);

      // Create document proposal: Apply -> Undo (trash) -> Redo (same UUID!).
      final createApply = svc2.applyProposal(
        proposalId: seeded.createProposalId,
        requestId: 'req-create-1',
      );
      final formalId = createApply.createdDocumentId!;
      expect(afterRestart.node(formalId)!['deleted'], 0);
      expect(afterRestart.document(formalId)['body'], '主人公。朝に弱い。\n');

      final createUndo = svc2.undoProposal(
        proposalId: seeded.createProposalId,
        requestId: 'req-create-undo-1',
        targetEventId: createApply.eventId,
      );
      expect(createUndo.trashedDocumentId, formalId);
      expect(afterRestart.node(formalId)!['deleted'], 1);

      final createRedo = svc2.redoProposal(
        proposalId: seeded.createProposalId,
        requestId: 'req-create-redo-1',
        targetEventId: createUndo.eventId,
      );
      expect(createRedo.restoredDocumentId, formalId);
      expect(afterRestart.node(formalId)!['deleted'], 0);
      expect(afterRestart.node(formalId)!['id'], formalId);

      // Reject after Undo (keeps submitted proposal intact).
      final createUndo2 = svc2.undoProposal(
        proposalId: seeded.createProposalId,
        requestId: 'req-create-undo-2',
        targetEventId: createRedo.eventId,
      );
      final rejRes = svc2.rejectProposal(
        proposalId: seeded.createProposalId,
        requestId: 'req-reject-1',
        expectedEffectiveEventId: createUndo2.eventId,
        reason: '別章へ統合するため不採用',
      );
      expect(rejRes.state, AuthorProposalState.rejectedUnconfirmed);
      final rejConf = svc2.confirmDecision(
        proposalId: seeded.createProposalId,
        requestId: 'req-reject-confirm-1',
        targetEventId: rejRes.eventId,
      );
      expect(rejConf.state, AuthorProposalState.rejectedConfirmed);
      svc2.verifyAllAuthorHistories();
    },
  );

  test(
    'Astra C1/C2/C3/H5/H6/H7 adversarial conflicts, rollback, reference tracking, and idempotency',
    () {
      final dir = Directory.systemTemp.createTempSync('stage24-adversarial-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = File.fromUri(dir.uri.resolve('library.db')).path;

      final store = Store.open(dbPath, create: true);
      final workId = store.createWork('敵対検証作品');
      final folderId = store.createNode(workId, null, '本文', true);
      final doc1 = store.createNode(workId, folderId, '第1話', false);
      final doc2 = store.createNode(workId, folderId, '第2話', false);

      const base1 = '冒頭。\n「台詞A」\n中間にある《重要語》の行。\n「台詞B」\n末尾のアンカー箇所。\n';
      const prop1 = '冒頭。\n「台詞A改」\n中間にある《重要語》の行。\n「台詞B改」\n末尾のアンカー箇所。\n';
      const base2 = '第二話の冒頭。\n';
      const prop2 = '第二話の冒頭（改）。\n';

      // Attach anchors: one inside unchanged middle, one overlapping hunk 0, one after all hunks.
      final anchorMidStart = base1.indexOf('重要語');
      final anchorTailStart = base1.indexOf('アンカー箇所');
      final anchorHitStart = base1.indexOf('台詞A');
      final initialRefs = <ManuscriptReference>[
        (
          id: 'ref-hit',
          name: '台詞Aアンカー',
          target: null,
          range: (
            start: anchorHitStart,
            end: anchorHitStart + 3,
            anchor: '台詞A',
            status: DecorationStatus.active,
          ),
        ),
        (
          id: 'ref-mid',
          name: '重要語アンカー',
          target: null,
          range: (
            start: anchorMidStart,
            end: anchorMidStart + 3,
            anchor: '重要語',
            status: DecorationStatus.active,
          ),
        ),
        (
          id: 'ref-tail',
          name: '末尾アンカー',
          target: null,
          range: (
            start: anchorTailStart,
            end: anchorTailStart + 6,
            anchor: 'アンカー箇所',
            status: DecorationStatus.active,
          ),
        ),
      ];
      store.save(newId(), doc1, 0, base1, manuscriptReferences: initialRefs);
      store.save(newId(), doc2, 0, base2);
      // Seed legacy revision_decoration payload WITH leading U+FEFF BOM on doc1 rev 1.
      store.db.execute(
        'INSERT INTO revision_decoration(doc,rev,payload) VALUES(?,?,?)',
        [doc1, 1, '\uFEFF[{"kind":"legacy","note":"preserve-me"}]'],
      );
      store.close();

      // Create submitted change set with 2 edits + 1 create_document.
      final ps = SqliteProposalStore.openReadWrite(dbPath);
      ps.migrateProposalSchema(
        requestId: 'm1',
        sessionId: 's1',
        agentName: 'agent',
      );
      final csId =
          ps.createChangeSet(
            workId: workId,
            summary: '複数文書検証',
            sessionId: 's1',
            agentName: 'agent',
            requestId: 'cs1',
          )['change_set_id'] as String;
      final r1 = ps.readDocumentWithAudit(
        workId: workId,
        documentId: doc1,
        sessionId: 's1',
        agentName: 'agent',
        changeSetId: csId,
        requestId: 'r1',
      );
      final p1 =
          ps.addEditProposal(
            changeSetId: csId,
            baseIdentity: r1.slice.identity,
            proposedBody: prop1,
            rationale: 'doc1推敲',
            sessionId: 's1',
            agentName: 'agent',
            requestId: 'p1',
          )['proposal_id'] as String;
      final r2 = ps.readDocumentWithAudit(
        workId: workId,
        documentId: doc2,
        sessionId: 's1',
        agentName: 'agent',
        changeSetId: csId,
        requestId: 'r2',
      );
      final p2 =
          ps.addEditProposal(
            changeSetId: csId,
            baseIdentity: r2.slice.identity,
            proposedBody: prop2,
            rationale: 'doc2推敲',
            sessionId: 's1',
            agentName: 'agent',
            requestId: 'p2',
          )['proposal_id'] as String;
      final pCreate =
          ps.addCreateDocumentProposal(
            changeSetId: csId,
            parentFolderId: folderId,
            proposedTitle: '新規設定',
            proposedBody: '新規本文。\n',
            rationale: '新規追加',
            sessionId: 's1',
            agentName: 'agent',
            requestId: 'pc1',
          )['proposal_id'] as String;
      ps.submitChangeSet(
        changeSetId: csId,
        sessionId: 's1',
        agentName: 'agent',
        requestId: 'sub1',
      );
      ps.close();

      final s = Store.open(dbPath);
      addTearDown(s.close);
      final svc = AuthorReviewService(s);

      // C2: IME composing or dirty GUI snapshot must block apply.
      expect(
        () => svc.applyProposal(
          proposalId: p1,
          requestId: 'gui-ime-block',
          guiSnapshots: {
            doc1: GuiDocumentSnapshot(
              documentId: doc1,
              isOpen: true,
              composing: true,
              saving: false,
              dirty: false,
              failed: false,
              hasRecoveredDraft: false,
              baseRevision: 1,
              body: base1,
              bodyIsNull: false,
              references: initialRefs,
            ),
          },
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'IME_COMPOSING',
          ),
        ),
      );

      // C3: Batch failure on commit rolls back ALL documents atomically.
      expect(
        () => svc.applyChangeSetBatch(
          proposalIds: [p1, p2],
          requestIdPrefix: 'batch-fail',
          onBeforeCommit: () => throw StateError('simulated crash before commit'),
        ),
        throwsA(isA<StateError>()),
      );
      expect(s.document(doc1)['rev'], 1);
      expect(s.document(doc2)['rev'], 1);
      expect(svc.inspectChangeSet(csId).proposals.first.events, isEmpty);

      // H5: Partial apply hunk 0 only -> ref-hit becomes rangeLost, ref-mid & ref-tail shift exactly!
      final diff1 = svc.previewProposal(p1).diff!;
      final hunk0 = diff1.hunks[0].hunkId;
      final hunk1 = diff1.hunks[1].hunkId;
      final a1 = svc.applyProposal(
        proposalId: p1,
        requestId: 'apply-h0',
        selectedHunkIds: {hunk0},
      );
      final refsAfter = s.references.revision(doc1, a1.adoptedVersion!.revision);
      final mapAfter = {for (final r in refsAfter) r.id: r};
      expect(mapAfter['ref-hit']!.range.status, DecorationStatus.rangeLost);
      expect(mapAfter['ref-mid']!.range.status, DecorationStatus.active);
      expect(mapAfter['ref-mid']!.range.start, anchorMidStart + 1);
      expect(mapAfter['ref-tail']!.range.status, DecorationStatus.active);
      expect(mapAfter['ref-tail']!.range.start, anchorTailStart + 1);

      // H7: Idempotency replay returns same event; different payload throws IDEMPOTENCY_CONFLICT.
      final replay = svc.applyProposal(
        proposalId: p1,
        requestId: 'apply-h0',
        selectedHunkIds: {hunk0},
      );
      expect(replay.replayed, isTrue);
      expect(replay.eventId, a1.eventId);
      expect(
        () => svc.applyProposal(
          proposalId: p1,
          requestId: 'apply-h0',
          selectedHunkIds: {hunk1},
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'IDEMPOTENCY_CONFLICT',
          ),
        ),
      );

      // Undo restores exact references + legacy decoration payload!
      final u1 = svc.undoProposal(
        proposalId: p1,
        requestId: 'undo-h0',
        targetEventId: a1.eventId,
      );
      final refsRestored = s.references.revision(
        doc1,
        u1.adoptedVersion!.revision,
      );
      expect(refsRestored.length, 3);
      expect(
        refsRestored.firstWhere((r) => r.id == 'ref-hit').range.status,
        DecorationStatus.active,
      );
      final restoredDeco =
          (s.db
                      .select(
                        'SELECT char(1)||payload AS p FROM revision_decoration WHERE doc=? AND rev=?',
                        [doc1, u1.adoptedVersion!.revision],
                      )
                      .single['p']
                  as String)
              .substring(1);
      expect(restoredDeco, '\uFEFF[{"kind":"legacy","note":"preserve-me"}]');

      // C1: Apply h1 after undoing h0 -> stale Redo of h0 MUST be rejected!
      final a2 = svc.applyProposal(
        proposalId: p1,
        requestId: 'apply-h1',
        expectedEffectiveEventId: u1.eventId,
        selectedHunkIds: {hunk1},
      );
      expect(
        () => svc.redoProposal(
          proposalId: p1,
          requestId: 'stale-redo-h0',
          targetEventId: u1.eventId,
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'INVALID_TRANSITION',
          ),
        ),
      );

      // C1: Manual edit after Apply -> Undo MUST stop with UNDO_BODY_CONFLICT,
      // and Reject MUST still be blocked (cannot reject while applied).
      s.save(
        newId(),
        doc1,
        a2.adoptedVersion!.revision,
        '${a2.adoptedVersion!.body!}手動追記。\n',
        manuscriptReferences: a2.adoptedVersion!.references,
      );
      expect(
        () => svc.undoProposal(
          proposalId: p1,
          requestId: 'undo-after-manual-edit',
          targetEventId: a2.eventId,
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'UNDO_BODY_CONFLICT',
          ),
        ),
      );
      svc.recordConflictBlocked(
        proposalId: p1,
        conflictCode: 'UNDO_BODY_CONFLICT',
        message: '手動追記あり',
      );
      expect(
        () => svc.rejectProposal(
          proposalId: p1,
          requestId: 'illegal-reject-after-conflict',
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'INVALID_TRANSITION',
          ),
        ),
      );

      // H6: create_document Apply -> draft backlink from doc2 -> Undo MUST stop with BACKLINK_CONFLICT.
      final c1 = svc.applyProposal(
        proposalId: pCreate,
        requestId: 'apply-create-h6',
      );
      s.keepDraft(
        'draft-backlink',
        doc2,
        1,
        base2,
        manuscriptReferences: [
          (
            id: 'link-to-created',
            name: null,
            target: (
              document: c1.createdDocumentId!,
              anchor: null,
              project: null,
            ),
            range: (
              start: 0,
              end: 3,
              anchor: '第二話',
              status: DecorationStatus.active,
            ),
          ),
        ],
      );
      expect(
        () => svc.undoProposal(
          proposalId: pCreate,
          requestId: 'undo-draft-backlink-create',
          targetEventId: c1.eventId,
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'BACKLINK_CONFLICT',
          ),
        ),
      );
      s.db.execute('DELETE FROM drafts WHERE id=?', ['draft-backlink']);

      // H6: create_document rename -> Undo MUST stop with UNDO_NODE_CONFLICT.
      s.renameNode(c1.createdDocumentId!, '作者が改名した設定');
      expect(
        () => svc.undoProposal(
          proposalId: pCreate,
          requestId: 'undo-renamed-create',
          targetEventId: c1.eventId,
        ),
        throwsA(
          isA<AuthorReviewException>().having(
            (e) => e.code,
            'code',
            'UNDO_NODE_CONFLICT',
          ),
        ),
      );

      // H7: Tampering only selected_hunks_json in author_proposal_states MUST trigger HISTORY_INCONSISTENT.
      s.db.execute(
        "UPDATE author_proposal_states SET selected_hunks_json='{\"tampered\":true}' WHERE proposal_id=?",
        [p1],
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

      // C2: adoptAuthorReviewVersion clears local text Undo stack.
      final manuscript = Manuscript(s, doc2);
      addTearDown(manuscript.dispose);
      manuscript.controller.text = '仮入力';
      expect(manuscript.canUndo, isTrue);
      manuscript.adoptAuthorReviewVersion((
        revision: 2,
        body: prop2,
        references: const [],
      ));
      expect(manuscript.canUndo, isFalse);
      expect(manuscript.canRedo, isFalse);
      expect(manuscript.dirty, isFalse);
      expect(manuscript.controller.text, prop2);
    },
  );

  test(
    'Unicode, BOM, double BOM, CRLF/CR/LF, repeated strings, long no-newline, and 120k partial apply',
    () {
      // Double BOM + CRLF + CR + LF + emoji + combining + Korean + RTL + repeated lines.
      const base =
          '\uFEFF\uFEFF冒頭行\r\n'
          '同じ台詞「はい」\r'
          '한국어와 👨‍👩‍👧‍👦 と か\u3099 と مرحبا\n'
          '同じ台詞「はい」\r\n'
          '不変の中間行。\n'
          '｜漢字《かんじ》と《《傍点》》の行。\n';
      const prop =
          '\uFEFF\uFEFF冒頭行\r\n'
          '同じ台詞「はい！」\r'
          '한국어와 👨‍👩‍👧‍👦 と か\u3099 と مرحبا\n'
          '同じ台詞「いいえ」\r\n'
          '不変の中間行。\n'
          '漢字と《《傍点》》の行。\n';

      final diff = computeAuthorDiff(base, prop);
      expect(diff.partialApplySupported, isTrue);
      expect(diff.hunks.length, 3);

      // Select ONLY the second repeated line (hunk 1): first repeated line MUST stay exact!
      final partial = buildPartialApplyResult(
        diff: diff,
        selectedHunkIds: {diff.hunks[1].hunkId},
        baseReferences: const [],
      );
      expect(
        partial.resultBody,
        '\uFEFF\uFEFF冒頭行\r\n'
        '同じ台詞「はい」\r'
        '한국어와 👨‍👩‍👧‍👦 と か\u3099 と مرحبا\n'
        '同じ台詞「いいえ」\r\n'
        '不変の中間行。\n'
        '｜漢字《かんじ》と《《傍点》》の行。\n',
      );
      // Full select reproduces proposedBody byte-for-byte.
      final full = buildPartialApplyResult(
        diff: diff,
        selectedHunkIds: {for (final h in diff.hunks) h.hunkId},
        baseReferences: const [],
      );
      expect(full.resultBody, prop);
      expect(full.notationImpact.lostValidNotationCount, greaterThan(0));

      // Long no-newline text (> 4000 chars) subdivides safely.
      final noNewlineBase = List.generate(
        400,
        (i) => '第${i + 1}文の描写が続く。',
      ).join();
      final noNewlineProp = noNewlineBase.replaceFirst(
        '第100文の描写が続く。',
        '第100文の描写を推敲した。',
      );
      final noNewlineDiff = computeAuthorDiff(noNewlineBase, noNewlineProp);
      expect(noNewlineDiff.subdividedLongLines, isTrue);
      expect(noNewlineDiff.hunks.length, 1);
      final noNewlineBuilt = buildPartialApplyResult(
        diff: noNewlineDiff,
        selectedHunkIds: {noNewlineDiff.hunks.single.hunkId},
        baseReferences: const [],
      );
      expect(noNewlineBuilt.resultBody, noNewlineProp);

      // 120k+ UTF-16 manuscript diff & partial apply performance and exactness.
      final lines = List.generate(
        3000,
        (i) => '第${i + 1}段落：静かな夜にペンを走らせる主人公の記録である。0123456789\n',
      );
      final longBase = lines.join();
      expect(longBase.length, greaterThan(120000));
      final modified = [...lines];
      modified[10] = '第11段落：静かな夜に万年筆を走らせる主人公の記録である。0123456789\n';
      modified[2500] = '第2501段落：明け方に万年筆を置いた主人公の記録である。0123456789\n';
      final longProp = modified.join();

      final sw = Stopwatch()..start();
      final longDiff = computeAuthorDiff(longBase, longProp);
      final longBuild = buildPartialApplyResult(
        diff: longDiff,
        selectedHunkIds: {longDiff.hunks.first.hunkId},
        baseReferences: const [],
      );
      sw.stop();
      expect(longDiff.hunks.length, 2);
      expect(longBuild.resultBody.contains('第11段落：静かな夜に万年筆'), isTrue);
      expect(longBuild.resultBody.contains('第2501段落：静かな夜にペン'), isTrue);
      expect(sw.elapsedMilliseconds, lessThan(2000));
    },
  );

  test(
    'editor_project v3 -> v4 migration, ZIP inventory round-trip, and AI CLI privilege boundary',
    () async {
      final dir = Directory.systemTemp.createTempSync('stage24-project-');
      addTearDown(() => dir.deleteSync(recursive: true));

      final workLegacy = File.fromUri(dir.uri.resolve('work.db'));
      final legacyStore = Store.open(workLegacy.path, create: true);
      final workId = legacyStore.createWork('プロジェクト作品');
      final docId = legacyStore.createNode(workId, null, '第1章', false);
      final folderId = legacyStore.createNode(workId, null, '資料', true);
      legacyStore.save(newId(), docId, 0, '\uFEFF本文A。\n本文B。\n');
      final legacyDb = File.fromUri(dir.uri.resolve('source.db'));
      await legacyStore.export(legacyDb);
      legacyStore.close();

      final publishRoot = Directory.fromUri(dir.uri.resolve('pub/'))..createSync();
      final pubOpId = newId();
      final published = await publishSyntheticMigration(
        legacyDb,
        publishRoot,
        library: newId(),
        operation: pubOpId,
      );
      expect(published.passed, isTrue, reason: published.issues.toString());
      final catalog = await rebuildSyntheticCatalog(publishRoot);
      final projectId = catalog.projects.single.project;
      final archive = await buildMigratedProjectExchange(
        publishRoot,
        operation: pubOpId,
        project: projectId,
      );
      final workspace = Directory.fromUri(dir.uri.resolve('ws/'))..createSync();
      await provisionSyntheticEditorProject(workspace, archive);
      final projectDbPath = File.fromUri(
        workspace.uri.resolve('editor-projects/$projectId/project.sqlite'),
      ).path;

      final projectStore = openSyntheticEditorProject(workspace, projectId);
      final ticketBeforeAi =
          projectStore.db
                  .select('SELECT ticket FROM editor_state WHERE slot=1')
                  .single['ticket']
              as int;
      projectStore.close();

      // AI CLI migrates v2 -> v3 and submits a proposal: ticket MUST NOT move!
      final seeded = _seedSubmittedProposals(
        dbPath: projectDbPath,
        workId: workId,
        docId: docId,
        parentFolderId: folderId,
        proposedEditBody: '\uFEFF本文A改。\n本文B。\n',
        createTitle: '世界観メモ',
        createBody: 'メモ本文。\n',
      );

      final psCheck = openSyntheticEditorProject(workspace, projectId);
      final ticketAfterAi =
          psCheck.db
                  .select('SELECT ticket FROM editor_state WHERE slot=1')
                  .single['ticket']
              as int;
      expect(ticketAfterAi, ticketBeforeAi);

      // Author migrates v3 -> v4 and applies: ticket advances cleanly.
      final svc = AuthorReviewService(psCheck);
      svc.migrateAuthorReviewSchema();
      expect(svc.currentSchemaVersion, editorProjectAuthorReviewVersion);
      final applyRes = svc.applyProposal(
        proposalId: seeded.editProposalId,
        requestId: 'proj-apply-1',
      );
      expect(applyRes.state, AuthorProposalState.appliedUnconfirmed);
      final ticketAfterAuthor =
          psCheck.db
                  .select('SELECT ticket FROM editor_state WHERE slot=1')
                  .single['ticket']
              as int;
      expect(ticketAfterAuthor, greaterThan(ticketAfterAi));
      psCheck.close();

      // Export v4 editor_project ZIP and import into a fresh workspace!
      final exportZip = await buildEditedProjectExchange(workspace, projectId);
      final inv1 = inventorySyntheticEditorProject(workspace, projectId);
      expect(inv1.counts['author_proposal_events'], 1);
      expect(inv1.counts['author_proposal_states'], 1);

      final workspace2 = Directory('${dir.path}/ws2')..createSync();
      final imported = await importEditorProjectExchangeStream(
        workspace2,
        Stream.value(exportZip.bytes),
      );
      expect(imported.project?.project, projectId);
      final inv2 = inventorySyntheticEditorProject(workspace2, projectId);
      expect(inv2.sha256, inv1.sha256);

      // AI CLI must reject author-only command names and cannot mutate author_* tables.
      for (final forbidden in const [
        'apply_proposal',
        'reject_proposal',
        'undo_proposal',
        'redo_proposal',
        'confirm_proposal',
      ]) {
        final code = await runWorkCli(
          [forbidden, '--target', projectDbPath],
          out: StringBuffer(),
          err: StringBuffer(),
        );
        expect(code, isNot(0));
      }

      // Stage 23 AI CLI can still read/submit new proposals on v4 without touching author_* or ticket.
      final dbCheck = sqlite3.open(projectDbPath);
      final beforeTicket =
          dbCheck
                  .select('SELECT ticket FROM editor_state WHERE slot=1')
                  .single['ticket']
              as int;
      dbCheck.close();
      final ps2 = SqliteProposalStore.openReadWrite(projectDbPath);
      final cs2 = ps2.createChangeSet(
        workId: workId,
        summary: 'v4互換AI追加案',
        sessionId: 's2',
        agentName: 'agent2',
        requestId: 'cs-v4-compat',
      );
      expect(cs2['change_set_id'], isNotNull);
      ps2.close();
      final dbCheck2 = sqlite3.open(projectDbPath);
      final afterTicket =
          dbCheck2
                  .select('SELECT ticket FROM editor_state WHERE slot=1')
                  .single['ticket']
              as int;
      dbCheck2.close();
      expect(afterTicket, beforeTicket);
    },
  );

  testWidgets(
    'GUI widget test: Desk opens AuthorReviewScreen, partial apply syncs editor, Undo/Redo/Confirm work',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dir = Directory.systemTemp.createTempSync('stage24-gui-');
      addTearDown(() => dir.deleteSync(recursive: true));

      final library = await Library.start(dir);
      addTearDown(library.close);
      final workId = library.store.createWork('GUI検証作品');
      final folderId = library.store.createNode(workId, null, '設定', true);
      final docId = library.store.createNode(workId, null, '第1話', false);
      const baseText = '一行目。\n二行目。\n三行目。\n';
      const propText = '一行目改。\n二行目。\n三行目改。\n';
      library.store.save(newId(), docId, 0, baseText);
      library.store.setRecentDocument(workId, docId);
      final dbFile = library.at(library.filename).path;

      _seedSubmittedProposals(
        dbPath: dbFile,
        workId: workId,
        docId: docId,
        parentFolderId: folderId,
        proposedEditBody: propText,
        createTitle: 'キャラ設定',
        createBody: '新規キャラ本文。\n',
      );

      await tester.pumpWidget(NovelApp(library));
      await tester.pumpAndSettle();

      // Open AI変更案 screen via AppBar icon button.
      await tester.tap(find.byTooltip('AI変更案'));
      await tester.pumpAndSettle();

      expect(find.byType(AuthorReviewScreen), findsOneWidget);
      expect(find.text('第24工程テスト変更セット'), findsOneWidget);

      // Explicitly select the edit proposal for 第1話.
      await tester.tap(find.text('第1話').first);
      await tester.pumpAndSettle();

      // Uncheck the second hunk checkbox so only hunk 0 is applied.
      final secondCheckbox = find.byKey(const ValueKey('hunk-checkbox-1'));
      expect(secondCheckbox, findsOneWidget);
      await tester.tap(secondCheckbox);
      await tester.pumpAndSettle();

      // Apply selected partial hunk.
      await tester.tap(find.textContaining('選択部分を適用'));
      await tester.pumpAndSettle();
      expect(library.store.document(docId)['body'], '一行目改。\n二行目。\n三行目。\n');

      // Undo via GUI button.
      await tester.tap(find.text('適用を取消 (Undo)'));
      await tester.pumpAndSettle();
      expect(library.store.document(docId)['body'], baseText);

      // Redo via GUI button.
      await tester.tap(find.text('再適用 (Redo)'));
      await tester.pumpAndSettle();
      expect(library.store.document(docId)['body'], '一行目改。\n二行目。\n三行目。\n');

      // Confirm via GUI button.
      await tester.tap(find.text('判断を確定'));
      await tester.pumpAndSettle();
      expect(find.text('適用済み・確定'), findsWidgets);

      // Close review screen and verify Desk editor text is synchronized!
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('一行目改。'), findsOneWidget);

      library.close();
    },
  );
}
