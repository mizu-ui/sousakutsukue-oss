import 'dart:io';

import 'package:mvp/library.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/store.dart';
import 'package:mvp/work_proposal_store.dart';

/// Generates an isolated synthetic library directory for Stage 24 manual
/// author acceptance testing. Never touches real user data.
///
/// Usage:
///   dart run tool/seed_stage24_manual_eval.dart <output-library-dir>
Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart run tool/seed_stage24_manual_eval.dart <output-library-dir>',
    );
    exitCode = 2;
    return;
  }
  final outDir = Directory(args.first);
  if (outDir.existsSync()) {
    outDir.deleteSync(recursive: true);
  }
  outDir.createSync(recursive: true);

  final library = await Library.start(outDir);
  final store = library.store;
  final dbPath = library.at(library.filename).path;

  final workId = store.createWork('創作机 第24工程・操作確認用');
  final nodes = store.nodes(workId);
  String folderId(String name) =>
      nodes.firstWhere((n) => n['kind'] == 'folder' && n['name'] == name)['id']
          as String;

  final bodyFolder = folderId('本文');
  final charFolder = folderId('登場人物');
  final worldFolder = folderId('世界観');
  final foreshadowFolder = folderId('伏線・情報開示');

  // 1. 第1話：台詞や描写の変更案
  final ep1Id = store.createNode(workId, bodyFolder, '第1話：夜明けの港', false);
  const ep1Base =
      '霧の立ち込める港に、一隻の連絡船が近づいていた。\n'
      '「遅かったな」とミナトは呟いた。\n'
      '石畳は潮風で湿り、街灯の明かりを鈍く反射している。\n'
      'ポケットの中で古い懐中時計が静かに秒を刻んでいた。\n'
      '彼はコートの襟を立て、桟橋の先端へと歩き出した。\n';
  const ep1Prop =
      '濃霧の立ち込める港に、一隻の白い連絡船がゆっくりと近づいていた。\n'
      '「ずいぶん遅かったな」とミナトは低く呟いた。\n'
      '石畳は潮風で湿り、街灯の明かりを鈍く反射している。\n'
      'ポケットの中で銀の懐中時計が静かに秒を刻んでいた。\n'
      '彼はコートの襟を立て、桟橋の先端へと歩き出した。\n';
  store.save(newId(), ep1Id, 0, ep1Base);

  // 2. 第2話：複数段落の変更案
  final ep2Id = store.createNode(workId, bodyFolder, '第2話：図書館の鍵', false);
  const ep2Base =
      '旧市街の図書館は、午後五時になると重い木扉を閉ざす。\n'
      '司書のカエデは書庫の奥で一冊の台帳を調べていた。\n'
      'そこには十年前の寄贈者一覧が記されている。\n'
      'ページの下端に、鉛筆で書かれた小さなメモが残っていた。\n'
      '「時計塔の地下室を確認せよ」とだけ読めた。\n';
  const ep2Prop =
      '旧市街の石造りの図書館は、午後五時になると重い樫の木扉を閉ざす。\n'
      '司書のカエデは薄暗い書庫の奥で、革表紙の台帳を丹念に調べていた。\n'
      'そこには十年前の寄贈者一覧が記されている。\n'
      'ページの下端に、細い鉛筆で書かれた小さなメモが残っていた。\n'
      '「時計塔の地下室を必ず確認せよ」とだけ読めた。\n';
  store.save(newId(), ep2Id, 0, ep2Base);

  // 3. 世界観設定：部分採用に適した4箇所の独立変更案
  final worldId = store.createNode(workId, worldFolder, '世界観設定：港湾都市アステル', false);
  const worldBase =
      '【都市の概要】\n'
      '港湾都市アステルは北の海峡に面した交易都市である。\n'
      '\n'
      '【気候】\n'
      '秋から冬にかけて深い海霧が発生する。\n'
      '\n'
      '【通貨】\n'
      '銀貨と銅貨が広く流通している。\n'
      '\n'
      '【象徴建築】\n'
      '中央広場の時計塔が街のシンボルになっている。\n';
  const worldProp =
      '【都市の概要】\n'
      '港湾都市アステルは北の海峡に面した自治交易都市である。\n'
      '\n'
      '【気候】\n'
      '秋から春先にかけて深い海霧が頻繁に発生する。\n'
      '\n'
      '【通貨】\n'
      'アステル銀貨と銅貨、および商会手形が流通している。\n'
      '\n'
      '【象徴建築】\n'
      '中央広場の大時計塔が街のシンボルになっている。\n';
  store.save(newId(), worldId, 0, worldBase);

  // 4. アンカーと内部リンクを含む文書（伏線メモ）
  final refDocId = store.createNode(
    workId,
    foreshadowFolder,
    '伏線メモ：懐中時計と時計塔',
    false,
  );
  const refBase =
      '【伏線1】\n'
      'ミナトの持つ古い懐中時計は、十年前の事件の遺品である。\n'
      '\n'
      '【伏線2】\n'
      '時計塔の地下室には、港湾都市の設計図が隠されている。\n';
  const refProp =
      '【伏線1】\n'
      'ミナトの持つ銀の懐中時計は、十年前の事件の重要な遺品である。\n'
      '\n'
      '【伏線2】\n'
      '時計塔の地下室には、港湾都市の設計図が隠されている。\n';
  final anchorStart = refBase.indexOf('設計図');
  final linkStart = refBase.indexOf('懐中時計');
  store.save(
    newId(),
    refDocId,
    0,
    refBase,
    manuscriptReferences: [
      (
        id: 'manual-link-watch',
        name: null,
        target: (document: ep1Id, anchor: null, project: null),
        range: (
          start: linkStart,
          end: linkStart + 4,
          anchor: '懐中時計',
          status: DecorationStatus.active,
        ),
      ),
      (
        id: 'manual-anchor-blueprint',
        name: '設計図アンカー',
        target: null,
        range: (
          start: anchorStart,
          end: anchorStart + 3,
          anchor: '設計図',
          status: DecorationStatus.active,
        ),
      ),
    ],
  );

  store.setRecentDocument(workId, worldId);
  library.close();

  // Seed Stage 23 submitted & drafting AI change sets via SqliteProposalStore.
  final ps = SqliteProposalStore.openReadWrite(dbPath);
  try {
    ps.migrateProposalSchema(
      requestId: 'eval-mig-1',
      sessionId: 'eval-sess-1',
      agentName: 'neon-assistant',
    );

    // Change Set 1 (submitted): Main manual acceptance test set
    final cs1 =
        ps.createChangeSet(
          workId: workId,
          summary: '第1〜2話の推敲・世界観補強・登場人物の新規追加',
          sessionId: 'eval-sess-1',
          agentName: 'neon-assistant',
          requestId: 'eval-cs-1',
        )['change_set_id'] as String;

    void addEdit(String docId, String proposed, String rationale, String tag) {
      final read = ps.readDocumentWithAudit(
        workId: workId,
        documentId: docId,
        sessionId: 'eval-sess-1',
        agentName: 'neon-assistant',
        changeSetId: cs1,
        requestId: 'eval-rd-$tag',
      );
      ps.addEditProposal(
        changeSetId: cs1,
        baseIdentity: read.slice.identity,
        proposedBody: proposed,
        rationale: rationale,
        sessionId: 'eval-sess-1',
        agentName: 'neon-assistant',
        requestId: 'eval-pe-$tag',
      );
    }

    addEdit(worldId, worldProp, '世界観の4項目それぞれを具体化しました（部分採用の練習に最適です）。', 'world');
    addEdit(ep1Id, ep1Prop, '冒頭の情景描写とミナトの台詞に緊張感を加えました。', 'ep1');
    addEdit(ep2Id, ep2Prop, '図書館の雰囲気とメモの文言を強調しました。', 'ep2');
    addEdit(
      refDocId,
      refProp,
      '伏線1の記述を具体化しました（懐中時計リンクの要確認警告と、後方にある設計図アンカーの位置追従を確認できます）。',
      'ref',
    );

    ps.addCreateDocumentProposal(
      changeSetId: cs1,
      parentFolderId: charFolder,
      proposedTitle: '登場人物設定：ミナトとカエデ',
      proposedBody:
          '【ミナト】\n'
          '港湾都市アステルへ戻ってきた青年。銀の懐中時計を携帯している。\n\n'
          '【カエデ】\n'
          '旧市街の図書館に勤める司書。十年前の記録を調べている。\n',
      rationale: '第1〜2話の主要人物2名の設定資料を新規文書としてまとめました。',
      sessionId: 'eval-sess-1',
      agentName: 'neon-assistant',
      requestId: 'eval-pc-char',
    );

    ps.submitChangeSet(
      changeSetId: cs1,
      sessionId: 'eval-sess-1',
      agentName: 'neon-assistant',
      requestId: 'eval-sub-1',
    );

    // Change Set 2 (submitted): For testing Reject flow
    final cs2 =
        ps.createChangeSet(
          workId: workId,
          summary: '不採用確認用：第1話を口語調へ変更する別案',
          sessionId: 'eval-sess-2',
          agentName: 'neon-assistant',
          requestId: 'eval-cs-2',
        )['change_set_id'] as String;
    final rdEp1 = ps.readDocumentWithAudit(
      workId: workId,
      documentId: ep1Id,
      sessionId: 'eval-sess-2',
      agentName: 'neon-assistant',
      changeSetId: cs2,
      requestId: 'eval-rd-ep1-alt',
    );
    ps.addEditProposal(
      changeSetId: cs2,
      baseIdentity: rdEp1.slice.identity,
      proposedBody: ep1Base.replaceFirst('「遅かったな」とミナトは呟いた。', '「いやー遅かったね」とミナトは笑った。'),
      rationale: '雰囲気を軽くする実験案です（不採用操作の確認にご利用ください）。',
      sessionId: 'eval-sess-2',
      agentName: 'neon-assistant',
      requestId: 'eval-pe-ep1-alt',
    );
    ps.submitChangeSet(
      changeSetId: cs2,
      sessionId: 'eval-sess-2',
      agentName: 'neon-assistant',
      requestId: 'eval-sub-2',
    );

    // Change Set 3 (drafting): Must remain non-applicable in GUI
    final cs3 =
        ps.createChangeSet(
          workId: workId,
          summary: '作業中（未提出）：第2話の別展開メモ',
          sessionId: 'eval-sess-3',
          agentName: 'neon-assistant',
          requestId: 'eval-cs-3',
        )['change_set_id'] as String;
    ps.addCreateDocumentProposal(
      changeSetId: cs3,
      parentFolderId: bodyFolder,
      proposedTitle: '第3話プロット（下書き）',
      proposedBody: '作業中のため未提出です。\n',
      rationale: '作業中（drafting）の変更セットが適用不可として区別される確認用です。',
      sessionId: 'eval-sess-3',
      agentName: 'neon-assistant',
      requestId: 'eval-pc-draft',
    );
  } finally {
    ps.close();
  }

  stdout.writeln('Seeded Stage 24 manual evaluation library at: ${outDir.path}');
}
