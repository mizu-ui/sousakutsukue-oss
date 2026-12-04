import 'dart:io';

// The bundled Material library is available in the pinned offline Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/author_diff.dart';
import 'package:mvp/author_review_panel.dart';
import 'package:mvp/author_review_preview.dart';
import 'package:mvp/author_review_service.dart';
import 'package:mvp/store.dart';
import 'package:mvp/work_proposal_store.dart';

Directory _tempDir(String prefix) =>
    Directory.systemTemp.createTempSync('stage24_preview_${prefix}_');

({
  Store store,
  String dbPath,
  String workId,
  String docId,
  String changeSetId,
  String proposalId,
})
_createSyntheticReviewCase({
  required Directory dir,
  required String baseBody,
  required String proposedBody,
  bool isCreateDocument = false,
}) {
  final dbPath = '${dir.path}${Platform.pathSeparator}preview.db';
  final store = Store.open(dbPath, create: true);
  final String workId;
  final String docId;
  try {
    workId = store.createWork('隔離合成作品');
    docId = store.createNode(workId, null, '第1話', false);
    store.save('preview-init', docId, 0, baseBody);
  } finally {
    store.close();
  }

  final propStore = SqliteProposalStore.openReadWrite(dbPath);
  try {
    propStore.migrateProposalSchema(
      requestId: 'req-mig',
      sessionId: 'sess-1',
      agentName: 'neon',
    );
    final cs = propStore.createChangeSet(
      workId: workId,
      requestId: 'req-cs',
      sessionId: 'sess-1',
      agentName: 'neon',
      summary: 'プレビュー行番号・ジャンプ試験',
    );
    final csId = cs['change_set_id'] as String;
    final String proposalId;
    if (isCreateDocument) {
      final p = propStore.addCreateDocumentProposal(
        changeSetId: csId,
        requestId: 'req-create',
        sessionId: 'sess-1',
        agentName: 'neon',
        proposedTitle: '新規章',
        rationale: '新規文書プレビュー試験',
        proposedBody: proposedBody,
      );
      proposalId = p['proposal_id'] as String;
    } else {
      final read = propStore.readDocumentWithAudit(
        workId: workId,
        documentId: docId,
        sessionId: 'sess-1',
        agentName: 'neon',
        changeSetId: csId,
        requestId: 'req-read',
      );
      final p = propStore.addEditProposal(
        changeSetId: csId,
        requestId: 'req-edit',
        sessionId: 'sess-1',
        agentName: 'neon',
        rationale: '差分ジャンプ試験',
        baseIdentity: read.slice.identity,
        proposedBody: proposedBody,
      );
      proposalId = p['proposal_id'] as String;
    }
    propStore.submitChangeSet(
      changeSetId: csId,
      requestId: 'req-sub',
      sessionId: 'sess-1',
      agentName: 'neon',
    );

    final reopened = Store.open(dbPath);
    AuthorReviewService(reopened).migrateAuthorReviewSchema();
    return (
      store: reopened,
      dbPath: dbPath,
      workId: workId,
      docId: docId,
      changeSetId: csId,
      proposalId: proposalId,
    );
  } finally {
    propStore.close();
  }
}

