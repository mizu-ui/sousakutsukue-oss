// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => '創作机';

  @override
  String get appEvaluationTitle => '創作机 v0.1.3 評価版';

  @override
  String get appProjectValidationTitle => '創作机 プロジェクト検証';

  @override
  String get commonCancel => '取消';

  @override
  String get commonCancelAction => 'キャンセル';

  @override
  String get commonClose => '閉じる';

  @override
  String get commonConfirm => '確定';

  @override
  String get commonSave => '保存';

  @override
  String get commonDelete => '削除';

  @override
  String get commonRename => '名前を変更';

  @override
  String get commonMove => '移動';

  @override
  String get commonMoveUp => '上へ';

  @override
  String get commonMoveDown => '下へ';

  @override
  String get commonBack => '戻る';

  @override
  String get commonExecute => '実行';

  @override
  String get commonRetry => '再試行';

  @override
  String get commonName => '名前';

  @override
  String get commonWork => '作品';

  @override
  String get commonDocument => '文書';

  @override
  String get commonFolder => 'フォルダ';

  @override
  String get commonWorkRoot => '作品の直下';

  @override
  String get commonWorkRootShort => '作品直下';

  @override
  String get commonTrash => 'ごみ箱';

  @override
  String get commonMoveToTrash => 'ごみ箱へ';

  @override
  String get commonEdit => '編集';

  @override
  String get commonReference => '参照';

  @override
  String get commonProcessing => '処理中…';

  @override
  String get commonUnknown => '不明';

  @override
  String get settingsTitle => '設定';

  @override
  String get appearanceSettingsTitle => '外観の設定';

  @override
  String get appearanceSystem => 'システム設定に従う';

  @override
  String get appearanceLight => 'ライト';

  @override
  String get appearanceDark => 'ダーク';

  @override
  String get appearanceSaveFailed => '外観の設定を保存できませんでした。';

  @override
  String get languageSettingsTitle => '表示言語';

  @override
  String get languageSystem => 'OS設定に従う';

  @override
  String get languageJapanese => '日本語';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageTraditionalChinese => '繁體中文';

  @override
  String get languageSaveFailed => '表示言語の設定を保存できませんでした。';

  @override
  String get settingsMenuTooltip => 'ファイルと設定';

  @override
  String get settingsLanguageAndAppearance => '表示言語と外観';

  @override
  String libraryOpenFailedWithError(Object error) {
    return 'ライブラリを開けませんでした。\n$error';
  }

  @override
  String get libraryOpenFailedTitle => 'ライブラリを開けませんでした';

  @override
  String get libraryOpenFailedHint => '元のファイルは保持されます。開くファイルまたは復旧方法を選んでください。';

  @override
  String get libraryOpenTitle => 'ライブラリを開く';

  @override
  String get libraryReregisterTitle => '台帳を再登録しますか？';

  @override
  String libraryReregisterBody(Object name) {
    return '選択したDB: $name\n現在の台帳は保持し、別名の台帳に登録します。';
  }

  @override
  String get libraryInspectAndReregister => '検査して再登録';

  @override
  String get libraryRestoreFromBackup => 'SQLiteバックアップから復元';

  @override
  String get libraryCreateRecoveryTitle => '空の復旧用ライブラリを作成しますか？';

  @override
  String get libraryCreateRecoveryBody => '別名で作成し、選択先を変更します。元のファイルは保持されます。';

  @override
  String get libraryCreateWithNewName => '別名で作成';

  @override
  String get libraryCreateRecoveryButton => '空の復旧用ライブラリを作成';

  @override
  String get statusSaved => '保存済み';

  @override
  String get statusSaving => '保存中';

  @override
  String get statusDraftRestoredUnsaved => '下書きを復元・未保存';

  @override
  String get statusDraftConflicted => '以前の版の下書き・元原稿との競合あり';

  @override
  String get statusAiProposalSynced => 'AI変更案を同期済み';

  @override
  String statusSaveFailedKeptDraft(Object detail) {
    return '保存失敗・下書き保持: $detail';
  }

  @override
  String get statusSaveConflictKeptDraft => '保存競合・下書き保持';

  @override
  String get statusDraftSavedUnsaved => '下書き保存済み・未保存';

  @override
  String statusDraftWriteFailed(Object detail) {
    return '下書き書込み失敗: $detail';
  }

  @override
  String statusSaveAndDraftFailed(Object draftError, Object saveError) {
    return '保存失敗: $saveError／下書き書込み失敗: $draftError';
  }

  @override
  String get statusComposingUnsaved => '未保存・変換を確定してから保存してください。';

  @override
  String deskEditingTitle(Object name) {
    return '編集中：$name';
  }

  @override
  String get deskDocumentListTooltip => '文書一覧';

  @override
  String get deskProjectListTooltip => 'プロジェクト一覧';

  @override
  String get deskTitleSearchTooltip => '文書タイトル検索';

  @override
  String get deskWorkSearchTooltip => '作品全体を検索';

  @override
  String get deskDocFindTooltip => '文書内検索';

  @override
  String get deskAiProposalsTooltip => 'AI変更案';

  @override
  String get deskReplaceTooltip => '文字列を置換';

  @override
  String get deskExpandCollapseTooltip => '開閉';

  @override
  String get deskOpenInReference => '参照に開く';

  @override
  String get deskSelectWorkHint => '作品を選択';

  @override
  String get deskNewWork => '新しい作品';

  @override
  String get deskNewFolder => '新しいフォルダ';

  @override
  String get deskNewDocument => '新しい文書';

  @override
  String get deskWorkActionsTooltip => '作品の操作';

  @override
  String get deskRenameWork => '作品名を変更';

  @override
  String get deskTrashWork => '作品をごみ箱へ';

  @override
  String get deskMoveDestination => '移動先';

  @override
  String get deskEmptySelectDocument => '執筆する文書を選択';

  @override
  String get deskEmptyNoWorksInProject => 'このプロジェクトに表示できる作品はありません';

  @override
  String get deskEmptyCreateWorkToStart => '作品を作成して執筆を始める';

  @override
  String get deskCharacterCountSuffix => ' 字';

  @override
  String get deskSplitClose => '分割を解除';

  @override
  String get deskSplitOpen => '左右分割';

  @override
  String get deskReturnToEditor => '執筆に戻る';

  @override
  String get deskShowReference => '参照を表示';

  @override
  String get deskCloseTab => 'タブを閉じる';

  @override
  String get deskCloseReferenceTab => '参照タブを閉じる';

  @override
  String deskReferenceReadOnlyHeader(Object title) {
    return '参照（読み取り専用） · $title';
  }

  @override
  String get deskWriteFromHere => 'ここから執筆';

  @override
  String get deskOpenLink => 'リンクを開く';

  @override
  String get deskImeReconvert => '再変換';

  @override
  String get menuImportLegacySqlite => '旧SQLiteを取り込む';

  @override
  String get menuExportSqlite => 'SQLiteを書き出す';

  @override
  String get menuRestoreExportedSqlite => '出力したSQLiteから復元';

  @override
  String get menuSwitchLibrary => 'ライブラリを切り替える';

  @override
  String get menuEditDefaultCategories => 'デフォルト分類を編集';

  @override
  String get menuAddBookmark => 'しおりを追加';

  @override
  String get menuBookmarkList => 'しおり一覧';

  @override
  String get menuPreviousEditPos => '前の編集位置へ戻る';

  @override
  String get menuNextEditPos => '次の編集位置へ進む';

  @override
  String get menuRecentEditPos => '最近の編集位置';

  @override
  String get menuResumeFromDraft => '下書きから再開';

  @override
  String get menuDocumentHistory => '本文の履歴';

  @override
  String get menuRescueTextToTxt => '現在の本文をTXTへ退避';

  @override
  String get menuCheckSqliteIntegrity => 'SQLiteの整合性を検査';

  @override
  String get msgSqliteIntegrityPassed => 'SQLiteの整合性検査を通過しました。';

  @override
  String get msgWorkChanged => '作業中の作品が変わりました。';

  @override
  String get msgFinishImeAndSave => '日本語変換を確定し、保存が完了してから操作してください。';

  @override
  String get msgSaveTargetDocFirst => '対象の編集中の文書を保存してから操作してください。';

  @override
  String get msgDocRevisionChanged => '開いている文書の版が変わりました。文書を開き直してください。';

  @override
  String msgReplaceCompleted(Object docCount, Object matchCount) {
    return '$docCount文書の$matchCount件を変更しました。';
  }

  @override
  String get msgReplaceSaveFailed => '置換を保存できませんでした。対象文書の置換は中止しました。';

  @override
  String msgRevisionRestored(Object revision) {
    return '第$revision版の本文を復元しました。';
  }

  @override
  String get msgHistoryLoadOrRestoreFailed => '履歴を読み込めないか、復元を保存できませんでした。';

  @override
  String get msgBodyChangedAfterSearch => '検索後に本文が変わりました。もう一度検索してください。';

  @override
  String get msgWaitImeOrSaveBeforeSwitch => '日本語変換または保存が完了してから切り替えてください。';

  @override
  String get msgDraftWriteErrorRescue =>
      '下書きを書き込めません。再試行するか、本文を別ファイルへ退避してください。';

  @override
  String get msgOpenDocInfoWriteFailed => '開いている文書の情報を書き込めません。';

  @override
  String get msgFinishImeBeforeSwitch => '日本語変換を確定してから切り替えてください。';

  @override
  String get msgCheckLinkSourceRange => 'リンク元の範囲を確認してください。';

  @override
  String get msgTargetProjectUnknown => '宛先の所属プロジェクトを確認できません。';

  @override
  String get msgTargetProjectUnregistered => '宛先のプロジェクトは未登録です。';

  @override
  String get msgSourceProjectUnregistered => '参照元のプロジェクトは未登録です。';

  @override
  String get msgDocMissingOrTrashed => '文書が見つからないか、ごみ箱にあります。';

  @override
  String get msgBrokenLinkDeleted => 'リンク切れです。参照先または参照元が削除されています。';

  @override
  String get msgReferencePositionUncertain =>
      '参照位置を確定できません。対象文書の参照一覧を確認してください。';

  @override
  String get msgCheckPosition => '位置を確認してください。';

  @override
  String get dialogRestoreFromTrash => 'ごみ箱から復元';

  @override
  String trashWorkPrefix(Object name) {
    return '作品 · $name';
  }

  @override
  String get msgRestoreParentFolderFirst => '先に親フォルダを復元してください。';

  @override
  String get msgRestoreWorkFirst => '先に作品をごみ箱から復元してください。';

  @override
  String get msgRestoreDocOrParentFirst => '先に文書または親フォルダをごみ箱から復元してください。';

  @override
  String dialogImportLegacySummary(
    Object items,
    Object warnings,
    Object works,
  ) {
    return '$works作品・$items文書\n$warnings';
  }

  @override
  String get buttonImportAsCopy => '複製として取込';

  @override
  String get buttonImportNormal => '通常取込';

  @override
  String msgImportResult(Object count) {
    return '取込結果: $count作品。既存の取込結果はそのまま表示します。';
  }

  @override
  String get msgSqliteExportedAndroid => '選択した保存先にSQLiteを書き出しました。';

  @override
  String get msgSqliteExtRequired => '.db または .db.bak を指定してください。';

  @override
  String msgSqliteExportedPath(Object path) {
    return 'SQLiteを出力しました。\n$path';
  }

  @override
  String msgTextRescuedPath(Object path) {
    return '本文を退避しました。\n$path';
  }

  @override
  String get dialogDefaultCategoriesTitle => 'デフォルト分類';

  @override
  String get dialogAddCategory => '分類を追加';

  @override
  String get dialogRenameCategory => '分類名を変更';

  @override
  String get buttonResetToDefault => '標準に戻す';

  @override
  String get msgNoEditPosToMove => '移動できる編集位置はありません。';

  @override
  String get msgNoRecentEditPos => '最近の編集位置はまだありません。';

  @override
  String get msgPositionUnknown => '位置を確認できません';

  @override
  String get msgCannotOpenDocument => 'この文書は開けません。';

  @override
  String get msgBodyChangedRecheckBookmark =>
      '本文が変わりました。位置を確かめてからしおりを追加してください。';

  @override
  String get msgBookmarkWriteFailed => 'しおりを書き込めません。';

  @override
  String get dialogRenameBookmark => 'しおり名を変更';

  @override
  String get bookmarkEmpty => 'しおりはありません。';

  @override
  String get bookmarkStatusCheck => '位置を確認してください';

  @override
  String get bookmarkStatusValid => '有効';

  @override
  String get bookmarkStatusVerifyOnJump => '移動時に照合';

  @override
  String get bookmarkDeletedDoc => '削除済み文書';

  @override
  String get bookmarkNoDoc => '文書なし';

  @override
  String bookmarkActionsTooltip(Object name) {
    return 'しおり操作 · $name';
  }

  @override
  String get bookmarkOpenInEditor => '編集で開く';

  @override
  String get bookmarkOpenInReference => '参照で開く';

  @override
  String get bookmarkResetToCurrent => '現在位置へ再設定';

  @override
  String get bookmarkNameOptional => '名前（省略可）';

  @override
  String lineStatus(Object current, Object total) {
    return '現在 $current行目 / 全$total行';
  }

  @override
  String previewSingleLine(Object line) {
    return '行 $line';
  }

  @override
  String previewLineRange(Object end, Object start) {
    return '行 $start〜$end';
  }

  @override
  String previewJumpUnselected(Object lineText, Object number) {
    return '変更 #$number（未採用・原文保持）· $lineText';
  }

  @override
  String previewJumpDeletionBoundary(Object lineText, Object number) {
    return '変更 #$number（削除境界）· $lineText';
  }

  @override
  String previewJumpAdopted(Object lineText, Object number) {
    return '変更 #$number（採用）· $lineText';
  }

  @override
  String get findMatchCountZero => '0件';

  @override
  String get findPrevTooltip => '前の一致';

  @override
  String get findNextTooltip => '次の一致';

  @override
  String get findCloseTooltip => '検索を閉じる';

  @override
  String get workFindContinueFailed => '検索を続けられませんでした。もう一度検索してください。';

  @override
  String get workFindRunTooltip => '作品を検索';

  @override
  String get workFindCloseTooltip => '作品検索を閉じる';

  @override
  String get workFindCancel => '検索を中断';

  @override
  String get workFindNoMatches => 'この範囲に一致はありません。';

  @override
  String workFindDocHitCount(Object count, Object title) {
    return '$title · 文書内 $count件';
  }

  @override
  String get workFindLoadMore => '次の結果を読み込む';

  @override
  String get titlePaletteNoMatches => '一致する文書はありません。';

  @override
  String titlePaletteOpenRefTooltip(Object name) {
    return '参照で開く · $name';
  }

  @override
  String get replaceImeError => '検索・置換文字列の日本語変換を確定してください。';

  @override
  String get replacePreviewFailed => 'プレビューを作成できませんでした。';

  @override
  String get replaceVerbDelete => '削除';

  @override
  String get replaceVerbReplace => '置換';

  @override
  String replaceConfirmTitle(Object verb) {
    return '$verbを実行しますか';
  }

  @override
  String replaceConfirmBody(Object docCount, Object matchCount, Object verb) {
    return '$docCount文書の$matchCount件を$verbします。変更前の本文と内部参照は履歴に残ります。';
  }

  @override
  String get replaceConfirmNotationWarning =>
      '\n記法に要確認箇所があります。プレビューの文字列をそのまま保存します。';

  @override
  String replaceConfirmExecute(Object verb) {
    return '$verbを実行';
  }

  @override
  String replaceDocHitCount(Object count, Object name) {
    return '$name · $count件';
  }

  @override
  String replaceBeforePrefix(Object excerpt) {
    return '前  $excerpt';
  }

  @override
  String replaceAfterPrefix(Object excerpt) {
    return '後  $excerpt';
  }

  @override
  String replaceNotationWarningCount(Object count) {
    return '記法の要確認 $count件';
  }

  @override
  String get replaceSearchLabel => '検索文字列';

  @override
  String get replaceReplacementLabel => '置換後の文字列';

  @override
  String get replaceScopeCurrentDoc => '現在の文書';

  @override
  String get replaceScopeWholeWork => '作品全体';

  @override
  String replaceSummaryCounts(Object docCount, Object matchCount) {
    return '$matchCount件 / $docCount文書';
  }

  @override
  String get replaceSummaryFirstMatchNote => ' · 各文書の最初の一致付近';

  @override
  String get replacePreviewButton => 'プレビュー';

  @override
  String get replaceReviewButton => '置換を確認';

  @override
  String historyRevisionLabel(Object revision) {
    return '第$revision版';
  }

  @override
  String historyRevisionCurrentLabel(Object revision) {
    return '第$revision版（現在）';
  }

  @override
  String historyRevisionBodyTitle(Object revision) {
    return '第$revision版の本文';
  }

  @override
  String get historyRestoreAsNewRevision => 'この版を新しい版として復元';

  @override
  String get backlinksHeader => 'この文書の参照元';

  @override
  String get backlinksEmpty => '参照元はありません。';

  @override
  String get backlinksWholeDocument => '文書全体';

  @override
  String get backlinksAnchorLost => 'アンカー消失';

  @override
  String get backlinksCannotOpenDoc => '文書を開けません';

  @override
  String backlinksCountLabel(Object count) {
    return '参照元 $count件';
  }

  @override
  String get refStatusActive => '正常';

  @override
  String get refStatusNeedsReview => '要確認';

  @override
  String get refStatusRangeLost => '参照範囲消失';

  @override
  String get refSelectLinkSourceRange => '本文のリンク元範囲を選択してください。';

  @override
  String get refMenuTooltip => '内部リンク・アンカー';

  @override
  String get refCreateAnchor => 'アンカーを作成';

  @override
  String get refAnchorList => 'アンカー一覧';

  @override
  String get refAddInternalLink => '内部リンクを追加';

  @override
  String get refInternalLinkList => '内部リンク一覧';

  @override
  String get refSelectAnchorRange => '本文のアンカー範囲を選択してください。';

  @override
  String get refAnchorNameLabel => 'アンカー名';

  @override
  String get refSelectLinkOrOpenList => '本文でリンクの位置を選ぶか、内部リンク一覧から開いてください。';

  @override
  String get refListEmpty => '登録がありません。';

  @override
  String get refRenameShort => '改名';

  @override
  String get refChangeTarget => 'リンク先変更';

  @override
  String get refReassignSelection => '選択範囲に再指定';

  @override
  String get refUnlink => '解除';

  @override
  String get refBrokenDocMissing => 'リンク切れ（文書が見つからないか、ごみ箱にあります）';

  @override
  String refBrokenAnchorMissing(Object label) {
    return '$label / リンク切れ（アンカーがありません）';
  }

  @override
  String get refTargetDialogTitle => '内部リンクの移動先';

  @override
  String get refLinkToWholeDoc => '文書全体にリンク';

  @override
  String get refSelectAnchorHint => 'アンカーを選択';

  @override
  String get reviewScreenTitle => 'AI変更案のレビューと適用';

  @override
  String get reviewRefreshTooltip => '最新状態に更新';

  @override
  String get reviewEmptyMessage => 'この作品（またはライブラリ）にはAI変更案がまだ登録されていません。';

  @override
  String reviewOperationError(Object error) {
    return '操作中にエラーが発生しました: $error';
  }

  @override
  String get reviewReasonOptional => '理由（任意）';

  @override
  String get reviewConfirmFullApplyTitle => '全文適用の確認';

  @override
  String get reviewConfirmPartialApplyTitle => '選択部分適用の確認';

  @override
  String reviewConfirmApplyBody(Object notes) {
    return '以下の注意があります。このまま正式原稿へ反映しますか？\n\n$notes';
  }

  @override
  String get reviewConfirmApplyButton => '適用する';

  @override
  String reviewCreateDocSuccess(Object title) {
    return '新規文書「$title」を正式登録しました。';
  }

  @override
  String reviewFullApplySuccess(Object title) {
    return '「$title」へ変更案を全文適用しました。';
  }

  @override
  String reviewPartialApplySuccess(Object count, Object title) {
    return '「$title」へ選択した $count 箇所を部分適用しました。';
  }

  @override
  String get reviewBatchApplyTitle => '複数文書の一括適用';

  @override
  String reviewBatchApplyBody(Object count) {
    return '未適用の $count 件の提案を単一トランザクションで一括適用します。途中で1件でも競合・失敗した場合は全件ロールバックされます。実行しますか？';
  }

  @override
  String get reviewBatchApplyConfirm => '一括適用する';

  @override
  String reviewBatchApplySuccess(Object count) {
    return '$count 件の提案を一括適用しました。';
  }

  @override
  String get reviewRejectTitle => '変更案を不採用にする';

  @override
  String get reviewRejectHint => '例：文体が作品と合わないため不採用';

  @override
  String reviewRejectSuccess(Object title) {
    return '「$title」の変更案を不採用として記録しました（提案履歴は保持されます）。';
  }

  @override
  String reviewUndoSuccess(Object title) {
    return '「$title」の適用を取り消しました（Undo）。';
  }

  @override
  String reviewRedoSuccess(Object title) {
    return '「$title」の取消を再適用しました（Redo）。';
  }

  @override
  String reviewConfirmDecisionSuccess(Object title) {
    return '「$title」の作者判断を確定しました（過去履歴は保持されます）。';
  }

  @override
  String get reviewUnconfirmTitle => '確定の取消';

  @override
  String get reviewUnconfirmBody =>
      '過去の確定イベントは削除せず、新しく「確定取消」イベントを追記して未確定状態へ戻します。続行しますか？';

  @override
  String get reviewUnconfirmConfirm => '確定を取り消す';

  @override
  String get reviewUnconfirmSuccess => '確定を取り消して未確定状態へ戻しました（履歴追記済み）。';

  @override
  String reviewChangeSetListHeader(Object count) {
    return 'AI変更セット一覧（$count件）';
  }

  @override
  String get reviewChangeSetDrafting => '作業中';

  @override
  String reviewChangeSetMeta(
    Object createCount,
    Object editCount,
    Object summary,
  ) {
    return '編集$editCount / 新規$createCount · $summary';
  }

  @override
  String reviewSubmittedAt(Object time) {
    return '\n提出: $time';
  }

  @override
  String reviewLastActionAt(Object time) {
    return ' / 最終: $time';
  }

  @override
  String reviewProposalListHeader(Object count) {
    return '提案文書一覧（$count件）';
  }

  @override
  String reviewBatchApplyButton(Object count) {
    return '一括適用($count)';
  }

  @override
  String get reviewKindCreateDoc => '新規作成案';

  @override
  String get reviewKindEditDoc => '本文修正案';

  @override
  String get reviewConflictTag => '（競合停止）';

  @override
  String get reviewSelectProposalPrompt => '左の一覧から変更案を選択してください。';

  @override
  String reviewRationale(Object rationale) {
    return '変更理由: $rationale';
  }

  @override
  String reviewPlacement(Object folder, Object position) {
    return '配置先: $folder（位置: $position）';
  }

  @override
  String get reviewPositionTail => '末尾';

  @override
  String reviewRevisionCompare(Object baseRev, Object currentRev) {
    return '基準版: rev $baseRev / 現在DB: rev $currentRev';
  }

  @override
  String reviewBaseSha(Object sha) {
    return '基準SHA: $sha';
  }

  @override
  String reviewProposedSha(Object sha) {
    return '提案SHA: $sha';
  }

  @override
  String reviewConflictBanner(Object messages) {
    return '競合により適用を停止しています:\n$messages';
  }

  @override
  String get reviewTabDiff => '差分と部分採用';

  @override
  String get reviewTabPreview => '完成本文プレビュー・影響';

  @override
  String get reviewTabHistory => '作者判断履歴';

  @override
  String get reviewApplyAllButton => '全文適用';

  @override
  String reviewApplySelectedButton(Object selected, Object total) {
    return '選択部分を適用 ($selected/$total)';
  }

  @override
  String get reviewRegisterNewDocButton => '新規文書を正式登録';

  @override
  String get reviewRejectButton => '不採用';

  @override
  String get reviewUndoButton => '適用を取消 (Undo)';

  @override
  String get reviewRedoButton => '再適用 (Redo)';

  @override
  String get reviewConfirmButton => '判断を確定';

  @override
  String get reviewUnconfirmButton => '確定を取消';

  @override
  String reviewNewDocTitle(Object title) {
    return '新規文書タイトル: $title';
  }

  @override
  String get reviewNoDiff => '基準本文と提案本文に差分はありません。';

  @override
  String get reviewSelectAllHunks => '全変更を選択';

  @override
  String get reviewClearAllHunks => '全選択を解除';

  @override
  String reviewSelectionSummary(
    Object selected,
    Object total,
    Object unselected,
  ) {
    return '選択中: $selected / $total 箇所（未選択 $unselected 箇所は原文保持）';
  }

  @override
  String get reviewHunkKindInsert => '追加';

  @override
  String get reviewHunkKindDelete => '削除';

  @override
  String get reviewHunkKindReplace => '変更';

  @override
  String reviewHunkHeader(
    Object end,
    Object kind,
    Object number,
    Object start,
  ) {
    return '変更 #$number（$kind · 行 $start〜$end）';
  }

  @override
  String get reviewSelectRangeToHere => 'ここまで連続選択';

  @override
  String get reviewJumpToPreview => '完成本文で確認';

  @override
  String get reviewChipAdopted => '採用';

  @override
  String get reviewChipKeepOriginal => '不採用（原文保持）';

  @override
  String get reviewInlineDiffPrefix => '行内差分: ';

  @override
  String get reviewSelectAtLeastOne => '適用する変更箇所を1件以上選択すると完成本文をプレビューできます。';

  @override
  String get reviewAllUnselectedNotice =>
      '現在すべての変更が未選択です（原文保持のプレビューを表示中 · 適用するには1件以上選択してください）';

  @override
  String reviewPreviewSummary(Object selected, Object sha, Object unselected) {
    return '採用: $selected 箇所 / 未採用: $unselected 箇所 / 結果SHA: $sha';
  }

  @override
  String reviewRefImpactsHeader(Object count) {
    return 'アンカー・内部リンクへの影響（$count件）';
  }

  @override
  String reviewRefImpactTitle(Object kind, Object name) {
    return '$kind: $name';
  }

  @override
  String get reviewResultBodyHeader => '適用後の完成本文';

  @override
  String get reviewHistoryEmpty => 'この提案に対する作者判断履歴はまだありません。';

  @override
  String reviewHistoryTime(Object time) {
    return '日時: $time';
  }

  @override
  String reviewHistoryConflictCode(Object code) {
    return '\n競合コード: $code';
  }

  @override
  String reviewHistoryMemo(Object memo) {
    return '\nメモ: $memo';
  }

  @override
  String get proposalStatePending => '未判断';

  @override
  String get proposalStateAppliedUnconfirmed => '適用済み・未確定';

  @override
  String get proposalStateUndoneUnconfirmed => '取消済み・未確定';

  @override
  String get proposalStateRejectedUnconfirmed => '不採用・未確定';

  @override
  String get proposalStateAppliedConfirmed => '適用済み・確定';

  @override
  String get proposalStateRejectedConfirmed => '不採用・確定';

  @override
  String get opApply => '全文適用';

  @override
  String get opPartialApply => '部分適用';

  @override
  String get opReject => '不採用';

  @override
  String get opUndo => '適用取消 (Undo)';

  @override
  String get opRedo => '再適用 (Redo)';

  @override
  String get opConfirm => '判断確定 (Confirm)';

  @override
  String get opUnconfirm => '確定取消 (Unconfirm)';

  @override
  String get opConflictBlocked => '競合により停止';

  @override
  String get csSummaryDrafting => 'AI作業中';

  @override
  String get csSummaryAllConfirmed => '全件確定済み';

  @override
  String csSummaryPendingCount(Object count) {
    return '未判断$count件';
  }

  @override
  String get csSummaryUnconfirmed => '未確定あり';

  @override
  String get evalUnsupportedPlatform => 'この評価版はWindowsとAndroidに対応しています。';

  @override
  String get evalWindowsDataDirError => 'Windowsのローカルデータ領域を確認できません。';

  @override
  String evalLaunchFailed(Object error) {
    return '評価版を起動できませんでした。\n$error';
  }

  @override
  String get projectFileTypeZip => '作品ZIP';

  @override
  String get projectFileTypeLegacySqlite => '旧SQLite';

  @override
  String get projectErrConflictSameId =>
      '同じIDの作品が異なる内容で登録されています。既存作品は変更していません。';

  @override
  String get projectErrOutputExists => '同名の出力先が既にあります。';

  @override
  String projectErrProcessFile(Object code) {
    return '選んだファイルを処理できませんでした。対応する形式と空き容量を確認し、選び直してください。\n（$code）';
  }

  @override
  String projectErrFileAccess(Object message) {
    return 'ファイルにアクセスできませんでした。保存先またはアクセス権を確認してください。\n$message';
  }

  @override
  String get projectErrSelectZip => '創作机の作品ZIPを選んでください。';

  @override
  String get projectErrSelectLegacySqlite => '旧ライブラリのSQLiteファイルを選んでください。';

  @override
  String get projectNoticeZipImported => '作品ZIPを登録しました。';

  @override
  String get projectNoticeZipAlreadyRegistered => '同じ内容の作品が登録済みです。';

  @override
  String get projectNoticeAllWorksMigrated =>
      '全作品を照合し、編集用に登録しました。旧DBは保全されています。';

  @override
  String get projectInspectLegacyTitle => '旧DBの内容を確認';

  @override
  String get projectInspectLegacyBody =>
      '選んだ旧SQLiteの一時コピーを開きます。一時コピーでの編集は破棄されます。新方式で追加した編集は旧DBに反映されません。';

  @override
  String get projectSelectLegacySqliteButton => '旧SQLiteを選ぶ';

  @override
  String get projectErrMustBeLegacySqlite => '旧SQLiteを選んでください。';

  @override
  String get projectListTitle => 'プロジェクト一覧';

  @override
  String get projectEvalSampleHint =>
      '評価用サンプルまたはコピーを使ってください。作品ZIPは無圧縮で最大64 MiBです。';

  @override
  String get projectMigrateFromLegacy => '旧SQLiteから移行';

  @override
  String get projectImportZip => '作品ZIPを取り込む';

  @override
  String get projectInspectPreservedLegacy => '保全した旧DBを確認';

  @override
  String get projectReinspectList => '一覧を再検査';

  @override
  String projectPendingMigrations(Object count) {
    return '未登録の移行 $count 件。同じ旧SQLiteを選び、再試行できます。';
  }

  @override
  String get projectEmptyList =>
      '登録済みプロジェクトはありません。「新規プロジェクト作成」からゼロから作品を書き始めるか、旧SQLite・作品ZIPを取り込んでください。';

  @override
  String get projectRejectedHeader => '参照不能・破損・衝突';

  @override
  String projectItemTitle(Object name) {
    return '$nameのプロジェクト';
  }

  @override
  String projectDuplicateSuffix(Object index) {
    return '（同名 $index）';
  }

  @override
  String projectItemSubtitle(Object name, Object status) {
    return '作品 $name\n$status';
  }

  @override
  String get projectStatusSelected => '選択中・登録済み';

  @override
  String get projectStatusRegistered => '登録済み';

  @override
  String get projectDetailsTooltip => 'プロジェクトの詳細';

  @override
  String projectDetailsBody(Object id, Object path, Object workId) {
    return 'プロジェクトID $id\n作品ID $workId\n保存先 $path';
  }

  @override
  String get projectExportZipTooltip => '作品ZIPを書き出す';

  @override
  String get projectNoticeZipExported => '作品ZIPを書き出しました。';

  @override
  String get projectMigrationPreviewTitle => '旧ライブラリの移行プレビュー';

  @override
  String get projectLegacyNovelAppDesc => '旧小説アプリのSQLite（識別子 0、版 10）';

  @override
  String projectDirectMigrationCounts(Object documents, Object works) {
    return '作品 $works 件、文書 $documents 件をすべて移行します。';
  }

  @override
  String get projectDirectMigrationPreserve => '分類、旧ID、旧版番号、日時、追加列を原値で保存します。';

  @override
  String projectDirectMigrationMetadata(Object count) {
    return '共有メタデータ $count 件は元の取込一式で保全します。';
  }

  @override
  String get projectDirectMigrationDedup =>
      '同じバックアップは再登録しません。異なるバックアップは別の取込として扱います。';

  @override
  String get projectNoWorksToMigrate => '移行対象の作品がありません。';

  @override
  String get projectLegacyDeskSqlite => '創作机旧SQLite';

  @override
  String projectSqliteFormatHeader(Object appId, Object label, Object version) {
    return '$label（識別子 $appId、版 $version）';
  }

  @override
  String get projectCannotMigrateInvalid => '形式、版またはデータの整合性を確認できないため、移行できません。';

  @override
  String projectLegacyCounts(
    Object documents,
    Object drafts,
    Object revisions,
    Object works,
  ) {
    return '作品 $works 件、文書 $documents 件、履歴 $revisions 件、下書き $drafts 件。';
  }

  @override
  String projectCrossRefCounts(Object cross, Object unresolved) {
    return '作品間参照 $cross 件、未解決 $unresolved 件。';
  }

  @override
  String projectWorkMigrationEntry(Object id, Object name, Object status) {
    return '作品 $name（$id）\n$status';
  }

  @override
  String get projectWorkRegisterSeparate => '個別のプロジェクトとして登録';

  @override
  String get projectWorkDestinationUnset => '移行先未確定';

  @override
  String projectIssueCheck(Object code) {
    return '検査 $code';
  }

  @override
  String projectIssueMigration(Object code) {
    return '移行 $code';
  }

  @override
  String projectTempSpaceEstimate(Object mib) {
    return '一時領域の目安 $mib MiB。作品ZIPの上限は64 MiBです。';
  }

  @override
  String get projectMigrationNonDestructiveNote =>
      '元のSQLiteを変更せず、評価版の保存領域へ作品フォルダーと作品別SQLiteを作成します。';

  @override
  String get projectMigrateAllButton => '全作品を移行する';

  @override
  String get projectErrInvalidActiveRange =>
      '作品ZIPエクスポート／データ整合性検証を停止しました（診断コード: invalid_active_range）。本文と有効な装飾・参照範囲の位置が一致しない箇所があるため、破損防止のため処理を中断しました。元の作品データは変更されていません。該当文書の装飾・参照状態を確認してください。';

  @override
  String get projectCreateNewButton => '新規プロジェクト作成';

  @override
  String get projectCreateTitle => '新規プロジェクト作成';

  @override
  String get projectCreateDescription =>
      '新しい作品プロジェクトを作成します。プロジェクト名と作品名は共通の表示名として保存されます。';

  @override
  String get projectNameFieldLabel => 'プロジェクト名（作品名）';

  @override
  String get projectNameFieldHint => '例：新しい物語';

  @override
  String get projectCreateAction => '作成';

  @override
  String projectNoticeCreated(Object name) {
    return '新しいプロジェクト「$name」を作成しました。';
  }

  @override
  String get projectErrNameEmpty => 'プロジェクト名（作品名）を入力してください。';

  @override
  String get projectErrNameTooLong => 'プロジェクト名（作品名）は120文字以内で入力してください。';

  @override
  String get projectErrNameControlChars => '制御文字（改行やタブ等）は名前に使用できません。';

  @override
  String get projectMenuTooltip => 'プロジェクト管理メニュー';

  @override
  String get projectActionRename => '名称変更';

  @override
  String get projectActionUnregister => '登録解除';

  @override
  String get projectActionDelete => '削除（復元可能）';

  @override
  String get projectRenameTitle => 'プロジェクト名（作品名）の変更';

  @override
  String get projectRenameDescription =>
      'プロジェクトと作品の表示名を変更します。本文・履歴・参照・識別子・保存フォルダは変更されません。';

  @override
  String get projectRenameAction => '変更';

  @override
  String projectNoticeRenamed(Object name) {
    return 'プロジェクト名を「$name」へ変更しました。';
  }

  @override
  String get projectUnregisterTitle => 'プロジェクトの登録解除';

  @override
  String projectUnregisterBody(Object name) {
    return '「$name」を一覧から登録解除します。作品データは削除されません。後から「登録解除済み」一覧より再登録できます。';
  }

  @override
  String get projectUnregisterAction => '登録解除する';

  @override
  String projectNoticeUnregistered(Object name) {
    return '「$name」を一覧から登録解除しました（作品データは保持されています）。';
  }

  @override
  String projectUnregisteredListButton(Object count) {
    return '登録解除済み（$count）';
  }

  @override
  String get projectUnregisteredListTitle => '登録解除済みプロジェクト';

  @override
  String get projectUnregisteredListEmpty => '登録解除済みのプロジェクトはありません。';

  @override
  String get projectReregisterAction => '再登録';

  @override
  String projectNoticeReregistered(Object name) {
    return '「$name」を再登録しました。';
  }

  @override
  String get projectDeleteTitle => 'プロジェクトを削除（復元可能）';

  @override
  String projectDeleteBody(Object name) {
    return '「$name」を削除済み一覧へ移動します。一覧から非表示になりますが、作品DB・本文・履歴は保全領域に残され、いつでも復元できます（登録解除とは異なり削除済み扱いになります）。';
  }

  @override
  String projectDeleteDraftWarning(Object count) {
    return '注意：このプロジェクトには未確定の下書きが $count 件あります。削除後も下書きは保持されますが、必要に応じて先に保存してください。';
  }

  @override
  String get projectDeleteAction => '削除する';

  @override
  String projectNoticeDeleted(Object name) {
    return '「$name」を削除しました（削除済み一覧から復元できます）。';
  }

  @override
  String projectTrashListButton(Object count) {
    return '削除済み（$count）';
  }

  @override
  String get projectTrashListTitle => '削除済みプロジェクト（復元可能）';

  @override
  String get projectTrashListNote =>
      '誤操作による作品消失を防ぐため、削除済みプロジェクトは自動で完全消去されません。必要なプロジェクトは「復元」から元の状態へ戻せます。';

  @override
  String get projectTrashListEmpty => '削除済みのプロジェクトはありません。';

  @override
  String get projectRestoreAction => '復元';

  @override
  String projectNoticeRestored(Object name) {
    return '「$name」を復元しました。';
  }

  @override
  String get csSummaryDraftingNotApplicable => '作業中（適用不可）';

  @override
  String get csSummaryDigestMismatch => 'ダイジェスト不一致（操作停止）';

  @override
  String get csSummaryHasConflict => '競合あり（確認が必要）';

  @override
  String get csSummaryNoProposals => '提案なし';

  @override
  String get csSummaryPending => '未判断';

  @override
  String csSummaryInProgress(Object confirmed, Object total) {
    return '処理中（確定 $confirmed/$total）';
  }

  @override
  String get refImpactPreexistingRangeLost => '適用前から既に「範囲消失」状態です。';

  @override
  String get refImpactPreexistingNeedsReview => '適用前から既に「要確認」状態です。';

  @override
  String get refImpactFullyCovered =>
      '選択された変更範囲に完全に含まれるため、参照範囲が失われます（自動再接続は行いません）。';

  @override
  String get refImpactOverlapped => '選択された変更箇所と重なるため「要確認」となります（自動再接続は行いません）。';

  @override
  String get refImpactBoundaryInvalid => '追従後の書記素境界または引用文字列が一致しないため「要確認」となります。';

  @override
  String get refImpactMaintainedNoShift => '位置変更なしで維持されます。';

  @override
  String refImpactMaintainedShifted(Object shift) {
    return '位置を $shift（UTF-16コード単位）追従して維持されます。';
  }

  @override
  String get reviewNoticeDrafting => 'この変更セットは作業中（drafting）のため適用できません。';

  @override
  String get reviewNoticeDigestInvalid =>
      '提出済み変更セットのダイジェストまたは本文blobが改ざん・破損しています。';

  @override
  String reviewNoticeHistoryInconsistent(Object detail) {
    return '作者判断履歴に不整合が検出されました: $detail';
  }

  @override
  String get reviewNoticeProposedBlobMismatch => '提案本文blobのSHA-256が一致しません。';

  @override
  String get reviewNoticeBaseBlobMismatch => '基準本文blobのSHA-256が一致しません。';

  @override
  String reviewNoticeTicketAdvanced(Object baseTicket, Object liveTicket) {
    return '変更セット提出後にプロジェクト世代が更新されています（基準 ticket=$baseTicket / 現在 ticket=$liveTicket）。対象文書自体の一致を必ず確認してください。';
  }

  @override
  String reviewNoticeParentFolderInvalid(Object detail) {
    return '配置先フォルダが無効です: $detail';
  }

  @override
  String get reviewNoticeCreateAlreadyRegistered => 'この新規文書作成案はすでに正式登録されています。';

  @override
  String get reviewNoticeDraftBaseBlocked =>
      '下書き基準の提案は自動適用できません。作者が原稿を確定してから再提案してください。';

  @override
  String reviewNoticeDbDraftExists(Object count) {
    return '対象文書に未確定の下書き（$count件）がDBに存在します。保存または下書き解消後に実行してください。';
  }

  @override
  String get reviewNoticeNullMismatch => '対象文書の本文NULL状態が提案基準と一致しません。';

  @override
  String get reviewNoticeBodyChanged =>
      '対象文書の現在本文が提案基準から変更されています（自動上書きは行いません）。';

  @override
  String reviewNoticeRevisionMismatch(Object baseRev, Object currentRev) {
    return '対象文書の現在リビジョン（rev $currentRev）が提案基準（rev $baseRev）と異なります。';
  }

  @override
  String reviewNoticeRefWarnings(Object count) {
    return 'リンク・アンカー $count 件が「要確認」または「範囲消失」になります（自動再接続は行いません）。';
  }

  @override
  String reviewNoticeNotationImpact(Object invalidCount, Object lostCount) {
    return 'ルビ・傍点記法への影響が検出されました（構文警告 $invalidCount 件、有効記法消失 $lostCount 件）。';
  }

  @override
  String reviewNoticeCapacityExceed(Object mib) {
    return 'データベース容量（$mib MiB）が作品交換ZIP上限（64 MiB）に達するか超過する見込みです。操作自体は継続できますが、ZIP書き出しができなくなる可能性があります。';
  }

  @override
  String reviewNoticeCapacityWarn(Object mib) {
    return 'データベース容量（$mib MiB）が作品交換ZIP上限（64 MiB）に近づいています。';
  }

  @override
  String get reviewNoticeWorkMissing => '対象作品が存在しません。';

  @override
  String get reviewNoticeWorkTrashed => '対象作品がごみ箱へ移動されているため操作できません。';

  @override
  String get reviewNoticeFolderMissing => '対象フォルダが存在しません。';

  @override
  String get reviewNoticeDocMissing => '対象文書が存在しません。';

  @override
  String get reviewNoticeNodeWorkKindMismatch => '対象ノードの所属作品または種別が一致しません。';

  @override
  String get reviewNoticeFolderTrashed => '対象フォルダがごみ箱へ移動されています。';

  @override
  String get reviewNoticeDocTrashed => '対象文書がごみ箱へ移動されています。';

  @override
  String get reviewNoticeFolderCycle => 'フォルダの親子関係に循環が検出されました。';

  @override
  String get reviewNoticeAncestorInvalid => '祖先フォルダの整合性が不正です。';

  @override
  String get reviewNoticeAncestorTrashed => '親または祖先フォルダがごみ箱へ移動されているため操作できません。';

  @override
  String get reviewNoticeReuseDeletedMismatch =>
      '以前作成された文書の復元状態（deleted=1）が一致しません。';

  @override
  String get reviewNoticeReuseWorkKindMismatch =>
      '以前作成された文書の所属作品または種別が提案と一致しません。';

  @override
  String get reviewNoticeReuseParentChanged =>
      '以前作成された文書の配置先フォルダが提案時の配置先から変更されているため再適用できません。';

  @override
  String get reviewNoticeReuseTitleChanged =>
      '以前作成された文書のタイトルが変更されているため再適用できません。';

  @override
  String get reviewNoticeReuseBodyChanged =>
      '以前作成された文書の本文が編集されているため、安全のため再適用を停止しました。';

  @override
  String get reviewNoticeReuseDraftExists => '以前作成された文書に未確定の下書きがあるため再適用できません。';

  @override
  String reviewNoticePositionOutOfRange(Object maxCount, Object position) {
    return '指定された配置位置（$position）が現在のフォルダ内件数（0〜$maxCount）の範囲外です。無言で末尾配置せず停止しました。';
  }

  @override
  String get reviewNoticeGuiComposing => 'IMEで日本語変換中です。変換を確定してから実行してください。';

  @override
  String get reviewNoticeGuiSaving => '保存処理が実行中です。完了してから再試行してください。';

  @override
  String get reviewNoticeGuiSaveFailed =>
      '対象文書で保存エラーが発生しています。エラーを解消してから実行してください。';

  @override
  String get reviewNoticeGuiRecoveredDraft =>
      '対象文書に未確定の復旧下書きがあります。保存または破棄してから実行してください。';

  @override
  String get reviewNoticeGuiDirty =>
      '対象文書に未保存の編集内容があります。現在の原稿を保持するか、保存後に再確認してください。';

  @override
  String reviewNoticeGuiRevMismatch(Object dbRev, Object editorRev) {
    return 'エディタの基準リビジョン（rev $editorRev）がDB最新（rev $dbRev）と一致しません。';
  }

  @override
  String get reviewNoticeGuiBodyMismatch => 'エディタ上の本文とDB確定本文が一致しません。';

  @override
  String get reviewNoticeGuiRefsMismatch => 'エディタ上の参照・アンカー情報がDB確定状態と一致しません。';

  @override
  String reviewNoticeDiffTokensExceeded(Object limit) {
    return '変更行数が部分採用の安全上限（$limit トークン）を超えたため、部分採用を停止しました。全文適用または手動編集をご利用ください。';
  }

  @override
  String reviewNoticeDiffStepsExceeded(Object limit) {
    return '差分探索が安全上限（$limit ステップ）を超えたため、部分採用を停止しました。全文適用または手動編集をご利用ください。';
  }

  @override
  String get replaceBlockedEmptySearch => '検索文字列を入力してください。';

  @override
  String get replaceBlockedSameText => '検索文字列と置換後の文字列が同じです。';

  @override
  String get replaceBlockedInvalidUnicode => '検索・置換文字列のUnicode境界が不正です。';

  @override
  String replaceBlockedMidGrapheme(Object name) {
    return '「$name」に文字の途中で一致する箇所があります。';
  }

  @override
  String replaceBlockedHasDraft(Object name) {
    return '「$name」に下書きがあります。保存または競合の解消後にやり直してください。';
  }

  @override
  String replaceBlockedLinkOverlap(Object name) {
    return '「$name」のリンク・アンカーに重なる一致があります。範囲を確認してください。';
  }

  @override
  String replaceBlockedLinkBoundary(Object name) {
    return '「$name」のリンク・アンカーの境界を維持できません。';
  }

  @override
  String get replaceBlockedDocChanged =>
      'プレビュー後に文書または版が変わりました。もう一度プレビューしてください。';

  @override
  String get replaceBlockedHistoryChanged => '文書または現在の版が変わりました。履歴を開き直してください。';

  @override
  String get defaultExportDbFilename => '創作机.db';

  @override
  String get defaultRescueTxtFilename => '未保存原稿.txt';

  @override
  String historyDiagEventScopeMismatch(Object eventId) {
    return 'イベント $eventId の所属変更セットまたは提案IDが一致しません。';
  }

  @override
  String historyDiagEventTargetMissing(Object eventId, Object targetEventId) {
    return 'イベント $eventId が存在しないまたは後続のイベント $targetEventId を参照しています。';
  }

  @override
  String historyDiagConflictOutcomeInvalid(Object eventId) {
    return 'conflict_blocked イベント $eventId の outcome が不正です。';
  }

  @override
  String historyDiagInvalidTransition(
    Object eventId,
    Object operation,
    Object state,
  ) {
    return 'イベント $eventId ($operation) が不正な状態 $state から実行されています。';
  }

  @override
  String historyDiagUndoMismatch(Object eventId) {
    return 'イベント $eventId (undo) の状態または対象イベントが整合しません。';
  }

  @override
  String historyDiagRedoMismatch(Object eventId) {
    return 'イベント $eventId (redo) の状態または対象イベントが整合しません。';
  }

  @override
  String historyDiagConfirmTargetMismatch(Object eventId) {
    return 'イベント $eventId (confirm) の対象イベントが最新と一致しません。';
  }

  @override
  String historyDiagUnconfirmTargetMismatch(Object eventId) {
    return 'イベント $eventId (unconfirm) の対象イベントが最新と一致しません。';
  }

  @override
  String historyDiagUnknownOperation(Object operation) {
    return '未知の操作種別です: $operation';
  }

  @override
  String historyDiagNonPendingWithoutEvents(Object proposalId) {
    return 'イベント0件の提案 $proposalId に非pendingの状態行が存在します。';
  }

  @override
  String historyDiagProjectionMismatch(Object proposalId) {
    return '提案 $proposalId の状態投影テーブルがイベント履歴の再構築結果と一致しません。';
  }

  @override
  String get partialApplyErrNoChanges => '変更案と基準本文に差分がありません。';

  @override
  String get partialApplyErrEmptySelection => '適用する変更箇所を1件以上選択してください。';

  @override
  String partialApplyErrUnknownHunkId(Object hunkId) {
    return '不明な変更箇所IDが指定されました: $hunkId';
  }

  @override
  String get partialApplyErrUnsupported =>
      'この変更案は部分採用できません。全文適用または手動編集をご利用ください。';

  @override
  String get partialApplyErrInvalidHunkRange => '選択された変更範囲が重複または不正な順序です。';

  @override
  String get partialApplyErrGraphemeBoundary =>
      '選択された変更箇所の境界が書記素クラスタの途中にあるため自動適用を停止しました。';

  @override
  String get partialApplyErrCrlfFusion =>
      '部分採用の境界で単独のCRとLFが結合して改行種別が変化するため自動適用を停止しました。';

  @override
  String get partialApplyErrFullApplyMismatch =>
      '全選択の合成結果が提案本文と一致しませんでした。安全のため停止しました。';

  @override
  String get partialApplyErrResultGraphemeFusion =>
      '部分採用の連結境界で結合文字または書記素が融合するため自動適用を停止しました。';
}
