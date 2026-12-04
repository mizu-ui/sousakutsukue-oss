// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => '創作机';

  @override
  String get appEvaluationTitle => '創作机 v0.1.3 評估版';

  @override
  String get appProjectValidationTitle => '創作机 專案驗證';

  @override
  String get commonCancel => '取消';

  @override
  String get commonCancelAction => '取消';

  @override
  String get commonClose => '關閉';

  @override
  String get commonConfirm => '確定';

  @override
  String get commonSave => '儲存';

  @override
  String get commonDelete => '刪除';

  @override
  String get commonRename => '重新命名';

  @override
  String get commonMove => '移動';

  @override
  String get commonMoveUp => '上移';

  @override
  String get commonMoveDown => '下移';

  @override
  String get commonBack => '返回';

  @override
  String get commonExecute => '執行';

  @override
  String get commonRetry => '重試';

  @override
  String get commonName => '名稱';

  @override
  String get commonWork => '作品';

  @override
  String get commonDocument => '文件';

  @override
  String get commonFolder => '資料夾';

  @override
  String get commonWorkRoot => '作品根目錄';

  @override
  String get commonWorkRootShort => '作品根目錄';

  @override
  String get commonTrash => '垃圾桶';

  @override
  String get commonMoveToTrash => '移至垃圾桶';

  @override
  String get commonEdit => '編輯';

  @override
  String get commonReference => '參照';

  @override
  String get commonProcessing => '處理中…';

  @override
  String get commonUnknown => '不明';

  @override
  String get settingsTitle => '設定';

  @override
  String get appearanceSettingsTitle => '外觀設定';

  @override
  String get appearanceSystem => '跟隨系統設定';

  @override
  String get appearanceLight => '淺色';

  @override
  String get appearanceDark => '深色';

  @override
  String get appearanceSaveFailed => '無法儲存外觀設定。';

  @override
  String get languageSettingsTitle => '顯示語言';

  @override
  String get languageSystem => '跟隨系統設定';

  @override
  String get languageJapanese => '日本語';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageTraditionalChinese => '繁體中文';

  @override
  String get languageSaveFailed => '無法儲存顯示語言設定。';

  @override
  String get settingsMenuTooltip => '檔案與設定';

  @override
  String get settingsLanguageAndAppearance => '顯示語言與外觀';

  @override
  String libraryOpenFailedWithError(Object error) {
    return '無法開啟資料庫。\n$error';
  }

  @override
  String get libraryOpenFailedTitle => '無法開啟資料庫';

  @override
  String get libraryOpenFailedHint => '原始檔案均會保留。請選擇要開啟的檔案或還原方式。';

  @override
  String get libraryOpenTitle => '開啟資料庫';

  @override
  String get libraryReregisterTitle => '要重新登錄目錄嗎？';

  @override
  String libraryReregisterBody(Object name) {
    return '已選取的資料庫：$name\n系統將保留現有目錄，並登錄至新的目錄檔案。';
  }

  @override
  String get libraryInspectAndReregister => '檢查並重新登錄';

  @override
  String get libraryRestoreFromBackup => '從 SQLite 備份還原';

  @override
  String get libraryCreateRecoveryTitle => '要建立空白的還原用資料庫嗎？';

  @override
  String get libraryCreateRecoveryBody => '將以新名稱建立資料庫並切換目標，原始檔案會完整保留。';

  @override
  String get libraryCreateWithNewName => '以新名稱建立';

  @override
  String get libraryCreateRecoveryButton => '建立空白還原資料庫';

  @override
  String get statusSaved => '已儲存';

  @override
  String get statusSaving => '儲存中…';

  @override
  String get statusDraftRestoredUnsaved => '已還原草稿（未儲存）';

  @override
  String get statusDraftConflicted => '舊版草稿（與原稿衝突）';

  @override
  String get statusAiProposalSynced => '已同步 AI 變更提案';

  @override
  String statusSaveFailedKeptDraft(Object detail) {
    return '儲存失敗（已保留草稿）：$detail';
  }

  @override
  String get statusSaveConflictKeptDraft => '儲存衝突（已保留草稿）';

  @override
  String get statusDraftSavedUnsaved => '草稿已暫存（尚未正式儲存）';

  @override
  String statusDraftWriteFailed(Object detail) {
    return '草稿寫入失敗：$detail';
  }

  @override
  String statusSaveAndDraftFailed(Object draftError, Object saveError) {
    return '儲存失敗：$saveError／草稿寫入失敗：$draftError';
  }

  @override
  String get statusComposingUnsaved => '未儲存，請先確認輸入法組字後再儲存。';

  @override
  String deskEditingTitle(Object name) {
    return '編輯中：$name';
  }

  @override
  String get deskDocumentListTooltip => '文件清單';

  @override
  String get deskProjectListTooltip => '專案清單';

  @override
  String get deskTitleSearchTooltip => '尋找文件標題';

  @override
  String get deskWorkSearchTooltip => '尋找整部作品';

  @override
  String get deskDocFindTooltip => '在文件中尋找';

  @override
  String get deskAiProposalsTooltip => 'AI 變更提案';

  @override
  String get deskReplaceTooltip => '尋找與取代';

  @override
  String get deskExpandCollapseTooltip => '展開／摺疊';

  @override
  String get deskOpenInReference => '在參照窗格開啟';

  @override
  String get deskSelectWorkHint => '選取作品';

  @override
  String get deskNewWork => '新增作品';

  @override
  String get deskNewFolder => '新增資料夾';

  @override
  String get deskNewDocument => '新增文件';

  @override
  String get deskWorkActionsTooltip => '作品操作';

  @override
  String get deskRenameWork => '重新命名作品';

  @override
  String get deskTrashWork => '將作品移至垃圾桶';

  @override
  String get deskMoveDestination => '移動目標';

  @override
  String get deskEmptySelectDocument => '請選取要撰寫的文件';

  @override
  String get deskEmptyNoWorksInProject => '此專案中沒有可顯示的作品';

  @override
  String get deskEmptyCreateWorkToStart => '建立作品以開始寫作';

  @override
  String get deskCharacterCountSuffix => ' 字';

  @override
  String get deskSplitClose => '取消分割';

  @override
  String get deskSplitOpen => '左右分割';

  @override
  String get deskReturnToEditor => '返回編輯';

  @override
  String get deskShowReference => '顯示參照';

  @override
  String get deskCloseTab => '關閉分頁';

  @override
  String get deskCloseReferenceTab => '關閉參照分頁';

  @override
  String deskReferenceReadOnlyHeader(Object title) {
    return '參照（唯讀）· $title';
  }

  @override
  String get deskWriteFromHere => '從這裡開始寫作';

  @override
  String get deskOpenLink => '開啟連結';

  @override
  String get deskImeReconvert => '重新轉換';

  @override
  String get menuImportLegacySqlite => '匯入舊版 SQLite';

  @override
  String get menuExportSqlite => '匯出 SQLite';

  @override
  String get menuRestoreExportedSqlite => '從匯出的 SQLite 還原';

  @override
  String get menuSwitchLibrary => '切換資料庫';

  @override
  String get menuEditDefaultCategories => '編輯預設分類';

  @override
  String get menuAddBookmark => '新增書籤';

  @override
  String get menuBookmarkList => '書籤清單';

  @override
  String get menuPreviousEditPos => '返回上一個編輯位置';

  @override
  String get menuNextEditPos => '前往下一個編輯位置';

  @override
  String get menuRecentEditPos => '最近的編輯位置';

  @override
  String get menuResumeFromDraft => '從草稿繼續';

  @override
  String get menuDocumentHistory => '本文修訂歷史';

  @override
  String get menuRescueTextToTxt => '將目前本文備份為 TXT';

  @override
  String get menuCheckSqliteIntegrity => '檢查 SQLite 完整性';

  @override
  String get msgSqliteIntegrityPassed => 'SQLite 完整性檢查通過。';

  @override
  String get msgWorkChanged => '使用中的作品已變更。';

  @override
  String get msgFinishImeAndSave => '請先確認輸入法組字並等待儲存完成後再操作。';

  @override
  String get msgSaveTargetDocFirst => '請先儲存編輯中的目標文件後再操作。';

  @override
  String get msgDocRevisionChanged => '開啟中的文件修訂版本已變更，請重新開啟文件。';

  @override
  String msgReplaceCompleted(Object docCount, Object matchCount) {
    return '已在 $docCount 份文件中取代 $matchCount 處。';
  }

  @override
  String get msgReplaceSaveFailed => '無法儲存取代結果，已中止目標文件的取代操作。';

  @override
  String msgRevisionRestored(Object revision) {
    return '已還原第 $revision 版的本文。';
  }

  @override
  String get msgHistoryLoadOrRestoreFailed => '無法讀取修訂歷史或儲存還原結果。';

  @override
  String get msgBodyChangedAfterSearch => '搜尋後本文已變更，請重新搜尋。';

  @override
  String get msgWaitImeOrSaveBeforeSwitch => '請先完成輸入法組字或儲存後再切換。';

  @override
  String get msgDraftWriteErrorRescue => '無法寫入草稿，請重試或將本文備份至其他檔案。';

  @override
  String get msgOpenDocInfoWriteFailed => '無法寫入開啟中文件的狀態資訊。';

  @override
  String get msgFinishImeBeforeSwitch => '請先確認輸入法組字後再切換。';

  @override
  String get msgCheckLinkSourceRange => '請確認連結來源範圍。';

  @override
  String get msgTargetProjectUnknown => '無法確認目標所屬的專案。';

  @override
  String get msgTargetProjectUnregistered => '目標專案尚未登錄。';

  @override
  String get msgSourceProjectUnregistered => '參照來源專案尚未登錄。';

  @override
  String get msgDocMissingOrTrashed => '找不到文件，或文件位於垃圾桶中。';

  @override
  String get msgBrokenLinkDeleted => '連結已失效，參照目標或來源已被刪除。';

  @override
  String get msgReferencePositionUncertain => '無法確定參照位置，請確認目標文件的參照清單。';

  @override
  String get msgCheckPosition => '請確認位置。';

  @override
  String get dialogRestoreFromTrash => '從垃圾桶還原';

  @override
  String trashWorkPrefix(Object name) {
    return '作品 · $name';
  }

  @override
  String get msgRestoreParentFolderFirst => '請先還原上層資料夾。';

  @override
  String get msgRestoreWorkFirst => '請先從垃圾桶還原作品。';

  @override
  String get msgRestoreDocOrParentFirst => '請先從垃圾桶還原文件或上層資料夾。';

  @override
  String dialogImportLegacySummary(
    Object items,
    Object warnings,
    Object works,
  ) {
    return '$works 部作品・$items 份文件\n$warnings';
  }

  @override
  String get buttonImportAsCopy => '以複本匯入';

  @override
  String get buttonImportNormal => '一般匯入';

  @override
  String msgImportResult(Object count) {
    return '匯入結果：$count 部作品。既有的匯入結果維持顯示。';
  }

  @override
  String get msgSqliteExportedAndroid => '已將 SQLite 匯出至選取的位置。';

  @override
  String get msgSqliteExtRequired => '請指定 .db 或 .db.bak 檔案。';

  @override
  String msgSqliteExportedPath(Object path) {
    return '已匯出 SQLite。\n$path';
  }

  @override
  String msgTextRescuedPath(Object path) {
    return '已備份本文。\n$path';
  }

  @override
  String get dialogDefaultCategoriesTitle => '預設分類';

  @override
  String get dialogAddCategory => '新增分類';

  @override
  String get dialogRenameCategory => '重新命名分類';

  @override
  String get buttonResetToDefault => '重設為預設值';

  @override
  String get msgNoEditPosToMove => '沒有可移動的編輯位置。';

  @override
  String get msgNoRecentEditPos => '尚無最近的編輯位置。';

  @override
  String get msgPositionUnknown => '無法確認位置';

  @override
  String get msgCannotOpenDocument => '無法開啟此文件。';

  @override
  String get msgBodyChangedRecheckBookmark => '本文已變更，請確認位置後再新增書籤。';

  @override
  String get msgBookmarkWriteFailed => '無法寫入書籤。';

  @override
  String get dialogRenameBookmark => '重新命名書籤';

  @override
  String get bookmarkEmpty => '尚無書籤。';

  @override
  String get bookmarkStatusCheck => '請確認位置';

  @override
  String get bookmarkStatusValid => '有效';

  @override
  String get bookmarkStatusVerifyOnJump => '跳轉時比對';

  @override
  String get bookmarkDeletedDoc => '已刪除的文件';

  @override
  String get bookmarkNoDoc => '找不到文件';

  @override
  String bookmarkActionsTooltip(Object name) {
    return '書籤操作 · $name';
  }

  @override
  String get bookmarkOpenInEditor => '在編輯器開啟';

  @override
  String get bookmarkOpenInReference => '在參照窗格開啟';

  @override
  String get bookmarkResetToCurrent => '重設為目前位置';

  @override
  String get bookmarkNameOptional => '名稱（選填）';

  @override
  String lineStatus(Object current, Object total) {
    return '目前第 $current 行 / 共 $total 行';
  }

  @override
  String previewSingleLine(Object line) {
    return '第 $line 行';
  }

  @override
  String previewLineRange(Object end, Object start) {
    return '第 $start～$end 行';
  }

  @override
  String previewJumpUnselected(Object lineText, Object number) {
    return '變更 #$number（未採用・保留原文）· $lineText';
  }

  @override
  String previewJumpDeletionBoundary(Object lineText, Object number) {
    return '變更 #$number（刪除邊界）· $lineText';
  }

  @override
  String previewJumpAdopted(Object lineText, Object number) {
    return '變更 #$number（採用）· $lineText';
  }

  @override
  String get findMatchCountZero => '0 筆';

  @override
  String get findPrevTooltip => '上一個符合項目';

  @override
  String get findNextTooltip => '下一個符合項目';

  @override
  String get findCloseTooltip => '關閉尋找';

  @override
  String get workFindContinueFailed => '無法繼續搜尋，請重新搜尋。';

  @override
  String get workFindRunTooltip => '搜尋作品';

  @override
  String get workFindCloseTooltip => '關閉作品搜尋';

  @override
  String get workFindCancel => '中斷搜尋';

  @override
  String get workFindNoMatches => '此範圍內沒有符合項目。';

  @override
  String workFindDocHitCount(Object count, Object title) {
    return '$title · 文件內 $count 筆';
  }

  @override
  String get workFindLoadMore => '載入更多結果';

  @override
  String get titlePaletteNoMatches => '沒有符合的文件。';

  @override
  String titlePaletteOpenRefTooltip(Object name) {
    return '在參照窗格開啟 · $name';
  }

  @override
  String get replaceImeError => '請先確認尋找／取代欄位的輸入法組字。';

  @override
  String get replacePreviewFailed => '無法建立取代預覽。';

  @override
  String get replaceVerbDelete => '刪除';

  @override
  String get replaceVerbReplace => '取代';

  @override
  String replaceConfirmTitle(Object verb) {
    return '確定執行$verb嗎？';
  }

  @override
  String replaceConfirmBody(Object docCount, Object matchCount, Object verb) {
    return '將在 $docCount 份文件中$verb $matchCount 處。變更前的本文與內部參照會保留於修訂歷史中。';
  }

  @override
  String get replaceConfirmNotationWarning => '\n部分記法需要確認。系統將依預覽文字原樣儲存。';

  @override
  String replaceConfirmExecute(Object verb) {
    return '執行$verb';
  }

  @override
  String replaceDocHitCount(Object count, Object name) {
    return '$name · $count 筆';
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
    return '記法待確認 $count 處';
  }

  @override
  String get replaceSearchLabel => '尋找文字';

  @override
  String get replaceReplacementLabel => '取代文字';

  @override
  String get replaceScopeCurrentDoc => '目前文件';

  @override
  String get replaceScopeWholeWork => '整部作品';

  @override
  String replaceSummaryCounts(Object docCount, Object matchCount) {
    return '$matchCount 筆 / $docCount 份文件';
  }

  @override
  String get replaceSummaryFirstMatchNote => ' · 各文件首處符合附近';

  @override
  String get replacePreviewButton => '預覽';

  @override
  String get replaceReviewButton => '確認取代';

  @override
  String historyRevisionLabel(Object revision) {
    return '第 $revision 版';
  }

  @override
  String historyRevisionCurrentLabel(Object revision) {
    return '第 $revision 版（目前）';
  }

  @override
  String historyRevisionBodyTitle(Object revision) {
    return '第 $revision 版本文';
  }

  @override
  String get historyRestoreAsNewRevision => '還原為新修訂版本';

  @override
  String get backlinksHeader => '此文件的反向連結';

  @override
  String get backlinksEmpty => '尚無反向連結。';

  @override
  String get backlinksWholeDocument => '整份文件';

  @override
  String get backlinksAnchorLost => '錨點已遺失';

  @override
  String get backlinksCannotOpenDoc => '無法開啟文件';

  @override
  String backlinksCountLabel(Object count) {
    return '反向連結 $count 筆';
  }

  @override
  String get refStatusActive => '正常';

  @override
  String get refStatusNeedsReview => '待確認';

  @override
  String get refStatusRangeLost => '參照範圍遺失';

  @override
  String get refSelectLinkSourceRange => '請先在本文中選取連結來源範圍。';

  @override
  String get refMenuTooltip => '內部連結與錨點';

  @override
  String get refCreateAnchor => '建立錨點';

  @override
  String get refAnchorList => '錨點清單';

  @override
  String get refAddInternalLink => '新增內部連結';

  @override
  String get refInternalLinkList => '內部連結清單';

  @override
  String get refSelectAnchorRange => '請先在本文中選取錨點範圍。';

  @override
  String get refAnchorNameLabel => '錨點名稱';

  @override
  String get refSelectLinkOrOpenList => '請在本文中點選連結位置，或從內部連結清單開啟。';

  @override
  String get refListEmpty => '尚無登錄項目。';

  @override
  String get refRenameShort => '改名';

  @override
  String get refChangeTarget => '變更目標';

  @override
  String get refReassignSelection => '重新指定至選取範圍';

  @override
  String get refUnlink => '解除連結';

  @override
  String get refBrokenDocMissing => '連結失效（找不到文件或位於垃圾桶中）';

  @override
  String refBrokenAnchorMissing(Object label) {
    return '$label / 連結失效（找不到錨點）';
  }

  @override
  String get refTargetDialogTitle => '內部連結目標';

  @override
  String get refLinkToWholeDoc => '連結至整份文件';

  @override
  String get refSelectAnchorHint => '選取錨點';

  @override
  String get reviewScreenTitle => '審查與套用 AI 變更提案';

  @override
  String get reviewRefreshTooltip => '重新整理';

  @override
  String get reviewEmptyMessage => '此作品（或資料庫）尚未登錄任何 AI 變更提案。';

  @override
  String reviewOperationError(Object error) {
    return '操作時發生錯誤：$error';
  }

  @override
  String get reviewReasonOptional => '原因（選填）';

  @override
  String get reviewConfirmFullApplyTitle => '確認全文套用';

  @override
  String get reviewConfirmPartialApplyTitle => '確認部分採用';

  @override
  String reviewConfirmApplyBody(Object notes) {
    return '請確認以下注意事項。確定要套用至正式原稿嗎？\n\n$notes';
  }

  @override
  String get reviewConfirmApplyButton => '套用';

  @override
  String reviewCreateDocSuccess(Object title) {
    return '已正式登錄新文件「$title」。';
  }

  @override
  String reviewFullApplySuccess(Object title) {
    return '已將變更提案全文套用至「$title」。';
  }

  @override
  String reviewPartialApplySuccess(Object count, Object title) {
    return '已將選取的 $count 處部分採用至「$title」。';
  }

  @override
  String get reviewBatchApplyTitle => '批次套用多份文件';

  @override
  String reviewBatchApplyBody(Object count) {
    return '將在單一交易中批次套用 $count 筆尚未套用的提案。若中途有任何一筆衝突或失敗，全部變更都將回復。確定執行嗎？';
  }

  @override
  String get reviewBatchApplyConfirm => '執行批次套用';

  @override
  String reviewBatchApplySuccess(Object count) {
    return '已批次套用 $count 筆提案。';
  }

  @override
  String get reviewRejectTitle => '不採用 AI 變更提案';

  @override
  String get reviewRejectHint => '例：文風與作品不符故不採用';

  @override
  String reviewRejectSuccess(Object title) {
    return '已將「$title」的變更提案記錄為不採用（提案歷史會完整保留）。';
  }

  @override
  String reviewUndoSuccess(Object title) {
    return '已復原「$title」的套用（Undo）。';
  }

  @override
  String reviewRedoSuccess(Object title) {
    return '已重新套用「$title」的變更（Redo）。';
  }

  @override
  String reviewConfirmDecisionSuccess(Object title) {
    return '已確認「$title」的作者決定（過去歷史會完整保留）。';
  }

  @override
  String get reviewUnconfirmTitle => '取消確認';

  @override
  String get reviewUnconfirmBody =>
      '不會刪除過去的確認記錄，而是新增一筆「取消確認」事件並回復為未確認狀態。確定繼續嗎？';

  @override
  String get reviewUnconfirmConfirm => '取消確認';

  @override
  String get reviewUnconfirmSuccess => '已取消確認並回復為未確認狀態（已追加歷史記錄）。';

  @override
  String reviewChangeSetListHeader(Object count) {
    return 'AI 變更集清單（$count 筆）';
  }

  @override
  String get reviewChangeSetDrafting => '草擬中';

  @override
  String reviewChangeSetMeta(
    Object createCount,
    Object editCount,
    Object summary,
  ) {
    return '編輯 $editCount / 新增 $createCount · $summary';
  }

  @override
  String reviewSubmittedAt(Object time) {
    return '\n提交：$time';
  }

  @override
  String reviewLastActionAt(Object time) {
    return ' / 最後操作：$time';
  }

  @override
  String reviewProposalListHeader(Object count) {
    return '提案文件清單（$count 份）';
  }

  @override
  String reviewBatchApplyButton(Object count) {
    return '批次套用 ($count)';
  }

  @override
  String get reviewKindCreateDoc => '新增文件提案';

  @override
  String get reviewKindEditDoc => '本文修改提案';

  @override
  String get reviewConflictTag => '（衝突停止）';

  @override
  String get reviewSelectProposalPrompt => '請從左側清單選取變更提案。';

  @override
  String reviewRationale(Object rationale) {
    return '變更原因：$rationale';
  }

  @override
  String reviewPlacement(Object folder, Object position) {
    return '配置位置：$folder（順序：$position）';
  }

  @override
  String get reviewPositionTail => '末尾';

  @override
  String reviewRevisionCompare(Object baseRev, Object currentRev) {
    return '基準修訂版本：rev $baseRev / 目前資料庫：rev $currentRev';
  }

  @override
  String reviewBaseSha(Object sha) {
    return '基準 SHA：$sha';
  }

  @override
  String reviewProposedSha(Object sha) {
    return '提案 SHA：$sha';
  }

  @override
  String reviewConflictBanner(Object messages) {
    return '因發生衝突已停止套用：\n$messages';
  }

  @override
  String get reviewTabDiff => '差異與部分採用';

  @override
  String get reviewTabPreview => '完成本文預覽與影響';

  @override
  String get reviewTabHistory => '作者決定歷史';

  @override
  String get reviewApplyAllButton => '全文套用';

  @override
  String reviewApplySelectedButton(Object selected, Object total) {
    return '部分採用 ($selected/$total)';
  }

  @override
  String get reviewRegisterNewDocButton => '正式登錄新文件';

  @override
  String get reviewRejectButton => '不採用';

  @override
  String get reviewUndoButton => '復原套用 (Undo)';

  @override
  String get reviewRedoButton => '重新套用 (Redo)';

  @override
  String get reviewConfirmButton => '確認決定';

  @override
  String get reviewUnconfirmButton => '取消確認';

  @override
  String reviewNewDocTitle(Object title) {
    return '新文件標題：$title';
  }

  @override
  String get reviewNoDiff => '基準本文與提案本文之間沒有差異。';

  @override
  String get reviewSelectAllHunks => '全選變更';

  @override
  String get reviewClearAllHunks => '取消全選';

  @override
  String reviewSelectionSummary(
    Object selected,
    Object total,
    Object unselected,
  ) {
    return '已選取：$selected / $total 處（未選取 $unselected 處將保留原文）';
  }

  @override
  String get reviewHunkKindInsert => '新增';

  @override
  String get reviewHunkKindDelete => '刪除';

  @override
  String get reviewHunkKindReplace => '變更';

  @override
  String reviewHunkHeader(
    Object end,
    Object kind,
    Object number,
    Object start,
  ) {
    return '變更 #$number（$kind · 第 $start～$end 行）';
  }

  @override
  String get reviewSelectRangeToHere => '連續選取至此';

  @override
  String get reviewJumpToPreview => '在完成本文查看';

  @override
  String get reviewChipAdopted => '採用';

  @override
  String get reviewChipKeepOriginal => '不採用（保留原文）';

  @override
  String get reviewInlineDiffPrefix => '行內差異：';

  @override
  String get reviewSelectAtLeastOne => '請至少選取 1 處變更以預覽完成本文。';

  @override
  String get reviewAllUnselectedNotice =>
      '目前所有變更皆未選取（正顯示保留原文預覽 · 如要套用請至少選取 1 處）。';

  @override
  String reviewPreviewSummary(Object selected, Object sha, Object unselected) {
    return '採用：$selected 處 / 未採用：$unselected 處 / 結果 SHA：$sha';
  }

  @override
  String reviewRefImpactsHeader(Object count) {
    return '對錨點與內部連結的影響（$count 筆）';
  }

  @override
  String reviewRefImpactTitle(Object kind, Object name) {
    return '$kind：$name';
  }

  @override
  String get reviewResultBodyHeader => '套用後的完成本文';

  @override
  String get reviewHistoryEmpty => '此提案尚無作者決定歷史。';

  @override
  String reviewHistoryTime(Object time) {
    return '時間：$time';
  }

  @override
  String reviewHistoryConflictCode(Object code) {
    return '\n衝突代碼：$code';
  }

  @override
  String reviewHistoryMemo(Object memo) {
    return '\n備註：$memo';
  }

  @override
  String get proposalStatePending => '尚未決定';

  @override
  String get proposalStateAppliedUnconfirmed => '已套用（未確認）';

  @override
  String get proposalStateUndoneUnconfirmed => '已復原套用（未確認）';

  @override
  String get proposalStateRejectedUnconfirmed => '不採用（未確認）';

  @override
  String get proposalStateAppliedConfirmed => '已確認套用';

  @override
  String get proposalStateRejectedConfirmed => '已確認不採用';

  @override
  String get opApply => '全文套用';

  @override
  String get opPartialApply => '部分採用';

  @override
  String get opReject => '不採用';

  @override
  String get opUndo => '復原套用 (Undo)';

  @override
  String get opRedo => '重新套用 (Redo)';

  @override
  String get opConfirm => '確認決定';

  @override
  String get opUnconfirm => '取消確認';

  @override
  String get opConflictBlocked => '因衝突停止';

  @override
  String get csSummaryDrafting => 'AI 草擬中';

  @override
  String get csSummaryAllConfirmed => '全數已確認';

  @override
  String csSummaryPendingCount(Object count) {
    return '待決定 $count 筆';
  }

  @override
  String get csSummaryUnconfirmed => '尚有未確認';

  @override
  String get evalUnsupportedPlatform => '此評估版支援 Windows 與 Android。';

  @override
  String get evalWindowsDataDirError => '無法確認 Windows 本機資料目錄。';

  @override
  String evalLaunchFailed(Object error) {
    return '無法啟動評估版。\n$error';
  }

  @override
  String get projectFileTypeZip => '作品 ZIP';

  @override
  String get projectFileTypeLegacySqlite => '舊版 SQLite';

  @override
  String get projectErrConflictSameId => '已有相同 ID 但內容不同的作品登錄，未變更既有作品。';

  @override
  String get projectErrOutputExists => '目標位置已存在同名檔案。';

  @override
  String projectErrProcessFile(Object code) {
    return '無法處理選取的檔案。請確認檔案格式與可用空間後重新選取。\n（$code）';
  }

  @override
  String projectErrFileAccess(Object message) {
    return '無法存取檔案，請確認儲存位置或存取權限。\n$message';
  }

  @override
  String get projectErrSelectZip => '請選取創作机作品 ZIP 檔案。';

  @override
  String get projectErrSelectLegacySqlite => '請選取舊版資料庫的 SQLite 檔案。';

  @override
  String get projectNoticeZipImported => '已登錄作品 ZIP。';

  @override
  String get projectNoticeZipAlreadyRegistered => '已登錄相同內容的作品。';

  @override
  String get projectNoticeAllWorksMigrated => '已比對並登錄所有作品供編輯，舊版資料庫已完整保全。';

  @override
  String get projectInspectLegacyTitle => '檢視舊版資料庫內容';

  @override
  String get projectInspectLegacyBody =>
      '將開啟所選舊版 SQLite 的暫時複本。於暫時複本中的編輯將會捨棄，且不會反映至舊版資料庫。';

  @override
  String get projectSelectLegacySqliteButton => '選取舊版 SQLite';

  @override
  String get projectErrMustBeLegacySqlite => '請選取舊版 SQLite 檔案。';

  @override
  String get projectListTitle => '專案清單';

  @override
  String get projectEvalSampleHint => '請使用評估用範例或複本。作品 ZIP 未壓縮上限為 64 MiB。';

  @override
  String get projectMigrateFromLegacy => '從舊版 SQLite 移轉';

  @override
  String get projectImportZip => '匯入作品 ZIP';

  @override
  String get projectInspectPreservedLegacy => '檢視保全的舊版資料庫';

  @override
  String get projectReinspectList => '重新檢查清單';

  @override
  String projectPendingMigrations(Object count) {
    return '尚有 $count 筆未完成登錄的移轉，可選取相同舊版 SQLite 重試。';
  }

  @override
  String get projectEmptyList =>
      '尚無已登錄的專案。請點選「建立新專案」從頭開始寫作，或匯入舊 SQLite／作品 ZIP。';

  @override
  String get projectRejectedHeader => '無法參照／損毀／衝突';

  @override
  String projectItemTitle(Object name) {
    return '$name 的專案';
  }

  @override
  String projectDuplicateSuffix(Object index) {
    return '（同名 $index）';
  }

  @override
  String projectItemSubtitle(Object name, Object status) {
    return '作品：$name\n$status';
  }

  @override
  String get projectStatusSelected => '使用中・已登錄';

  @override
  String get projectStatusRegistered => '已登錄';

  @override
  String get projectDetailsTooltip => '專案詳細資訊';

  @override
  String projectDetailsBody(Object id, Object path, Object workId) {
    return '專案 ID：$id\n作品 ID：$workId\n儲存位置：$path';
  }

  @override
  String get projectExportZipTooltip => '匯出作品 ZIP';

  @override
  String get projectNoticeZipExported => '已匯出作品 ZIP。';

  @override
  String get projectMigrationPreviewTitle => '舊版資料庫移轉預覽';

  @override
  String get projectLegacyNovelAppDesc => '舊版小說 App SQLite（識別碼 0、版本 10）';

  @override
  String projectDirectMigrationCounts(Object documents, Object works) {
    return '將完整移轉 $works 部作品與 $documents 份文件。';
  }

  @override
  String get projectDirectMigrationPreserve => '分類、舊 ID、舊版號、日期時間與額外欄位皆會保留原始值。';

  @override
  String projectDirectMigrationMetadata(Object count) {
    return '共 $count 筆共用中繼資料將隨原始匯入組完整保全。';
  }

  @override
  String get projectDirectMigrationDedup => '相同的備份不會重複登錄；不同備份會視為獨立匯入。';

  @override
  String get projectNoWorksToMigrate => '沒有可移轉的作品。';

  @override
  String get projectLegacyDeskSqlite => '舊版創作机 SQLite';

  @override
  String projectSqliteFormatHeader(Object appId, Object label, Object version) {
    return '$label（識別碼 $appId、版本 $version）';
  }

  @override
  String get projectCannotMigrateInvalid => '因無法確認格式、版本或資料完整性，無法進行移轉。';

  @override
  String projectLegacyCounts(
    Object documents,
    Object drafts,
    Object revisions,
    Object works,
  ) {
    return '作品 $works 部、文件 $documents 份、修訂歷史 $revisions 筆、草稿 $drafts 筆。';
  }

  @override
  String projectCrossRefCounts(Object cross, Object unresolved) {
    return '跨作品參照 $cross 筆、未解析 $unresolved 筆。';
  }

  @override
  String projectWorkMigrationEntry(Object id, Object name, Object status) {
    return '作品：$name（$id）\n$status';
  }

  @override
  String get projectWorkRegisterSeparate => '登錄為獨立專案';

  @override
  String get projectWorkDestinationUnset => '移轉目標未定';

  @override
  String projectIssueCheck(Object code) {
    return '檢查：$code';
  }

  @override
  String projectIssueMigration(Object code) {
    return '移轉：$code';
  }

  @override
  String projectTempSpaceEstimate(Object mib) {
    return '預估暫存空間約 $mib MiB。作品 ZIP 上限為 64 MiB。';
  }

  @override
  String get projectMigrationNonDestructiveNote =>
      '不會修改原始 SQLite，將在工作區中建立各作品資料夾與獨立 SQLite。';

  @override
  String get projectMigrateAllButton => '移轉所有作品';

  @override
  String get projectErrInvalidActiveRange =>
      '已停止作品 ZIP 匯出／資料一致性驗證（診斷代碼：invalid_active_range）。正文與有效裝飾或參照範圍的位置不一致，為防止資料受損已中止處理。原始作品資料未被修改，請確認相關文件的裝飾與參照狀態。';

  @override
  String get projectCreateNewButton => '建立新專案';

  @override
  String get projectCreateTitle => '建立新專案';

  @override
  String get projectCreateDescription => '建立新的作品專案。專案名稱與作品名稱共用同一個顯示名稱。';

  @override
  String get projectNameFieldLabel => '專案名稱（作品名稱）';

  @override
  String get projectNameFieldHint => '例：新的故事';

  @override
  String get projectCreateAction => '建立';

  @override
  String projectNoticeCreated(Object name) {
    return '已建立新專案「$name」。';
  }

  @override
  String get projectErrNameEmpty => '請輸入專案名稱（作品名稱）。';

  @override
  String get projectErrNameTooLong => '專案名稱（作品名稱）請輸入 120 字以內。';

  @override
  String get projectErrNameControlChars => '名稱不可包含控制字元（換行、Tab 等）。';

  @override
  String get projectMenuTooltip => '專案管理選單';

  @override
  String get projectActionRename => '重新命名';

  @override
  String get projectActionUnregister => '取消登錄';

  @override
  String get projectActionDelete => '刪除（可還原）';

  @override
  String get projectRenameTitle => '變更專案名稱（作品名稱）';

  @override
  String get projectRenameDescription =>
      '變更專案與作品的顯示名稱。正文、修訂歷程、參照、識別碼與儲存資料夾皆不會變更。';

  @override
  String get projectRenameAction => '變更';

  @override
  String projectNoticeRenamed(Object name) {
    return '已將專案名稱變更為「$name」。';
  }

  @override
  String get projectUnregisterTitle => '取消登錄專案';

  @override
  String projectUnregisterBody(Object name) {
    return '將「$name」從專案清單中取消登錄。作品資料不會被刪除，日後可隨時從「已取消登錄」清單重新登錄。';
  }

  @override
  String get projectUnregisterAction => '取消登錄';

  @override
  String projectNoticeUnregistered(Object name) {
    return '已將「$name」從清單取消登錄（作品資料已保留）。';
  }

  @override
  String projectUnregisteredListButton(Object count) {
    return '已取消登錄（$count）';
  }

  @override
  String get projectUnregisteredListTitle => '已取消登錄的專案';

  @override
  String get projectUnregisteredListEmpty => '沒有已取消登錄的專案。';

  @override
  String get projectReregisterAction => '重新登錄';

  @override
  String projectNoticeReregistered(Object name) {
    return '已重新登錄「$name」。';
  }

  @override
  String get projectDeleteTitle => '刪除專案（可還原）';

  @override
  String projectDeleteBody(Object name) {
    return '將「$name」移至已刪除清單。該專案將從主清單隱藏，但作品資料庫、正文與歷程皆會完整保留，隨時可還原（與取消登錄不同，將標記為已刪除狀態）。';
  }

  @override
  String projectDeleteDraftWarning(Object count) {
    return '注意：此專案仍有 $count 筆未確定草稿。刪除後草稿仍會保留，如有需要請先儲存。';
  }

  @override
  String get projectDeleteAction => '刪除';

  @override
  String projectNoticeDeleted(Object name) {
    return '已刪除「$name」（可從已刪除清單還原）。';
  }

  @override
  String projectTrashListButton(Object count) {
    return '已刪除（$count）';
  }

  @override
  String get projectTrashListTitle => '已刪除的專案（可還原）';

  @override
  String get projectTrashListNote =>
      '為防止誤操作導致作品遺失，已刪除的專案不會自動永久清除。需要時可點選「還原」恢復原狀。';

  @override
  String get projectTrashListEmpty => '沒有已刪除的專案。';

  @override
  String get projectRestoreAction => '還原';

  @override
  String projectNoticeRestored(Object name) {
    return '已還原「$name」。';
  }

  @override
  String get csSummaryDraftingNotApplicable => '草擬中（無法套用）';

  @override
  String get csSummaryDigestMismatch => '摘要不符（操作停止）';

  @override
  String get csSummaryHasConflict => '有衝突（需要確認）';

  @override
  String get csSummaryNoProposals => '無提案';

  @override
  String get csSummaryPending => '尚未決定';

  @override
  String csSummaryInProgress(Object confirmed, Object total) {
    return '處理中（已確認 $confirmed/$total）';
  }

  @override
  String get refImpactPreexistingRangeLost => '套用前即已處於「參照範圍遺失」狀態。';

  @override
  String get refImpactPreexistingNeedsReview => '套用前即已處於「待確認」狀態。';

  @override
  String get refImpactFullyCovered => '因完全包含於選取的變更範圍內，參照範圍將遺失（不會自動重新連結）。';

  @override
  String get refImpactOverlapped => '因與選取的變更範圍重疊，將標記為「待確認」（不會自動重新連結）。';

  @override
  String get refImpactBoundaryInvalid => '追蹤後的字位邊界或引用文字不符，將標記為「待確認」。';

  @override
  String get refImpactMaintainedNoShift => '位置不變並維持有效。';

  @override
  String refImpactMaintainedShifted(Object shift) {
    return '位置偏移 $shift 個 UTF-16 編碼單位並維持有效。';
  }

  @override
  String get reviewNoticeDrafting => '此變更集仍在草擬中（drafting），無法套用。';

  @override
  String get reviewNoticeDigestInvalid => '已提交變更集的摘要或本文 blob 已毀損或遭到竄改。';

  @override
  String reviewNoticeHistoryInconsistent(Object detail) {
    return '偵測到作者決定歷史不一致：$detail';
  }

  @override
  String get reviewNoticeProposedBlobMismatch => '提案本文 blob 的 SHA-256 不符。';

  @override
  String get reviewNoticeBaseBlobMismatch => '基準本文 blob 的 SHA-256 不符。';

  @override
  String reviewNoticeTicketAdvanced(Object baseTicket, Object liveTicket) {
    return '變更集提交後專案世代已更新（基準 ticket=$baseTicket / 目前 ticket=$liveTicket）。請務必確認目標文件本身一致。';
  }

  @override
  String reviewNoticeParentFolderInvalid(Object detail) {
    return '配置目標資料夾無效：$detail';
  }

  @override
  String get reviewNoticeCreateAlreadyRegistered => '此新增文件提案已經正式登錄。';

  @override
  String get reviewNoticeDraftBaseBlocked => '以草稿為基準的提案無法自動套用。請先儲存正式原稿後再重新提案。';

  @override
  String reviewNoticeDbDraftExists(Object count) {
    return '目標文件在資料庫中尚有 $count 筆未儲存草稿。請先儲存或處理草稿後再執行。';
  }

  @override
  String get reviewNoticeNullMismatch => '目標文件的本文 NULL 狀態與提案基準不符。';

  @override
  String get reviewNoticeBodyChanged => '目標文件的目前本文已與提案基準不同（不會自動覆寫）。';

  @override
  String reviewNoticeRevisionMismatch(Object baseRev, Object currentRev) {
    return '目標文件的目前修訂版本（rev $currentRev）與提案基準（rev $baseRev）不同。';
  }

  @override
  String reviewNoticeRefWarnings(Object count) {
    return '將有 $count 筆連結或錨點變為「待確認」或「參照範圍遺失」（不會自動重新連結）。';
  }

  @override
  String reviewNoticeNotationImpact(Object invalidCount, Object lostCount) {
    return '偵測到對旁註／著重號記法的影響（語法警告 $invalidCount 處、有效記法遺失 $lostCount 處）。';
  }

  @override
  String reviewNoticeCapacityExceed(Object mib) {
    return '資料庫容量（$mib MiB）預計將達到或超過作品匯出 ZIP 上限（64 MiB）。操作本身可繼續，但之後可能無法匯出 ZIP。';
  }

  @override
  String reviewNoticeCapacityWarn(Object mib) {
    return '資料庫容量（$mib MiB）已接近作品匯出 ZIP 上限（64 MiB）。';
  }

  @override
  String get reviewNoticeWorkMissing => '目標作品不存在。';

  @override
  String get reviewNoticeWorkTrashed => '目標作品已移至垃圾桶，無法操作。';

  @override
  String get reviewNoticeFolderMissing => '目標資料夾不存在。';

  @override
  String get reviewNoticeDocMissing => '目標文件不存在。';

  @override
  String get reviewNoticeNodeWorkKindMismatch => '目標節點的所屬作品或類型不符。';

  @override
  String get reviewNoticeFolderTrashed => '目標資料夾已移至垃圾桶。';

  @override
  String get reviewNoticeDocTrashed => '目標文件已移至垃圾桶。';

  @override
  String get reviewNoticeFolderCycle => '偵測到資料夾階層出現循環參照。';

  @override
  String get reviewNoticeAncestorInvalid => '上層資料夾完整性異常。';

  @override
  String get reviewNoticeAncestorTrashed => '上層資料夾位於垃圾桶中，無法操作。';

  @override
  String get reviewNoticeReuseDeletedMismatch => '先前建立的文件狀態（deleted=1）不符。';

  @override
  String get reviewNoticeReuseWorkKindMismatch => '先前建立的文件所屬作品或類型與提案不符。';

  @override
  String get reviewNoticeReuseParentChanged => '先前建立的文件所屬資料夾已變更，無法重新套用。';

  @override
  String get reviewNoticeReuseTitleChanged => '先前建立的文件標題已變更，無法重新套用。';

  @override
  String get reviewNoticeReuseBodyChanged => '先前建立的文件本文已被編輯，為確保安全已停止重新套用。';

  @override
  String get reviewNoticeReuseDraftExists => '先前建立的文件尚有未儲存草稿，無法重新套用。';

  @override
  String reviewNoticePositionOutOfRange(Object maxCount, Object position) {
    return '指定的配置順序（$position）超出目前資料夾項目範圍（0～$maxCount），已停止操作而未自動置於末尾。';
  }

  @override
  String get reviewNoticeGuiComposing => '輸入法組字進行中，請先確認組字後再執行。';

  @override
  String get reviewNoticeGuiSaving => '正在進行儲存，請等待完成後重試。';

  @override
  String get reviewNoticeGuiSaveFailed => '目標文件發生儲存錯誤，請先排除錯誤後再執行。';

  @override
  String get reviewNoticeGuiRecoveredDraft => '目標文件尚有未確認的還原草稿，請先儲存或捨棄後再執行。';

  @override
  String get reviewNoticeGuiDirty => '目標文件尚有未儲存的編輯內容，請先保留目前原稿或儲存後再確認。';

  @override
  String reviewNoticeGuiRevMismatch(Object dbRev, Object editorRev) {
    return '編輯器基準修訂版本（rev $editorRev）與資料庫最新版本（rev $dbRev）不符。';
  }

  @override
  String get reviewNoticeGuiBodyMismatch => '編輯器中的本文與資料庫已儲存本文不符。';

  @override
  String get reviewNoticeGuiRefsMismatch => '編輯器中的參照與錨點狀態與資料庫已儲存狀態不符。';

  @override
  String reviewNoticeDiffTokensExceeded(Object limit) {
    return '變更行數超過部分採用的安全上限（$limit 個權杖），已停用部分採用。請使用全文套用或手動編輯。';
  }

  @override
  String reviewNoticeDiffStepsExceeded(Object limit) {
    return '差異比對超過安全上限（$limit 步），已停用部分採用。請使用全文套用或手動編輯。';
  }

  @override
  String get replaceBlockedEmptySearch => '請輸入尋找文字。';

  @override
  String get replaceBlockedSameText => '尋找文字與取代文字相同。';

  @override
  String get replaceBlockedInvalidUnicode => '尋找或取代文字包含無效的 Unicode 邊界。';

  @override
  String replaceBlockedMidGrapheme(Object name) {
    return '「$name」中有符合位置落在字元邊界中途。';
  }

  @override
  String replaceBlockedHasDraft(Object name) {
    return '「$name」尚有草稿，請先儲存或解決衝突後再試。';
  }

  @override
  String replaceBlockedLinkOverlap(Object name) {
    return '「$name」中有符合項目與連結或錨點重疊，請確認範圍。';
  }

  @override
  String replaceBlockedLinkBoundary(Object name) {
    return '無法維持「$name」中的連結或錨點邊界。';
  }

  @override
  String get replaceBlockedDocChanged => '預覽後文件或版本已變更，請重新預覽。';

  @override
  String get replaceBlockedHistoryChanged => '文件或目前版本已變更，請重新開啟修訂歷史。';

  @override
  String get defaultExportDbFilename => '創作机.db';

  @override
  String get defaultRescueTxtFilename => '未儲存原稿.txt';

  @override
  String historyDiagEventScopeMismatch(Object eventId) {
    return '事件 $eventId 的所屬變更集或提案 ID 不符。';
  }

  @override
  String historyDiagEventTargetMissing(Object eventId, Object targetEventId) {
    return '事件 $eventId 參照了不存在或後續的事件 $targetEventId。';
  }

  @override
  String historyDiagConflictOutcomeInvalid(Object eventId) {
    return 'conflict_blocked 事件 $eventId 的 outcome 無效。';
  }

  @override
  String historyDiagInvalidTransition(
    Object eventId,
    Object operation,
    Object state,
  ) {
    return '事件 $eventId（$operation）自無效狀態 $state 執行。';
  }

  @override
  String historyDiagUndoMismatch(Object eventId) {
    return '事件 $eventId（undo）的狀態或目標事件不一致。';
  }

  @override
  String historyDiagRedoMismatch(Object eventId) {
    return '事件 $eventId（redo）的狀態或目標事件不一致。';
  }

  @override
  String historyDiagConfirmTargetMismatch(Object eventId) {
    return '事件 $eventId（confirm）的目標事件與最新有效事件不符。';
  }

  @override
  String historyDiagUnconfirmTargetMismatch(Object eventId) {
    return '事件 $eventId（unconfirm）的目標事件與最新有效事件不符。';
  }

  @override
  String historyDiagUnknownOperation(Object operation) {
    return '未知的操作類型：$operation';
  }

  @override
  String historyDiagNonPendingWithoutEvents(Object proposalId) {
    return '提案 $proposalId 沒有任何事件記錄，卻存在非 pending 的狀態列。';
  }

  @override
  String historyDiagProjectionMismatch(Object proposalId) {
    return '提案 $proposalId 的狀態投影表與事件歷史重建結果不符。';
  }

  @override
  String get partialApplyErrNoChanges => '變更提案與基準本文之間沒有差異。';

  @override
  String get partialApplyErrEmptySelection => '請至少選取 1 處變更以套用。';

  @override
  String partialApplyErrUnknownHunkId(Object hunkId) {
    return '指定了未知的變更區塊 ID：$hunkId';
  }

  @override
  String get partialApplyErrUnsupported => '此變更提案不支援部分採用，請使用全文套用或手動編輯。';

  @override
  String get partialApplyErrInvalidHunkRange => '選取的變更範圍重疊或順序無效。';

  @override
  String get partialApplyErrGraphemeBoundary => '因選取的變更邊界落在字位叢集中途，已停止自動套用。';

  @override
  String get partialApplyErrCrlfFusion =>
      '因部分採用邊界會使獨立的 CR 與 LF 結合成換行符而改變換行類型，已停止自動套用。';

  @override
  String get partialApplyErrFullApplyMismatch => '全選後的合成結果與提案本文不符，為確保安全已停止。';

  @override
  String get partialApplyErrResultGraphemeFusion =>
      '因部分採用拼接邊界會導致組合字元或字位融合，已停止自動套用。';
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class AppLocalizationsZhHant extends AppLocalizationsZh {
  AppLocalizationsZhHant() : super('zh_Hant');

  @override
  String get appTitle => '創作机';

  @override
  String get appEvaluationTitle => '創作机 v0.1.3 評估版';

  @override
  String get appProjectValidationTitle => '創作机 專案驗證';

  @override
  String get commonCancel => '取消';

  @override
  String get commonCancelAction => '取消';

  @override
  String get commonClose => '關閉';

  @override
  String get commonConfirm => '確定';

  @override
  String get commonSave => '儲存';

  @override
  String get commonDelete => '刪除';

  @override
  String get commonRename => '重新命名';

  @override
  String get commonMove => '移動';

  @override
  String get commonMoveUp => '上移';

  @override
  String get commonMoveDown => '下移';

  @override
  String get commonBack => '返回';

  @override
  String get commonExecute => '執行';

  @override
  String get commonRetry => '重試';

  @override
  String get commonName => '名稱';

  @override
  String get commonWork => '作品';

  @override
  String get commonDocument => '文件';

  @override
  String get commonFolder => '資料夾';

  @override
  String get commonWorkRoot => '作品根目錄';

  @override
  String get commonWorkRootShort => '作品根目錄';

  @override
  String get commonTrash => '垃圾桶';

  @override
  String get commonMoveToTrash => '移至垃圾桶';

  @override
  String get commonEdit => '編輯';

  @override
  String get commonReference => '參照';

  @override
  String get commonProcessing => '處理中…';

  @override
  String get commonUnknown => '不明';

  @override
  String get settingsTitle => '設定';

  @override
  String get appearanceSettingsTitle => '外觀設定';

  @override
  String get appearanceSystem => '跟隨系統設定';

  @override
  String get appearanceLight => '淺色';

  @override
  String get appearanceDark => '深色';

  @override
  String get appearanceSaveFailed => '無法儲存外觀設定。';

  @override
  String get languageSettingsTitle => '顯示語言';

  @override
  String get languageSystem => '跟隨系統設定';

  @override
  String get languageJapanese => '日本語';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageTraditionalChinese => '繁體中文';

  @override
  String get languageSaveFailed => '無法儲存顯示語言設定。';

  @override
  String get settingsMenuTooltip => '檔案與設定';

  @override
  String get settingsLanguageAndAppearance => '顯示語言與外觀';

  @override
  String libraryOpenFailedWithError(Object error) {
    return '無法開啟資料庫。\n$error';
  }

  @override
  String get libraryOpenFailedTitle => '無法開啟資料庫';

  @override
  String get libraryOpenFailedHint => '原始檔案均會保留。請選擇要開啟的檔案或還原方式。';

  @override
  String get libraryOpenTitle => '開啟資料庫';

  @override
  String get libraryReregisterTitle => '要重新登錄目錄嗎？';

  @override
  String libraryReregisterBody(Object name) {
    return '已選取的資料庫：$name\n系統將保留現有目錄，並登錄至新的目錄檔案。';
  }

  @override
  String get libraryInspectAndReregister => '檢查並重新登錄';

  @override
  String get libraryRestoreFromBackup => '從 SQLite 備份還原';

  @override
  String get libraryCreateRecoveryTitle => '要建立空白的還原用資料庫嗎？';

  @override
  String get libraryCreateRecoveryBody => '將以新名稱建立資料庫並切換目標，原始檔案會完整保留。';

  @override
  String get libraryCreateWithNewName => '以新名稱建立';

  @override
  String get libraryCreateRecoveryButton => '建立空白還原資料庫';

  @override
  String get statusSaved => '已儲存';

  @override
  String get statusSaving => '儲存中…';

  @override
  String get statusDraftRestoredUnsaved => '已還原草稿（未儲存）';

  @override
  String get statusDraftConflicted => '舊版草稿（與原稿衝突）';

  @override
  String get statusAiProposalSynced => '已同步 AI 變更提案';

  @override
  String statusSaveFailedKeptDraft(Object detail) {
    return '儲存失敗（已保留草稿）：$detail';
  }

  @override
  String get statusSaveConflictKeptDraft => '儲存衝突（已保留草稿）';

  @override
  String get statusDraftSavedUnsaved => '草稿已暫存（尚未正式儲存）';

  @override
  String statusDraftWriteFailed(Object detail) {
    return '草稿寫入失敗：$detail';
  }

  @override
  String statusSaveAndDraftFailed(Object draftError, Object saveError) {
    return '儲存失敗：$saveError／草稿寫入失敗：$draftError';
  }

  @override
  String get statusComposingUnsaved => '未儲存，請先確認輸入法組字後再儲存。';

  @override
  String deskEditingTitle(Object name) {
    return '編輯中：$name';
  }

  @override
  String get deskDocumentListTooltip => '文件清單';

  @override
  String get deskProjectListTooltip => '專案清單';

  @override
  String get deskTitleSearchTooltip => '尋找文件標題';

  @override
  String get deskWorkSearchTooltip => '尋找整部作品';

  @override
  String get deskDocFindTooltip => '在文件中尋找';

  @override
  String get deskAiProposalsTooltip => 'AI 變更提案';

  @override
  String get deskReplaceTooltip => '尋找與取代';

  @override
  String get deskExpandCollapseTooltip => '展開／摺疊';

  @override
  String get deskOpenInReference => '在參照窗格開啟';

  @override
  String get deskSelectWorkHint => '選取作品';

  @override
  String get deskNewWork => '新增作品';

  @override
  String get deskNewFolder => '新增資料夾';

  @override
  String get deskNewDocument => '新增文件';

  @override
  String get deskWorkActionsTooltip => '作品操作';

  @override
  String get deskRenameWork => '重新命名作品';

  @override
  String get deskTrashWork => '將作品移至垃圾桶';

  @override
  String get deskMoveDestination => '移動目標';

  @override
  String get deskEmptySelectDocument => '請選取要撰寫的文件';

  @override
  String get deskEmptyNoWorksInProject => '此專案中沒有可顯示的作品';

  @override
  String get deskEmptyCreateWorkToStart => '建立作品以開始寫作';

  @override
  String get deskCharacterCountSuffix => ' 字';

  @override
  String get deskSplitClose => '取消分割';

  @override
  String get deskSplitOpen => '左右分割';

  @override
  String get deskReturnToEditor => '返回編輯';

  @override
  String get deskShowReference => '顯示參照';

  @override
  String get deskCloseTab => '關閉分頁';

  @override
  String get deskCloseReferenceTab => '關閉參照分頁';

  @override
  String deskReferenceReadOnlyHeader(Object title) {
    return '參照（唯讀）· $title';
  }

  @override
  String get deskWriteFromHere => '從這裡開始寫作';

  @override
  String get deskOpenLink => '開啟連結';

  @override
  String get deskImeReconvert => '重新轉換';

  @override
  String get menuImportLegacySqlite => '匯入舊版 SQLite';

  @override
  String get menuExportSqlite => '匯出 SQLite';

  @override
  String get menuRestoreExportedSqlite => '從匯出的 SQLite 還原';

  @override
  String get menuSwitchLibrary => '切換資料庫';

  @override
  String get menuEditDefaultCategories => '編輯預設分類';

  @override
  String get menuAddBookmark => '新增書籤';

  @override
  String get menuBookmarkList => '書籤清單';

  @override
  String get menuPreviousEditPos => '返回上一個編輯位置';

  @override
  String get menuNextEditPos => '前往下一個編輯位置';

  @override
  String get menuRecentEditPos => '最近的編輯位置';

  @override
  String get menuResumeFromDraft => '從草稿繼續';

  @override
  String get menuDocumentHistory => '本文修訂歷史';

  @override
  String get menuRescueTextToTxt => '將目前本文備份為 TXT';

  @override
  String get menuCheckSqliteIntegrity => '檢查 SQLite 完整性';

  @override
  String get msgSqliteIntegrityPassed => 'SQLite 完整性檢查通過。';

  @override
  String get msgWorkChanged => '使用中的作品已變更。';

  @override
  String get msgFinishImeAndSave => '請先確認輸入法組字並等待儲存完成後再操作。';

  @override
  String get msgSaveTargetDocFirst => '請先儲存編輯中的目標文件後再操作。';

  @override
  String get msgDocRevisionChanged => '開啟中的文件修訂版本已變更，請重新開啟文件。';

  @override
  String msgReplaceCompleted(Object docCount, Object matchCount) {
    return '已在 $docCount 份文件中取代 $matchCount 處。';
  }

  @override
  String get msgReplaceSaveFailed => '無法儲存取代結果，已中止目標文件的取代操作。';

  @override
  String msgRevisionRestored(Object revision) {
    return '已還原第 $revision 版的本文。';
  }

  @override
  String get msgHistoryLoadOrRestoreFailed => '無法讀取修訂歷史或儲存還原結果。';

  @override
  String get msgBodyChangedAfterSearch => '搜尋後本文已變更，請重新搜尋。';

  @override
  String get msgWaitImeOrSaveBeforeSwitch => '請先完成輸入法組字或儲存後再切換。';

  @override
  String get msgDraftWriteErrorRescue => '無法寫入草稿，請重試或將本文備份至其他檔案。';

  @override
  String get msgOpenDocInfoWriteFailed => '無法寫入開啟中文件的狀態資訊。';

  @override
  String get msgFinishImeBeforeSwitch => '請先確認輸入法組字後再切換。';

  @override
  String get msgCheckLinkSourceRange => '請確認連結來源範圍。';

  @override
  String get msgTargetProjectUnknown => '無法確認目標所屬的專案。';

  @override
  String get msgTargetProjectUnregistered => '目標專案尚未登錄。';

  @override
  String get msgSourceProjectUnregistered => '參照來源專案尚未登錄。';

  @override
  String get msgDocMissingOrTrashed => '找不到文件，或文件位於垃圾桶中。';

  @override
  String get msgBrokenLinkDeleted => '連結已失效，參照目標或來源已被刪除。';

  @override
  String get msgReferencePositionUncertain => '無法確定參照位置，請確認目標文件的參照清單。';

  @override
  String get msgCheckPosition => '請確認位置。';

  @override
  String get dialogRestoreFromTrash => '從垃圾桶還原';

  @override
  String trashWorkPrefix(Object name) {
    return '作品 · $name';
  }

  @override
  String get msgRestoreParentFolderFirst => '請先還原上層資料夾。';

  @override
  String get msgRestoreWorkFirst => '請先從垃圾桶還原作品。';

  @override
  String get msgRestoreDocOrParentFirst => '請先從垃圾桶還原文件或上層資料夾。';

  @override
  String dialogImportLegacySummary(
    Object items,
    Object warnings,
    Object works,
  ) {
    return '$works 部作品・$items 份文件\n$warnings';
  }

  @override
  String get buttonImportAsCopy => '以複本匯入';

  @override
  String get buttonImportNormal => '一般匯入';

  @override
  String msgImportResult(Object count) {
    return '匯入結果：$count 部作品。既有的匯入結果維持顯示。';
  }

  @override
  String get msgSqliteExportedAndroid => '已將 SQLite 匯出至選取的位置。';

  @override
  String get msgSqliteExtRequired => '請指定 .db 或 .db.bak 檔案。';

  @override
  String msgSqliteExportedPath(Object path) {
    return '已匯出 SQLite。\n$path';
  }

  @override
  String msgTextRescuedPath(Object path) {
    return '已備份本文。\n$path';
  }

  @override
  String get dialogDefaultCategoriesTitle => '預設分類';

  @override
  String get dialogAddCategory => '新增分類';

  @override
  String get dialogRenameCategory => '重新命名分類';

  @override
  String get buttonResetToDefault => '重設為預設值';

  @override
  String get msgNoEditPosToMove => '沒有可移動的編輯位置。';

  @override
  String get msgNoRecentEditPos => '尚無最近的編輯位置。';

  @override
  String get msgPositionUnknown => '無法確認位置';

  @override
  String get msgCannotOpenDocument => '無法開啟此文件。';

  @override
  String get msgBodyChangedRecheckBookmark => '本文已變更，請確認位置後再新增書籤。';

  @override
  String get msgBookmarkWriteFailed => '無法寫入書籤。';

  @override
  String get dialogRenameBookmark => '重新命名書籤';

  @override
  String get bookmarkEmpty => '尚無書籤。';

  @override
  String get bookmarkStatusCheck => '請確認位置';

  @override
  String get bookmarkStatusValid => '有效';

  @override
  String get bookmarkStatusVerifyOnJump => '跳轉時比對';

  @override
  String get bookmarkDeletedDoc => '已刪除的文件';

  @override
  String get bookmarkNoDoc => '找不到文件';

  @override
  String bookmarkActionsTooltip(Object name) {
    return '書籤操作 · $name';
  }

  @override
  String get bookmarkOpenInEditor => '在編輯器開啟';

  @override
  String get bookmarkOpenInReference => '在參照窗格開啟';

  @override
  String get bookmarkResetToCurrent => '重設為目前位置';

  @override
  String get bookmarkNameOptional => '名稱（選填）';

  @override
  String lineStatus(Object current, Object total) {
    return '目前第 $current 行 / 共 $total 行';
  }

  @override
  String previewSingleLine(Object line) {
    return '第 $line 行';
  }

  @override
  String previewLineRange(Object end, Object start) {
    return '第 $start～$end 行';
  }

  @override
  String previewJumpUnselected(Object lineText, Object number) {
    return '變更 #$number（未採用・保留原文）· $lineText';
  }

  @override
  String previewJumpDeletionBoundary(Object lineText, Object number) {
    return '變更 #$number（刪除邊界）· $lineText';
  }

  @override
  String previewJumpAdopted(Object lineText, Object number) {
    return '變更 #$number（採用）· $lineText';
  }

  @override
  String get findMatchCountZero => '0 筆';

  @override
  String get findPrevTooltip => '上一個符合項目';

  @override
  String get findNextTooltip => '下一個符合項目';

  @override
  String get findCloseTooltip => '關閉尋找';

  @override
  String get workFindContinueFailed => '無法繼續搜尋，請重新搜尋。';

  @override
  String get workFindRunTooltip => '搜尋作品';

  @override
  String get workFindCloseTooltip => '關閉作品搜尋';

  @override
  String get workFindCancel => '中斷搜尋';

  @override
  String get workFindNoMatches => '此範圍內沒有符合項目。';

  @override
  String workFindDocHitCount(Object count, Object title) {
    return '$title · 文件內 $count 筆';
  }

  @override
  String get workFindLoadMore => '載入更多結果';

  @override
  String get titlePaletteNoMatches => '沒有符合的文件。';

  @override
  String titlePaletteOpenRefTooltip(Object name) {
    return '在參照窗格開啟 · $name';
  }

  @override
  String get replaceImeError => '請先確認尋找／取代欄位的輸入法組字。';

  @override
  String get replacePreviewFailed => '無法建立取代預覽。';

  @override
  String get replaceVerbDelete => '刪除';

  @override
  String get replaceVerbReplace => '取代';

  @override
  String replaceConfirmTitle(Object verb) {
    return '確定執行$verb嗎？';
  }

  @override
  String replaceConfirmBody(Object docCount, Object matchCount, Object verb) {
    return '將在 $docCount 份文件中$verb $matchCount 處。變更前的本文與內部參照會保留於修訂歷史中。';
  }

  @override
  String get replaceConfirmNotationWarning => '\n部分記法需要確認。系統將依預覽文字原樣儲存。';

  @override
  String replaceConfirmExecute(Object verb) {
    return '執行$verb';
  }

  @override
  String replaceDocHitCount(Object count, Object name) {
    return '$name · $count 筆';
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
    return '記法待確認 $count 處';
  }

  @override
  String get replaceSearchLabel => '尋找文字';

  @override
  String get replaceReplacementLabel => '取代文字';

  @override
  String get replaceScopeCurrentDoc => '目前文件';

  @override
  String get replaceScopeWholeWork => '整部作品';

  @override
  String replaceSummaryCounts(Object docCount, Object matchCount) {
    return '$matchCount 筆 / $docCount 份文件';
  }

  @override
  String get replaceSummaryFirstMatchNote => ' · 各文件首處符合附近';

  @override
  String get replacePreviewButton => '預覽';

  @override
  String get replaceReviewButton => '確認取代';

  @override
  String historyRevisionLabel(Object revision) {
    return '第 $revision 版';
  }

  @override
  String historyRevisionCurrentLabel(Object revision) {
    return '第 $revision 版（目前）';
  }

  @override
  String historyRevisionBodyTitle(Object revision) {
    return '第 $revision 版本文';
  }

  @override
  String get historyRestoreAsNewRevision => '還原為新修訂版本';

  @override
  String get backlinksHeader => '此文件的反向連結';

  @override
  String get backlinksEmpty => '尚無反向連結。';

  @override
  String get backlinksWholeDocument => '整份文件';

  @override
  String get backlinksAnchorLost => '錨點已遺失';

  @override
  String get backlinksCannotOpenDoc => '無法開啟文件';

  @override
  String backlinksCountLabel(Object count) {
    return '反向連結 $count 筆';
  }

  @override
  String get refStatusActive => '正常';

  @override
  String get refStatusNeedsReview => '待確認';

  @override
  String get refStatusRangeLost => '參照範圍遺失';

  @override
  String get refSelectLinkSourceRange => '請先在本文中選取連結來源範圍。';

  @override
  String get refMenuTooltip => '內部連結與錨點';

  @override
  String get refCreateAnchor => '建立錨點';

  @override
  String get refAnchorList => '錨點清單';

  @override
  String get refAddInternalLink => '新增內部連結';

  @override
  String get refInternalLinkList => '內部連結清單';

  @override
  String get refSelectAnchorRange => '請先在本文中選取錨點範圍。';

  @override
  String get refAnchorNameLabel => '錨點名稱';

  @override
  String get refSelectLinkOrOpenList => '請在本文中點選連結位置，或從內部連結清單開啟。';

  @override
  String get refListEmpty => '尚無登錄項目。';

  @override
  String get refRenameShort => '改名';

  @override
  String get refChangeTarget => '變更目標';

  @override
  String get refReassignSelection => '重新指定至選取範圍';

  @override
  String get refUnlink => '解除連結';

  @override
  String get refBrokenDocMissing => '連結失效（找不到文件或位於垃圾桶中）';

  @override
  String refBrokenAnchorMissing(Object label) {
    return '$label / 連結失效（找不到錨點）';
  }

  @override
  String get refTargetDialogTitle => '內部連結目標';

  @override
  String get refLinkToWholeDoc => '連結至整份文件';

  @override
  String get refSelectAnchorHint => '選取錨點';

  @override
  String get reviewScreenTitle => '審查與套用 AI 變更提案';

  @override
  String get reviewRefreshTooltip => '重新整理';

  @override
  String get reviewEmptyMessage => '此作品（或資料庫）尚未登錄任何 AI 變更提案。';

  @override
  String reviewOperationError(Object error) {
    return '操作時發生錯誤：$error';
  }

  @override
  String get reviewReasonOptional => '原因（選填）';

  @override
  String get reviewConfirmFullApplyTitle => '確認全文套用';

  @override
  String get reviewConfirmPartialApplyTitle => '確認部分採用';

  @override
  String reviewConfirmApplyBody(Object notes) {
    return '請確認以下注意事項。確定要套用至正式原稿嗎？\n\n$notes';
  }

  @override
  String get reviewConfirmApplyButton => '套用';

  @override
  String reviewCreateDocSuccess(Object title) {
    return '已正式登錄新文件「$title」。';
  }

  @override
  String reviewFullApplySuccess(Object title) {
    return '已將變更提案全文套用至「$title」。';
  }

  @override
  String reviewPartialApplySuccess(Object count, Object title) {
    return '已將選取的 $count 處部分採用至「$title」。';
  }

  @override
  String get reviewBatchApplyTitle => '批次套用多份文件';

  @override
  String reviewBatchApplyBody(Object count) {
    return '將在單一交易中批次套用 $count 筆尚未套用的提案。若中途有任何一筆衝突或失敗，全部變更都將回復。確定執行嗎？';
  }

  @override
  String get reviewBatchApplyConfirm => '執行批次套用';

  @override
  String reviewBatchApplySuccess(Object count) {
    return '已批次套用 $count 筆提案。';
  }

  @override
  String get reviewRejectTitle => '不採用 AI 變更提案';

  @override
  String get reviewRejectHint => '例：文風與作品不符故不採用';

  @override
  String reviewRejectSuccess(Object title) {
    return '已將「$title」的變更提案記錄為不採用（提案歷史會完整保留）。';
  }

  @override
  String reviewUndoSuccess(Object title) {
    return '已復原「$title」的套用（Undo）。';
  }

  @override
  String reviewRedoSuccess(Object title) {
    return '已重新套用「$title」的變更（Redo）。';
  }

  @override
  String reviewConfirmDecisionSuccess(Object title) {
    return '已確認「$title」的作者決定（過去歷史會完整保留）。';
  }

  @override
  String get reviewUnconfirmTitle => '取消確認';

  @override
  String get reviewUnconfirmBody =>
      '不會刪除過去的確認記錄，而是新增一筆「取消確認」事件並回復為未確認狀態。確定繼續嗎？';

  @override
  String get reviewUnconfirmConfirm => '取消確認';

  @override
  String get reviewUnconfirmSuccess => '已取消確認並回復為未確認狀態（已追加歷史記錄）。';

  @override
  String reviewChangeSetListHeader(Object count) {
    return 'AI 變更集清單（$count 筆）';
  }

  @override
  String get reviewChangeSetDrafting => '草擬中';

  @override
  String reviewChangeSetMeta(
    Object createCount,
    Object editCount,
    Object summary,
  ) {
    return '編輯 $editCount / 新增 $createCount · $summary';
  }

  @override
  String reviewSubmittedAt(Object time) {
    return '\n提交：$time';
  }

  @override
  String reviewLastActionAt(Object time) {
    return ' / 最後操作：$time';
  }

  @override
  String reviewProposalListHeader(Object count) {
    return '提案文件清單（$count 份）';
  }

  @override
  String reviewBatchApplyButton(Object count) {
    return '批次套用 ($count)';
  }

  @override
  String get reviewKindCreateDoc => '新增文件提案';

  @override
  String get reviewKindEditDoc => '本文修改提案';

  @override
  String get reviewConflictTag => '（衝突停止）';

  @override
  String get reviewSelectProposalPrompt => '請從左側清單選取變更提案。';

  @override
  String reviewRationale(Object rationale) {
    return '變更原因：$rationale';
  }

  @override
  String reviewPlacement(Object folder, Object position) {
    return '配置位置：$folder（順序：$position）';
  }

  @override
  String get reviewPositionTail => '末尾';

  @override
  String reviewRevisionCompare(Object baseRev, Object currentRev) {
    return '基準修訂版本：rev $baseRev / 目前資料庫：rev $currentRev';
  }

  @override
  String reviewBaseSha(Object sha) {
    return '基準 SHA：$sha';
  }

  @override
  String reviewProposedSha(Object sha) {
    return '提案 SHA：$sha';
  }

  @override
  String reviewConflictBanner(Object messages) {
    return '因發生衝突已停止套用：\n$messages';
  }

  @override
  String get reviewTabDiff => '差異與部分採用';

  @override
  String get reviewTabPreview => '完成本文預覽與影響';

  @override
  String get reviewTabHistory => '作者決定歷史';

  @override
  String get reviewApplyAllButton => '全文套用';

  @override
  String reviewApplySelectedButton(Object selected, Object total) {
    return '部分採用 ($selected/$total)';
  }

  @override
  String get reviewRegisterNewDocButton => '正式登錄新文件';

  @override
  String get reviewRejectButton => '不採用';

  @override
  String get reviewUndoButton => '復原套用 (Undo)';

  @override
  String get reviewRedoButton => '重新套用 (Redo)';

  @override
  String get reviewConfirmButton => '確認決定';

  @override
  String get reviewUnconfirmButton => '取消確認';

  @override
  String reviewNewDocTitle(Object title) {
    return '新文件標題：$title';
  }

  @override
  String get reviewNoDiff => '基準本文與提案本文之間沒有差異。';

  @override
  String get reviewSelectAllHunks => '全選變更';

  @override
  String get reviewClearAllHunks => '取消全選';

  @override
  String reviewSelectionSummary(
    Object selected,
    Object total,
    Object unselected,
  ) {
    return '已選取：$selected / $total 處（未選取 $unselected 處將保留原文）';
  }

  @override
  String get reviewHunkKindInsert => '新增';

  @override
  String get reviewHunkKindDelete => '刪除';

  @override
  String get reviewHunkKindReplace => '變更';

  @override
  String reviewHunkHeader(
    Object end,
    Object kind,
    Object number,
    Object start,
  ) {
    return '變更 #$number（$kind · 第 $start～$end 行）';
  }

  @override
  String get reviewSelectRangeToHere => '連續選取至此';

  @override
  String get reviewJumpToPreview => '在完成本文查看';

  @override
  String get reviewChipAdopted => '採用';

  @override
  String get reviewChipKeepOriginal => '不採用（保留原文）';

  @override
  String get reviewInlineDiffPrefix => '行內差異：';

  @override
  String get reviewSelectAtLeastOne => '請至少選取 1 處變更以預覽完成本文。';

  @override
  String get reviewAllUnselectedNotice =>
      '目前所有變更皆未選取（正顯示保留原文預覽 · 如要套用請至少選取 1 處）。';

  @override
  String reviewPreviewSummary(Object selected, Object sha, Object unselected) {
    return '採用：$selected 處 / 未採用：$unselected 處 / 結果 SHA：$sha';
  }

  @override
  String reviewRefImpactsHeader(Object count) {
    return '對錨點與內部連結的影響（$count 筆）';
  }

  @override
  String reviewRefImpactTitle(Object kind, Object name) {
    return '$kind：$name';
  }

  @override
  String get reviewResultBodyHeader => '套用後的完成本文';

  @override
  String get reviewHistoryEmpty => '此提案尚無作者決定歷史。';

  @override
  String reviewHistoryTime(Object time) {
    return '時間：$time';
  }

  @override
  String reviewHistoryConflictCode(Object code) {
    return '\n衝突代碼：$code';
  }

  @override
  String reviewHistoryMemo(Object memo) {
    return '\n備註：$memo';
  }

  @override
  String get proposalStatePending => '尚未決定';

  @override
  String get proposalStateAppliedUnconfirmed => '已套用（未確認）';

  @override
  String get proposalStateUndoneUnconfirmed => '已復原套用（未確認）';

  @override
  String get proposalStateRejectedUnconfirmed => '不採用（未確認）';

  @override
  String get proposalStateAppliedConfirmed => '已確認套用';

  @override
  String get proposalStateRejectedConfirmed => '已確認不採用';

  @override
  String get opApply => '全文套用';

  @override
  String get opPartialApply => '部分採用';

  @override
  String get opReject => '不採用';

  @override
  String get opUndo => '復原套用 (Undo)';

  @override
  String get opRedo => '重新套用 (Redo)';

  @override
  String get opConfirm => '確認決定';

  @override
  String get opUnconfirm => '取消確認';

  @override
  String get opConflictBlocked => '因衝突停止';

  @override
  String get csSummaryDrafting => 'AI 草擬中';

  @override
  String get csSummaryAllConfirmed => '全數已確認';

  @override
  String csSummaryPendingCount(Object count) {
    return '待決定 $count 筆';
  }

  @override
  String get csSummaryUnconfirmed => '尚有未確認';

  @override
  String get evalUnsupportedPlatform => '此評估版支援 Windows 與 Android。';

  @override
  String get evalWindowsDataDirError => '無法確認 Windows 本機資料目錄。';

  @override
  String evalLaunchFailed(Object error) {
    return '無法啟動評估版。\n$error';
  }

  @override
  String get projectFileTypeZip => '作品 ZIP';

  @override
  String get projectFileTypeLegacySqlite => '舊版 SQLite';

  @override
  String get projectErrConflictSameId => '已有相同 ID 但內容不同的作品登錄，未變更既有作品。';

  @override
  String get projectErrOutputExists => '目標位置已存在同名檔案。';

  @override
  String projectErrProcessFile(Object code) {
    return '無法處理選取的檔案。請確認檔案格式與可用空間後重新選取。\n（$code）';
  }

  @override
  String projectErrFileAccess(Object message) {
    return '無法存取檔案，請確認儲存位置或存取權限。\n$message';
  }

  @override
  String get projectErrSelectZip => '請選取創作机作品 ZIP 檔案。';

  @override
  String get projectErrSelectLegacySqlite => '請選取舊版資料庫的 SQLite 檔案。';

  @override
  String get projectNoticeZipImported => '已登錄作品 ZIP。';

  @override
  String get projectNoticeZipAlreadyRegistered => '已登錄相同內容的作品。';

  @override
  String get projectNoticeAllWorksMigrated => '已比對並登錄所有作品供編輯，舊版資料庫已完整保全。';

  @override
  String get projectInspectLegacyTitle => '檢視舊版資料庫內容';

  @override
  String get projectInspectLegacyBody =>
      '將開啟所選舊版 SQLite 的暫時複本。於暫時複本中的編輯將會捨棄，且不會反映至舊版資料庫。';

  @override
  String get projectSelectLegacySqliteButton => '選取舊版 SQLite';

  @override
  String get projectErrMustBeLegacySqlite => '請選取舊版 SQLite 檔案。';

  @override
  String get projectListTitle => '專案清單';

  @override
  String get projectEvalSampleHint => '請使用評估用範例或複本。作品 ZIP 未壓縮上限為 64 MiB。';

  @override
  String get projectMigrateFromLegacy => '從舊版 SQLite 移轉';

  @override
  String get projectImportZip => '匯入作品 ZIP';

  @override
  String get projectInspectPreservedLegacy => '檢視保全的舊版資料庫';

  @override
  String get projectReinspectList => '重新檢查清單';

  @override
  String projectPendingMigrations(Object count) {
    return '尚有 $count 筆未完成登錄的移轉，可選取相同舊版 SQLite 重試。';
  }

  @override
  String get projectEmptyList =>
      '尚無已登錄的專案。請點選「建立新專案」從頭開始寫作，或匯入舊 SQLite／作品 ZIP。';

  @override
  String get projectRejectedHeader => '無法參照／損毀／衝突';

  @override
  String projectItemTitle(Object name) {
    return '$name 的專案';
  }

  @override
  String projectDuplicateSuffix(Object index) {
    return '（同名 $index）';
  }

  @override
  String projectItemSubtitle(Object name, Object status) {
    return '作品：$name\n$status';
  }

  @override
  String get projectStatusSelected => '使用中・已登錄';

  @override
  String get projectStatusRegistered => '已登錄';

  @override
  String get projectDetailsTooltip => '專案詳細資訊';

  @override
  String projectDetailsBody(Object id, Object path, Object workId) {
    return '專案 ID：$id\n作品 ID：$workId\n儲存位置：$path';
  }

  @override
  String get projectExportZipTooltip => '匯出作品 ZIP';

  @override
  String get projectNoticeZipExported => '已匯出作品 ZIP。';

  @override
  String get projectMigrationPreviewTitle => '舊版資料庫移轉預覽';

  @override
  String get projectLegacyNovelAppDesc => '舊版小說 App SQLite（識別碼 0、版本 10）';

  @override
  String projectDirectMigrationCounts(Object documents, Object works) {
    return '將完整移轉 $works 部作品與 $documents 份文件。';
  }

  @override
  String get projectDirectMigrationPreserve => '分類、舊 ID、舊版號、日期時間與額外欄位皆會保留原始值。';

  @override
  String projectDirectMigrationMetadata(Object count) {
    return '共 $count 筆共用中繼資料將隨原始匯入組完整保全。';
  }

  @override
  String get projectDirectMigrationDedup => '相同的備份不會重複登錄；不同備份會視為獨立匯入。';

  @override
  String get projectNoWorksToMigrate => '沒有可移轉的作品。';

  @override
  String get projectLegacyDeskSqlite => '舊版創作机 SQLite';

  @override
  String projectSqliteFormatHeader(Object appId, Object label, Object version) {
    return '$label（識別碼 $appId、版本 $version）';
  }

  @override
  String get projectCannotMigrateInvalid => '因無法確認格式、版本或資料完整性，無法進行移轉。';

  @override
  String projectLegacyCounts(
    Object documents,
    Object drafts,
    Object revisions,
    Object works,
  ) {
    return '作品 $works 部、文件 $documents 份、修訂歷史 $revisions 筆、草稿 $drafts 筆。';
  }

  @override
  String projectCrossRefCounts(Object cross, Object unresolved) {
    return '跨作品參照 $cross 筆、未解析 $unresolved 筆。';
  }

  @override
  String projectWorkMigrationEntry(Object id, Object name, Object status) {
    return '作品：$name（$id）\n$status';
  }

  @override
  String get projectWorkRegisterSeparate => '登錄為獨立專案';

  @override
  String get projectWorkDestinationUnset => '移轉目標未定';

  @override
  String projectIssueCheck(Object code) {
    return '檢查：$code';
  }

  @override
  String projectIssueMigration(Object code) {
    return '移轉：$code';
  }

  @override
  String projectTempSpaceEstimate(Object mib) {
    return '預估暫存空間約 $mib MiB。作品 ZIP 上限為 64 MiB。';
  }

  @override
  String get projectMigrationNonDestructiveNote =>
      '不會修改原始 SQLite，將在工作區中建立各作品資料夾與獨立 SQLite。';

  @override
  String get projectMigrateAllButton => '移轉所有作品';

  @override
  String get projectErrInvalidActiveRange =>
      '已停止作品 ZIP 匯出／資料一致性驗證（診斷代碼：invalid_active_range）。正文與有效裝飾或參照範圍的位置不一致，為防止資料受損已中止處理。原始作品資料未被修改，請確認相關文件的裝飾與參照狀態。';

  @override
  String get projectCreateNewButton => '建立新專案';

  @override
  String get projectCreateTitle => '建立新專案';

  @override
  String get projectCreateDescription => '建立新的作品專案。專案名稱與作品名稱共用同一個顯示名稱。';

  @override
  String get projectNameFieldLabel => '專案名稱（作品名稱）';

  @override
  String get projectNameFieldHint => '例：新的故事';

  @override
  String get projectCreateAction => '建立';

  @override
  String projectNoticeCreated(Object name) {
    return '已建立新專案「$name」。';
  }

  @override
  String get projectErrNameEmpty => '請輸入專案名稱（作品名稱）。';

  @override
  String get projectErrNameTooLong => '專案名稱（作品名稱）請輸入 120 字以內。';

  @override
  String get projectErrNameControlChars => '名稱不可包含控制字元（換行、Tab 等）。';

  @override
  String get projectMenuTooltip => '專案管理選單';

  @override
  String get projectActionRename => '重新命名';

  @override
  String get projectActionUnregister => '取消登錄';

  @override
  String get projectActionDelete => '刪除（可還原）';

  @override
  String get projectRenameTitle => '變更專案名稱（作品名稱）';

  @override
  String get projectRenameDescription =>
      '變更專案與作品的顯示名稱。正文、修訂歷程、參照、識別碼與儲存資料夾皆不會變更。';

  @override
  String get projectRenameAction => '變更';

  @override
  String projectNoticeRenamed(Object name) {
    return '已將專案名稱變更為「$name」。';
  }

  @override
  String get projectUnregisterTitle => '取消登錄專案';

  @override
  String projectUnregisterBody(Object name) {
    return '將「$name」從專案清單中取消登錄。作品資料不會被刪除，日後可隨時從「已取消登錄」清單重新登錄。';
  }

  @override
  String get projectUnregisterAction => '取消登錄';

  @override
  String projectNoticeUnregistered(Object name) {
    return '已將「$name」從清單取消登錄（作品資料已保留）。';
  }

  @override
  String projectUnregisteredListButton(Object count) {
    return '已取消登錄（$count）';
  }

  @override
  String get projectUnregisteredListTitle => '已取消登錄的專案';

  @override
  String get projectUnregisteredListEmpty => '沒有已取消登錄的專案。';

  @override
  String get projectReregisterAction => '重新登錄';

  @override
  String projectNoticeReregistered(Object name) {
    return '已重新登錄「$name」。';
  }

  @override
  String get projectDeleteTitle => '刪除專案（可還原）';

  @override
  String projectDeleteBody(Object name) {
    return '將「$name」移至已刪除清單。該專案將從主清單隱藏，但作品資料庫、正文與歷程皆會完整保留，隨時可還原（與取消登錄不同，將標記為已刪除狀態）。';
  }

  @override
  String projectDeleteDraftWarning(Object count) {
    return '注意：此專案仍有 $count 筆未確定草稿。刪除後草稿仍會保留，如有需要請先儲存。';
  }

  @override
  String get projectDeleteAction => '刪除';

  @override
  String projectNoticeDeleted(Object name) {
    return '已刪除「$name」（可從已刪除清單還原）。';
  }

  @override
  String projectTrashListButton(Object count) {
    return '已刪除（$count）';
  }

  @override
  String get projectTrashListTitle => '已刪除的專案（可還原）';

  @override
  String get projectTrashListNote =>
      '為防止誤操作導致作品遺失，已刪除的專案不會自動永久清除。需要時可點選「還原」恢復原狀。';

  @override
  String get projectTrashListEmpty => '沒有已刪除的專案。';

  @override
  String get projectRestoreAction => '還原';

  @override
  String projectNoticeRestored(Object name) {
    return '已還原「$name」。';
  }

  @override
  String get csSummaryDraftingNotApplicable => '草擬中（無法套用）';

  @override
  String get csSummaryDigestMismatch => '摘要不符（操作停止）';

  @override
  String get csSummaryHasConflict => '有衝突（需要確認）';

  @override
  String get csSummaryNoProposals => '無提案';

  @override
  String get csSummaryPending => '尚未決定';

  @override
  String csSummaryInProgress(Object confirmed, Object total) {
    return '處理中（已確認 $confirmed/$total）';
  }

  @override
  String get refImpactPreexistingRangeLost => '套用前即已處於「參照範圍遺失」狀態。';

  @override
  String get refImpactPreexistingNeedsReview => '套用前即已處於「待確認」狀態。';

  @override
  String get refImpactFullyCovered => '因完全包含於選取的變更範圍內，參照範圍將遺失（不會自動重新連結）。';

  @override
  String get refImpactOverlapped => '因與選取的變更範圍重疊，將標記為「待確認」（不會自動重新連結）。';

  @override
  String get refImpactBoundaryInvalid => '追蹤後的字位邊界或引用文字不符，將標記為「待確認」。';

  @override
  String get refImpactMaintainedNoShift => '位置不變並維持有效。';

  @override
  String refImpactMaintainedShifted(Object shift) {
    return '位置偏移 $shift 個 UTF-16 編碼單位並維持有效。';
  }

  @override
  String get reviewNoticeDrafting => '此變更集仍在草擬中（drafting），無法套用。';

  @override
  String get reviewNoticeDigestInvalid => '已提交變更集的摘要或本文 blob 已毀損或遭到竄改。';

  @override
  String reviewNoticeHistoryInconsistent(Object detail) {
    return '偵測到作者決定歷史不一致：$detail';
  }

  @override
  String get reviewNoticeProposedBlobMismatch => '提案本文 blob 的 SHA-256 不符。';

  @override
  String get reviewNoticeBaseBlobMismatch => '基準本文 blob 的 SHA-256 不符。';

  @override
  String reviewNoticeTicketAdvanced(Object baseTicket, Object liveTicket) {
    return '變更集提交後專案世代已更新（基準 ticket=$baseTicket / 目前 ticket=$liveTicket）。請務必確認目標文件本身一致。';
  }

  @override
  String reviewNoticeParentFolderInvalid(Object detail) {
    return '配置目標資料夾無效：$detail';
  }

  @override
  String get reviewNoticeCreateAlreadyRegistered => '此新增文件提案已經正式登錄。';

  @override
  String get reviewNoticeDraftBaseBlocked => '以草稿為基準的提案無法自動套用。請先儲存正式原稿後再重新提案。';

  @override
  String reviewNoticeDbDraftExists(Object count) {
    return '目標文件在資料庫中尚有 $count 筆未儲存草稿。請先儲存或處理草稿後再執行。';
  }

  @override
  String get reviewNoticeNullMismatch => '目標文件的本文 NULL 狀態與提案基準不符。';

  @override
  String get reviewNoticeBodyChanged => '目標文件的目前本文已與提案基準不同（不會自動覆寫）。';

  @override
  String reviewNoticeRevisionMismatch(Object baseRev, Object currentRev) {
    return '目標文件的目前修訂版本（rev $currentRev）與提案基準（rev $baseRev）不同。';
  }

  @override
  String reviewNoticeRefWarnings(Object count) {
    return '將有 $count 筆連結或錨點變為「待確認」或「參照範圍遺失」（不會自動重新連結）。';
  }

  @override
  String reviewNoticeNotationImpact(Object invalidCount, Object lostCount) {
    return '偵測到對旁註／著重號記法的影響（語法警告 $invalidCount 處、有效記法遺失 $lostCount 處）。';
  }

  @override
  String reviewNoticeCapacityExceed(Object mib) {
    return '資料庫容量（$mib MiB）預計將達到或超過作品匯出 ZIP 上限（64 MiB）。操作本身可繼續，但之後可能無法匯出 ZIP。';
  }

  @override
  String reviewNoticeCapacityWarn(Object mib) {
    return '資料庫容量（$mib MiB）已接近作品匯出 ZIP 上限（64 MiB）。';
  }

  @override
  String get reviewNoticeWorkMissing => '目標作品不存在。';

  @override
  String get reviewNoticeWorkTrashed => '目標作品已移至垃圾桶，無法操作。';

  @override
  String get reviewNoticeFolderMissing => '目標資料夾不存在。';

  @override
  String get reviewNoticeDocMissing => '目標文件不存在。';

  @override
  String get reviewNoticeNodeWorkKindMismatch => '目標節點的所屬作品或類型不符。';

  @override
  String get reviewNoticeFolderTrashed => '目標資料夾已移至垃圾桶。';

  @override
  String get reviewNoticeDocTrashed => '目標文件已移至垃圾桶。';

  @override
  String get reviewNoticeFolderCycle => '偵測到資料夾階層出現循環參照。';

  @override
  String get reviewNoticeAncestorInvalid => '上層資料夾完整性異常。';

  @override
  String get reviewNoticeAncestorTrashed => '上層資料夾位於垃圾桶中，無法操作。';

  @override
  String get reviewNoticeReuseDeletedMismatch => '先前建立的文件狀態（deleted=1）不符。';

  @override
  String get reviewNoticeReuseWorkKindMismatch => '先前建立的文件所屬作品或類型與提案不符。';

  @override
  String get reviewNoticeReuseParentChanged => '先前建立的文件所屬資料夾已變更，無法重新套用。';

  @override
  String get reviewNoticeReuseTitleChanged => '先前建立的文件標題已變更，無法重新套用。';

  @override
  String get reviewNoticeReuseBodyChanged => '先前建立的文件本文已被編輯，為確保安全已停止重新套用。';

  @override
  String get reviewNoticeReuseDraftExists => '先前建立的文件尚有未儲存草稿，無法重新套用。';

  @override
  String reviewNoticePositionOutOfRange(Object maxCount, Object position) {
    return '指定的配置順序（$position）超出目前資料夾項目範圍（0～$maxCount），已停止操作而未自動置於末尾。';
  }

  @override
  String get reviewNoticeGuiComposing => '輸入法組字進行中，請先確認組字後再執行。';

  @override
  String get reviewNoticeGuiSaving => '正在進行儲存，請等待完成後重試。';

  @override
  String get reviewNoticeGuiSaveFailed => '目標文件發生儲存錯誤，請先排除錯誤後再執行。';

  @override
  String get reviewNoticeGuiRecoveredDraft => '目標文件尚有未確認的還原草稿，請先儲存或捨棄後再執行。';

  @override
  String get reviewNoticeGuiDirty => '目標文件尚有未儲存的編輯內容，請先保留目前原稿或儲存後再確認。';

  @override
  String reviewNoticeGuiRevMismatch(Object dbRev, Object editorRev) {
    return '編輯器基準修訂版本（rev $editorRev）與資料庫最新版本（rev $dbRev）不符。';
  }

  @override
  String get reviewNoticeGuiBodyMismatch => '編輯器中的本文與資料庫已儲存本文不符。';

  @override
  String get reviewNoticeGuiRefsMismatch => '編輯器中的參照與錨點狀態與資料庫已儲存狀態不符。';

  @override
  String reviewNoticeDiffTokensExceeded(Object limit) {
    return '變更行數超過部分採用的安全上限（$limit 個權杖），已停用部分採用。請使用全文套用或手動編輯。';
  }

  @override
  String reviewNoticeDiffStepsExceeded(Object limit) {
    return '差異比對超過安全上限（$limit 步），已停用部分採用。請使用全文套用或手動編輯。';
  }

  @override
  String get replaceBlockedEmptySearch => '請輸入尋找文字。';

  @override
  String get replaceBlockedSameText => '尋找文字與取代文字相同。';

  @override
  String get replaceBlockedInvalidUnicode => '尋找或取代文字包含無效的 Unicode 邊界。';

  @override
  String replaceBlockedMidGrapheme(Object name) {
    return '「$name」中有符合位置落在字元邊界中途。';
  }

  @override
  String replaceBlockedHasDraft(Object name) {
    return '「$name」尚有草稿，請先儲存或解決衝突後再試。';
  }

  @override
  String replaceBlockedLinkOverlap(Object name) {
    return '「$name」中有符合項目與連結或錨點重疊，請確認範圍。';
  }

  @override
  String replaceBlockedLinkBoundary(Object name) {
    return '無法維持「$name」中的連結或錨點邊界。';
  }

  @override
  String get replaceBlockedDocChanged => '預覽後文件或版本已變更，請重新預覽。';

  @override
  String get replaceBlockedHistoryChanged => '文件或目前版本已變更，請重新開啟修訂歷史。';

  @override
  String get defaultExportDbFilename => '創作机.db';

  @override
  String get defaultRescueTxtFilename => '未儲存原稿.txt';

  @override
  String historyDiagEventScopeMismatch(Object eventId) {
    return '事件 $eventId 的所屬變更集或提案 ID 不符。';
  }

  @override
  String historyDiagEventTargetMissing(Object eventId, Object targetEventId) {
    return '事件 $eventId 參照了不存在或後續的事件 $targetEventId。';
  }

  @override
  String historyDiagConflictOutcomeInvalid(Object eventId) {
    return 'conflict_blocked 事件 $eventId 的 outcome 無效。';
  }

  @override
  String historyDiagInvalidTransition(
    Object eventId,
    Object operation,
    Object state,
  ) {
    return '事件 $eventId（$operation）自無效狀態 $state 執行。';
  }

  @override
  String historyDiagUndoMismatch(Object eventId) {
    return '事件 $eventId（undo）的狀態或目標事件不一致。';
  }

  @override
  String historyDiagRedoMismatch(Object eventId) {
    return '事件 $eventId（redo）的狀態或目標事件不一致。';
  }

  @override
  String historyDiagConfirmTargetMismatch(Object eventId) {
    return '事件 $eventId（confirm）的目標事件與最新有效事件不符。';
  }

  @override
  String historyDiagUnconfirmTargetMismatch(Object eventId) {
    return '事件 $eventId（unconfirm）的目標事件與最新有效事件不符。';
  }

  @override
  String historyDiagUnknownOperation(Object operation) {
    return '未知的操作類型：$operation';
  }

  @override
  String historyDiagNonPendingWithoutEvents(Object proposalId) {
    return '提案 $proposalId 沒有任何事件記錄，卻存在非 pending 的狀態列。';
  }

  @override
  String historyDiagProjectionMismatch(Object proposalId) {
    return '提案 $proposalId 的狀態投影表與事件歷史重建結果不符。';
  }

  @override
  String get partialApplyErrNoChanges => '變更提案與基準本文之間沒有差異。';

  @override
  String get partialApplyErrEmptySelection => '請至少選取 1 處變更以套用。';

  @override
  String partialApplyErrUnknownHunkId(Object hunkId) {
    return '指定了未知的變更區塊 ID：$hunkId';
  }

  @override
  String get partialApplyErrUnsupported => '此變更提案不支援部分採用，請使用全文套用或手動編輯。';

  @override
  String get partialApplyErrInvalidHunkRange => '選取的變更範圍重疊或順序無效。';

  @override
  String get partialApplyErrGraphemeBoundary => '因選取的變更邊界落在字位叢集中途，已停止自動套用。';

  @override
  String get partialApplyErrCrlfFusion =>
      '因部分採用邊界會使獨立的 CR 與 LF 結合成換行符而改變換行類型，已停止自動套用。';

  @override
  String get partialApplyErrFullApplyMismatch => '全選後的合成結果與提案本文不符，為確保安全已停止。';

  @override
  String get partialApplyErrResultGraphemeFusion =>
      '因部分採用拼接邊界會導致組合字元或字位融合，已停止自動套用。';
}