void main() {
  group('Deterministic PreviewHunkRange & line mapping', () {
    test('CRLF, CR, LF line starts and hunk ranges are exact', () {
      for (final nl in ['\n', '\r\n', '\r']) {
        final base = [
          '1行目',
          '2行目・原文',
          '3行目',
          '4行目・原文',
          '5行目',
        ].join(nl);
        final proposed = [
          '1行目',
          '2行目・修正A',
          '2行目・追加B',
          '2行目・追加C',
          '3行目',
          '4行目・修正D',
          '5行目',
        ].join(nl);

        final diff = computeAuthorDiff(base, proposed);
        expect(diff.hunks.length, 2);

        // Full apply: hunk 1 adds 2 lines, shifting hunk 2 from line 4 -> line 6.
        final full = buildPartialApplyResult(
          diff: diff,
          selectedHunkIds: {for (final h in diff.hunks) h.hunkId},
          baseReferences: const [],
        );
        expect(full.resultBody, proposed);
        expect(full.resultBodySha256, sha256OfUtf8(proposed));
        final r0 = full.hunkRanges[diff.hunks[0].hunkId]!;
        final r1 = full.hunkRanges[diff.hunks[1].hunkId]!;
        expect(r0.isSelected, isTrue);
        expect(r0.resultLineStart, 2);
        expect(r0.resultLineEnd, 4);
        expect(
          full.resultBody.substring(r0.resultStart, r0.resultEnd),
          diff.hunks[0].proposedText,
        );
        expect(r1.isSelected, isTrue);
        expect(r1.resultLineStart, 6);
        expect(r1.resultLineEnd, 6);
        expect(
          full.resultBody.substring(r1.resultStart, r1.resultEnd),
          diff.hunks[1].proposedText,
        );

        // Partial apply: only hunk 2 selected -> hunk 1 kept at line 2, hunk 2 at line 4.
        final partial = buildPartialApplyResult(
          diff: diff,
          selectedHunkIds: {diff.hunks[1].hunkId},
          baseReferences: const [],
        );
        final p0 = partial.hunkRanges[diff.hunks[0].hunkId]!;
        final p1 = partial.hunkRanges[diff.hunks[1].hunkId]!;
        expect(p0.isSelected, isFalse);
        expect(p0.resultLineStart, 2);
        expect(
          partial.resultBody.substring(p0.resultStart, p0.resultEnd),
          diff.hunks[0].baseText,
        );
        expect(p1.isSelected, isTrue);
        expect(p1.resultLineStart, 4);
        expect(
          partial.resultBody.substring(p1.resultStart, p1.resultEnd),
          diff.hunks[1].proposedText,
        );
      }
    });

    test('repeated identical lines jump to distinct deterministic offsets', () {
      final baseLines = List<String>.generate(30, (_) => '繰り返し段落。');
      final propLines = List<String>.from(baseLines);
      propLines[3] = '繰り返し段落。（変更A）';
      propLines[22] = '繰り返し段落。（変更B）';

      final diff = computeAuthorDiff(
        baseLines.join('\n'),
        propLines.join('\n'),
      );
      expect(diff.hunks.length, 2);

      final build = buildPartialApplyResult(
        diff: diff,
        selectedHunkIds: {diff.hunks[0].hunkId},
        baseReferences: const [],
      );
      final r0 = build.hunkRanges[diff.hunks[0].hunkId]!;
      final r1 = build.hunkRanges[diff.hunks[1].hunkId]!;
      expect(r0.resultLineStart, 4);
      expect(r1.isSelected, isFalse);
      expect(
        build.resultBody.substring(r1.resultStart, r1.resultEnd),
        diff.hunks[1].baseText,
      );
      expect(r0.resultStart, lessThan(r1.resultStart));
      expect(r1.resultLineStart, greaterThanOrEqualTo(22));
    });

    test('delete-only hunk produces exact zero-length boundary range', () {
      const base = '1行目\n削除される行A\n削除される行B\n4行目\n5行目';
      const proposed = '1行目\n4行目\n5行目';
      final diff = computeAuthorDiff(base, proposed);
      expect(diff.hunks.length, 1);
      expect(diff.hunks.single.kind, DiffHunkKind.delete);

      final build = buildPartialApplyResult(
        diff: diff,
        selectedHunkIds: {diff.hunks.single.hunkId},
        baseReferences: const [],
      );
      final r = build.hunkRanges[diff.hunks.single.hunkId]!;
      expect(r.isBoundaryOnly, isTrue);
      expect(r.resultStart, '1行目\n'.length);
      expect(r.resultEnd, r.resultStart);
      expect(r.resultLineStart, 2);
      expect(r.resultLineEnd, 2);
    });

    test('Japanese, Korean, emoji ZWJ, and NFD combining characters preserve exact offsets & SHA-256', () {
      const base = '日本語の冒頭\n한국어 문장입니다\n絵文字👨‍👩‍👧‍👦と結合文字e\u0301の行\n末尾行';
      const proposed =
          '日本語の冒頭\n한국어 수정된 문장입니다\n絵文字👨‍👩‍👧‍👦と結合文字e\u0301の行\n末尾行・改訂🎉';
      final diff = computeAuthorDiff(base, proposed);
      expect(diff.hunks.length, 2);

      final build = buildPartialApplyResult(
        diff: diff,
        selectedHunkIds: {for (final h in diff.hunks) h.hunkId},
        baseReferences: const [],
      );
      expect(build.resultBody, proposed);
      expect(build.resultBodySha256, sha256OfUtf8(proposed));
      final r0 = build.hunkRanges[diff.hunks[0].hunkId]!;
      final r1 = build.hunkRanges[diff.hunks[1].hunkId]!;
      expect(r0.resultLineStart, 2);
      expect(r1.resultLineStart, 4);
      expect(
        build.resultBody.substring(r0.resultStart, r0.resultEnd),
        diff.hunks[0].proposedText,
      );
      expect(
        build.resultBody.substring(r1.resultStart, r1.resultEnd),
        diff.hunks[1].proposedText,
      );
    });

    test('120k+ UTF-16 manuscript computes hunkRanges fast and preserves exact SHA-256', () {
      final baseLines = List<String>.generate(
        2800,
        (i) => '第${i + 1}行：これは十二万文字以上の長文原稿を模擬した隔離合成テキストの本文サンプルです。',
      );
      final propLines = List<String>.from(baseLines);
      propLines.insertAll(10, List<String>.generate(40, (i) => '前方追加行${i + 1}'));
      propLines[2740] = '後半変更行：ここへ正確にジャンプできること。';

      final base = baseLines.join('\n');
      final proposed = propLines.join('\n');
      expect(base.length, greaterThan(120000));
      expect(proposed.length, greaterThan(120000));

      final sw = Stopwatch()..start();
      final diff = computeAuthorDiff(base, proposed);
      final build = buildPartialApplyResult(
        diff: diff,
        selectedHunkIds: {for (final h in diff.hunks) h.hunkId},
        baseReferences: const [],
      );
      sw.stop();

      expect(diff.hunks.length, 2);
      expect(build.resultBody, proposed);
      expect(build.resultBodySha256, sha256OfUtf8(proposed));
      expect(build.hunkRanges[diff.hunks[0].hunkId]!.resultLineStart, 11);
      expect(build.hunkRanges[diff.hunks[1].hunkId]!.resultLineStart, 2741);
      expect(sw.elapsedMilliseconds, lessThan(5000));
    });
  });

  group('AuthorReviewPreview & AuthorReviewScreen widget tests', () {
    testWidgets(
      'short text, wrapped lines, selection/copy preservation, dark & light themes',
      (tester) async {
        const body =
            '1行目の短い文。\n'
            '2行目は非常に長い折り返しテスト用の日本語文章であり、狭いビューポート幅で必ず複数行に折り返されるように十分な長さを持たせています。折り返し行には行番号が付かず、次の論理行である3行目の位置が下にずれて正確に表示されます。\n'
            '3行目の文。';

        for (final brightness in [Brightness.light, Brightness.dark]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xff44685d),
                  brightness: brightness,
                ),
              ),
              home: Scaffold(
                body: SizedBox(
                  width: 320,
                  height: 360,
                  child: const AuthorReviewPreview(body: body),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(const ValueKey('preview-line-gutter')), findsOneWidget);
          expect(find.text('現在 1行目 / 全3行'), findsOneWidget);

          final editableWidget = tester.widget<EditableText>(
            find.byType(EditableText),
          );
          expect(editableWidget.readOnly, isTrue);
          expect(editableWidget.enableInteractiveSelection, isTrue);
          // Body text itself must never have line numbers injected.
          expect(editableWidget.controller.text, body);

          // Verify line 2 wrapped so line 3's Y coordinate is significantly below line 2.
          final previewState = tester.state<AuthorReviewPreviewState>(
            find.byType(AuthorReviewPreview),
          );
          final render = previewState.renderEditable!;
          final rectLine2 = render.getLocalRectForCaret(
            TextPosition(offset: previewState.lineStarts[1]),
          );
          final rectLine3 = render.getLocalRectForCaret(
            TextPosition(offset: previewState.lineStarts[2]),
          );
          expect(
            rectLine3.top - rectLine2.top,
            greaterThan(render.preferredLineHeight * 1.8),
          );

          // Verify interactive text selection works without mutating body.
          editableWidget.controller.selection = const TextSelection(
            baseOffset: 0,
            extentOffset: 7,
          );
          await tester.pump();
          expect(
            editableWidget.controller.selection.textInside(
              editableWidget.controller.text,
            ),
            '1行目の短い文',
          );
        }
      },
    );

    testWidgets(
      'jump from Hunk #1, Hunk #2 after large forward insertion, unselected hunk, and dynamic recalculation after checkbox toggle',
      (tester) async {
        final dir = _tempDir('jump_flow');
        addTearDown(() => dir.deleteSync(recursive: true));

        final baseLines = List<String>.generate(
          90,
          (i) => '基準行${i + 1}：本文の通常テキスト。',
        );
        final propLines = List<String>.from(baseLines);
        // Hunk #1 at line 3: insert 35 lines (massive forward shift)
        propLines.insertAll(
          2,
          List<String>.generate(35, (i) => '前方大量追加行${i + 1}'),
        );
        // Hunk #2 near bottom (base line 80 -> proposed line 115)
        propLines[79 + 35] = '後半変更箇所：ここへジャンプして画面内に表示されること。';
        // Hunk #3 delete-only at bottom (base line 88)
        propLines.removeAt(87 + 35);

        final baseBody = baseLines.join('\n');
        final proposedBody = propLines.join('\n');

        final env = _createSyntheticReviewCase(
          dir: dir,
          baseBody: baseBody,
          proposedBody: proposedBody,
        );
        addTearDown(env.store.close);

        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            home: AuthorReviewScreen(
              store: env.store,
              workId: env.workId,
              captureGuiSnapshots: () => const {},
              onAuthorCommitted: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Select all hunks first so Hunk #1 (+35 lines), Hunk #2, and Hunk #3 are adopted.
        await tester.tap(find.text('全変更を選択'));
        await tester.pumpAndSettle();

        final diffListScrollable = find
            .descendant(
              of: find.byKey(const ValueKey('diff-hunks-list')),
              matching: find.byType(Scrollable),
            )
            .first;

        // 1. Jump from Hunk #2 (index 1) while Hunk #1 (+35 lines) IS selected -> line 115.
        final jumpHunk2 = find.byKey(const ValueKey('hunk-jump-1'));
        await tester.scrollUntilVisible(
          jumpHunk2,
          200,
          scrollable: diffListScrollable,
        );
        await tester.ensureVisible(jumpHunk2);
        await tester.pumpAndSettle();
        await tester.tap(jumpHunk2);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('preview-jump-banner')), findsOneWidget);
        final bannerText1 = tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const ValueKey('preview-jump-banner')),
                matching: find.byType(Text),
              ),
            )
            .data;
        expect(bannerText1, contains('変更 #2（採用）· 行 115'));
        expect(find.byKey(const ValueKey('preview-highlight-overlay')), findsOneWidget);

        // Verify the jumped target offset is ACTUALLY inside the visible viewport!
        final previewState = tester.state<AuthorReviewPreviewState>(
          find.byType(AuthorReviewPreview),
        );
        expect(previewState.scrollController.offset, greaterThan(0));
        final render1 = previewState.renderEditable!;
        final targetOffset1 = previewState.lineStarts[114];
        final caret1 = render1.getLocalRectForCaret(
          TextPosition(offset: targetOffset1),
        );
        expect(caret1.top, greaterThanOrEqualTo(0));
        expect(
          caret1.bottom,
          lessThanOrEqualTo(previewState.scrollController.position.viewportDimension),
        );

        // 2. Switch back to Diff tab, uncheck Hunk #1 (removes the +35 lines) AND uncheck Hunk #2!
        await tester.tap(find.text('差分と部分採用'));
        await tester.pumpAndSettle();

        final cb0 = find.byKey(const ValueKey('hunk-checkbox-0'));
        await tester.scrollUntilVisible(
          cb0,
          -200,
          scrollable: diffListScrollable,
        );
        await tester.ensureVisible(cb0);
        await tester.pumpAndSettle();
        await tester.tap(cb0);
        await tester.pumpAndSettle();

        final cb1 = find.byKey(const ValueKey('hunk-checkbox-1'));
        await tester.scrollUntilVisible(
          cb1,
          200,
          scrollable: diffListScrollable,
        );
        await tester.ensureVisible(cb1);
        await tester.pumpAndSettle();
        await tester.tap(cb1);
        await tester.pumpAndSettle();

        // Jump from unselected Hunk #2 -> must now target ORIGINAL line 80 with 「未採用・原文保持」!
        await tester.ensureVisible(find.byKey(const ValueKey('hunk-jump-1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('hunk-jump-1')));
        await tester.pumpAndSettle();

        expect(find.textContaining('変更 #2（未採用・原文保持）· 行 80'), findsOneWidget);
        final previewState2 = tester.state<AuthorReviewPreviewState>(
          find.byType(AuthorReviewPreview),
        );
        final render2 = previewState2.renderEditable!;
        final caret2 = render2.getLocalRectForCaret(
          TextPosition(offset: previewState2.lineStarts[79]),
        );
        expect(caret2.top, greaterThanOrEqualTo(0));
        expect(
          caret2.bottom,
          lessThanOrEqualTo(previewState2.scrollController.position.viewportDimension),
        );

        // 3. Jump from Hunk #3 (delete-only, still selected) -> 「削除境界」 at line 88!
        await tester.tap(find.text('差分と部分採用'));
        await tester.pumpAndSettle();
        final jumpHunk3 = find.byKey(const ValueKey('hunk-jump-2'));
        await tester.scrollUntilVisible(
          jumpHunk3,
          200,
          scrollable: diffListScrollable,
        );
        await tester.ensureVisible(jumpHunk3);
        await tester.pumpAndSettle();
        await tester.tap(jumpHunk3);
        await tester.pumpAndSettle();
        expect(find.textContaining('変更 #3（削除境界）· 行 88'), findsOneWidget);
      },
    );

    testWidgets('create_document proposal also displays preview line numbers', (
      tester,
    ) async {
      final dir = _tempDir('create_doc');
      addTearDown(() => dir.deleteSync(recursive: true));

      const newBody = '新規文書1行目\n新規文書2行目\n新規文書3行目\n新規文書4行目';
      final env = _createSyntheticReviewCase(
        dir: dir,
        baseBody: '既存文書',
        proposedBody: newBody,
        isCreateDocument: true,
      );
      addTearDown(env.store.close);

      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: AuthorReviewScreen(
            store: env.store,
            workId: env.workId,
            captureGuiSnapshots: () => const {},
            onAuthorCommitted: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('完成本文プレビュー・影響'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('preview-line-gutter')), findsOneWidget);
      expect(find.text('現在 1行目 / 全4行'), findsOneWidget);
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.controller.text, newBody);
    });
  });
}
