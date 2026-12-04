// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Sousakutsukue';

  @override
  String get appEvaluationTitle => 'Sousakutsukue v0.1.3 Evaluation';

  @override
  String get appProjectValidationTitle => 'Sousakutsukue Project Validation';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonCancelAction => 'Cancel';

  @override
  String get commonClose => 'Close';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonSave => 'Save';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonRename => 'Rename';

  @override
  String get commonMove => 'Move';

  @override
  String get commonMoveUp => 'Move Up';

  @override
  String get commonMoveDown => 'Move Down';

  @override
  String get commonBack => 'Back';

  @override
  String get commonExecute => 'Run';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonName => 'Name';

  @override
  String get commonWork => 'Work';

  @override
  String get commonDocument => 'Document';

  @override
  String get commonFolder => 'Folder';

  @override
  String get commonWorkRoot => 'Work Root';

  @override
  String get commonWorkRootShort => 'Work Root';

  @override
  String get commonTrash => 'Trash';

  @override
  String get commonMoveToTrash => 'Move to Trash';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonReference => 'Reference';

  @override
  String get commonProcessing => 'Processing…';

  @override
  String get commonUnknown => 'Unknown';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get appearanceSettingsTitle => 'Appearance Settings';

  @override
  String get appearanceSystem => 'Follow System';

  @override
  String get appearanceLight => 'Light';

  @override
  String get appearanceDark => 'Dark';

  @override
  String get appearanceSaveFailed => 'Could not save appearance settings.';

  @override
  String get languageSettingsTitle => 'Display Language';

  @override
  String get languageSystem => 'Follow System';

  @override
  String get languageJapanese => '日本語 (Japanese)';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageTraditionalChinese => '繁體中文 (Traditional Chinese)';

  @override
  String get languageSaveFailed => 'Could not save display language settings.';

  @override
  String get settingsMenuTooltip => 'Files & Settings';

  @override
  String get settingsLanguageAndAppearance => 'Language & Appearance';

  @override
  String libraryOpenFailedWithError(Object error) {
    return 'Could not open library.\n$error';
  }

  @override
  String get libraryOpenFailedTitle => 'Could not open library';

  @override
  String get libraryOpenFailedHint =>
      'Your original files are preserved. Choose a file to open or a recovery option.';

  @override
  String get libraryOpenTitle => 'Open Library';

  @override
  String get libraryReregisterTitle => 'Re-register catalog?';

  @override
  String libraryReregisterBody(Object name) {
    return 'Selected DB: $name\nThe current catalog will be kept and a new catalog will be registered.';
  }

  @override
  String get libraryInspectAndReregister => 'Inspect & Re-register';

  @override
  String get libraryRestoreFromBackup => 'Restore from SQLite Backup';

  @override
  String get libraryCreateRecoveryTitle => 'Create an empty recovery library?';

  @override
  String get libraryCreateRecoveryBody =>
      'A new library will be created under another name and selected. Original files are preserved.';

  @override
  String get libraryCreateWithNewName => 'Create New';

  @override
  String get libraryCreateRecoveryButton => 'Create Empty Recovery Library';

  @override
  String get statusSaved => 'Saved';

  @override
  String get statusSaving => 'Saving…';

  @override
  String get statusDraftRestoredUnsaved => 'Draft restored (unsaved)';

  @override
  String get statusDraftConflicted => 'Older draft (conflicts with manuscript)';

  @override
  String get statusAiProposalSynced => 'AI proposal synced';

  @override
  String statusSaveFailedKeptDraft(Object detail) {
    return 'Save failed (draft kept): $detail';
  }

  @override
  String get statusSaveConflictKeptDraft => 'Save conflict (draft kept)';

  @override
  String get statusDraftSavedUnsaved => 'Draft saved (unsaved)';

  @override
  String statusDraftWriteFailed(Object detail) {
    return 'Draft write failed: $detail';
  }

  @override
  String statusSaveAndDraftFailed(Object draftError, Object saveError) {
    return 'Save failed: $saveError / Draft write failed: $draftError';
  }

  @override
  String get statusComposingUnsaved =>
      'Unsaved — finish IME composition before saving.';

  @override
  String deskEditingTitle(Object name) {
    return 'Editing: $name';
  }

  @override
  String get deskDocumentListTooltip => 'Document List';

  @override
  String get deskProjectListTooltip => 'Project List';

  @override
  String get deskTitleSearchTooltip => 'Search Document Titles';

  @override
  String get deskWorkSearchTooltip => 'Search Entire Work';

  @override
  String get deskDocFindTooltip => 'Find in Document';

  @override
  String get deskAiProposalsTooltip => 'AI Proposals';

  @override
  String get deskReplaceTooltip => 'Find & Replace';

  @override
  String get deskExpandCollapseTooltip => 'Expand / Collapse';

  @override
  String get deskOpenInReference => 'Open in Reference';

  @override
  String get deskSelectWorkHint => 'Select Work';

  @override
  String get deskNewWork => 'New Work';

  @override
  String get deskNewFolder => 'New Folder';

  @override
  String get deskNewDocument => 'New Document';

  @override
  String get deskWorkActionsTooltip => 'Work Actions';

  @override
  String get deskRenameWork => 'Rename Work';

  @override
  String get deskTrashWork => 'Move Work to Trash';

  @override
  String get deskMoveDestination => 'Move Destination';

  @override
  String get deskEmptySelectDocument => 'Select a document to write';

  @override
  String get deskEmptyNoWorksInProject => 'No visible works in this project';

  @override
  String get deskEmptyCreateWorkToStart => 'Create a work to start writing';

  @override
  String get deskCharacterCountSuffix => ' chars';

  @override
  String get deskSplitClose => 'Close Split';

  @override
  String get deskSplitOpen => 'Split View';

  @override
  String get deskReturnToEditor => 'Back to Editor';

  @override
  String get deskShowReference => 'Show Reference';

  @override
  String get deskCloseTab => 'Close Tab';

  @override
  String get deskCloseReferenceTab => 'Close Reference Tab';

  @override
  String deskReferenceReadOnlyHeader(Object title) {
    return 'Reference (Read-Only) · $title';
  }

  @override
  String get deskWriteFromHere => 'Write from Here';

  @override
  String get deskOpenLink => 'Open Link';

  @override
  String get deskImeReconvert => 'Reconvert';

  @override
  String get menuImportLegacySqlite => 'Import Legacy SQLite';

  @override
  String get menuExportSqlite => 'Export SQLite';

  @override
  String get menuRestoreExportedSqlite => 'Restore from Exported SQLite';

  @override
  String get menuSwitchLibrary => 'Switch Library';

  @override
  String get menuEditDefaultCategories => 'Edit Default Categories';

  @override
  String get menuAddBookmark => 'Add Bookmark';

  @override
  String get menuBookmarkList => 'Bookmarks';

  @override
  String get menuPreviousEditPos => 'Previous Edit Position';

  @override
  String get menuNextEditPos => 'Next Edit Position';

  @override
  String get menuRecentEditPos => 'Recent Edit Positions';

  @override
  String get menuResumeFromDraft => 'Resume from Draft';

  @override
  String get menuDocumentHistory => 'Revision History';

  @override
  String get menuRescueTextToTxt => 'Export Current Text to TXT';

  @override
  String get menuCheckSqliteIntegrity => 'Check SQLite Integrity';

  @override
  String get msgSqliteIntegrityPassed => 'SQLite integrity check passed.';

  @override
  String get msgWorkChanged => 'The active work has changed.';

  @override
  String get msgFinishImeAndSave =>
      'Finish IME composition and wait for saving to complete.';

  @override
  String get msgSaveTargetDocFirst =>
      'Save the open target document before proceeding.';

  @override
  String get msgDocRevisionChanged =>
      'The open document revision has changed. Please reopen it.';

  @override
  String msgReplaceCompleted(Object docCount, Object matchCount) {
    return 'Replaced $matchCount occurrence(s) in $docCount document(s).';
  }

  @override
  String get msgReplaceSaveFailed =>
      'Could not save replacement. Changes to target documents were cancelled.';

  @override
  String msgRevisionRestored(Object revision) {
    return 'Restored text from revision $revision.';
  }

  @override
  String get msgHistoryLoadOrRestoreFailed =>
      'Could not load history or save the restored revision.';

  @override
  String get msgBodyChangedAfterSearch =>
      'Text changed after search. Please search again.';

  @override
  String get msgWaitImeOrSaveBeforeSwitch =>
      'Finish IME composition or wait for saving before switching.';

  @override
  String get msgDraftWriteErrorRescue =>
      'Could not write draft. Retry or export text to a separate file.';

  @override
  String get msgOpenDocInfoWriteFailed => 'Could not save open document state.';

  @override
  String get msgFinishImeBeforeSwitch =>
      'Finish IME composition before switching.';

  @override
  String get msgCheckLinkSourceRange => 'Check the link source range.';

  @override
  String get msgTargetProjectUnknown =>
      'Cannot identify the target\'s project.';

  @override
  String get msgTargetProjectUnregistered =>
      'The target project is not registered.';

  @override
  String get msgSourceProjectUnregistered =>
      'The source project is not registered.';

  @override
  String get msgDocMissingOrTrashed => 'Document not found or in Trash.';

  @override
  String get msgBrokenLinkDeleted =>
      'Broken link: source or target was deleted.';

  @override
  String get msgReferencePositionUncertain =>
      'Cannot confirm reference position. Check the document\'s reference list.';

  @override
  String get msgCheckPosition => 'Please check the position.';

  @override
  String get dialogRestoreFromTrash => 'Restore from Trash';

  @override
  String trashWorkPrefix(Object name) {
    return 'Work · $name';
  }

  @override
  String get msgRestoreParentFolderFirst => 'Restore the parent folder first.';

  @override
  String get msgRestoreWorkFirst => 'Restore the work from Trash first.';

  @override
  String get msgRestoreDocOrParentFirst =>
      'Restore the document or parent folder from Trash first.';

  @override
  String dialogImportLegacySummary(
    Object items,
    Object warnings,
    Object works,
  ) {
    return '$works work(s), $items document(s)\n$warnings';
  }

  @override
  String get buttonImportAsCopy => 'Import as Copy';

  @override
  String get buttonImportNormal => 'Normal Import';

  @override
  String msgImportResult(Object count) {
    return 'Imported $count work(s). Existing imports remain visible.';
  }

  @override
  String get msgSqliteExportedAndroid =>
      'Exported SQLite to the selected destination.';

  @override
  String get msgSqliteExtRequired => 'Specify a .db or .db.bak file.';

  @override
  String msgSqliteExportedPath(Object path) {
    return 'Exported SQLite.\n$path';
  }

  @override
  String msgTextRescuedPath(Object path) {
    return 'Exported text backup.\n$path';
  }

  @override
  String get dialogDefaultCategoriesTitle => 'Default Categories';

  @override
  String get dialogAddCategory => 'Add Category';

  @override
  String get dialogRenameCategory => 'Rename Category';

  @override
  String get buttonResetToDefault => 'Reset to Default';

  @override
  String get msgNoEditPosToMove => 'No edit position to navigate to.';

  @override
  String get msgNoRecentEditPos => 'No recent edit positions yet.';

  @override
  String get msgPositionUnknown => 'Position unavailable';

  @override
  String get msgCannotOpenDocument => 'Cannot open this document.';

  @override
  String get msgBodyChangedRecheckBookmark =>
      'Text changed. Verify the position before adding a bookmark.';

  @override
  String get msgBookmarkWriteFailed => 'Could not save bookmark.';

  @override
  String get dialogRenameBookmark => 'Rename Bookmark';

  @override
  String get bookmarkEmpty => 'No bookmarks.';

  @override
  String get bookmarkStatusCheck => 'Check position';

  @override
  String get bookmarkStatusValid => 'Valid';

  @override
  String get bookmarkStatusVerifyOnJump => 'Verify on jump';

  @override
  String get bookmarkDeletedDoc => 'Deleted document';

  @override
  String get bookmarkNoDoc => 'Missing document';

  @override
  String bookmarkActionsTooltip(Object name) {
    return 'Bookmark actions · $name';
  }

  @override
  String get bookmarkOpenInEditor => 'Open in Editor';

  @override
  String get bookmarkOpenInReference => 'Open in Reference';

  @override
  String get bookmarkResetToCurrent => 'Update to Current Position';

  @override
  String get bookmarkNameOptional => 'Name (optional)';

  @override
  String lineStatus(Object current, Object total) {
    return 'Line $current / $total';
  }

  @override
  String previewSingleLine(Object line) {
    return 'Line $line';
  }

  @override
  String previewLineRange(Object end, Object start) {
    return 'Lines $start–$end';
  }

  @override
  String previewJumpUnselected(Object lineText, Object number) {
    return 'Change #$number (Keep Original) · $lineText';
  }

  @override
  String previewJumpDeletionBoundary(Object lineText, Object number) {
    return 'Change #$number (Deletion Boundary) · $lineText';
  }

  @override
  String previewJumpAdopted(Object lineText, Object number) {
    return 'Change #$number (Selected) · $lineText';
  }

  @override
  String get findMatchCountZero => '0 matches';

  @override
  String get findPrevTooltip => 'Previous Match';

  @override
  String get findNextTooltip => 'Next Match';

  @override
  String get findCloseTooltip => 'Close Find';

  @override
  String get workFindContinueFailed =>
      'Could not continue search. Please search again.';

  @override
  String get workFindRunTooltip => 'Search Work';

  @override
  String get workFindCloseTooltip => 'Close Work Search';

  @override
  String get workFindCancel => 'Stop Search';

  @override
  String get workFindNoMatches => 'No matches in this scope.';

  @override
  String workFindDocHitCount(Object count, Object title) {
    return '$title · $count match(es)';
  }

  @override
  String get workFindLoadMore => 'Load More Results';

  @override
  String get titlePaletteNoMatches => 'No matching documents.';

  @override
  String titlePaletteOpenRefTooltip(Object name) {
    return 'Open in Reference · $name';
  }

  @override
  String get replaceImeError =>
      'Finish IME composition in the find/replace fields.';

  @override
  String get replacePreviewFailed => 'Could not build replacement preview.';

  @override
  String get replaceVerbDelete => 'Delete';

  @override
  String get replaceVerbReplace => 'Replace';

  @override
  String replaceConfirmTitle(Object verb) {
    return 'Confirm $verb?';
  }

  @override
  String replaceConfirmBody(Object docCount, Object matchCount, Object verb) {
    return '$verb $matchCount match(es) across $docCount document(s). Previous text and references are kept in history.';
  }

  @override
  String get replaceConfirmNotationWarning =>
      '\nSome notation entries need review. Preview text will be saved verbatim.';

  @override
  String replaceConfirmExecute(Object verb) {
    return 'Run $verb';
  }

  @override
  String replaceDocHitCount(Object count, Object name) {
    return '$name · $count match(es)';
  }

  @override
  String replaceBeforePrefix(Object excerpt) {
    return 'Before  $excerpt';
  }

  @override
  String replaceAfterPrefix(Object excerpt) {
    return 'After  $excerpt';
  }

  @override
  String replaceNotationWarningCount(Object count) {
    return 'Notation needs review: $count';
  }

  @override
  String get replaceSearchLabel => 'Find';

  @override
  String get replaceReplacementLabel => 'Replace with';

  @override
  String get replaceScopeCurrentDoc => 'Current Document';

  @override
  String get replaceScopeWholeWork => 'Entire Work';

  @override
  String replaceSummaryCounts(Object docCount, Object matchCount) {
    return '$matchCount match(es) / $docCount document(s)';
  }

  @override
  String get replaceSummaryFirstMatchNote => ' · Near first match per document';

  @override
  String get replacePreviewButton => 'Preview';

  @override
  String get replaceReviewButton => 'Review Replace';

  @override
  String historyRevisionLabel(Object revision) {
    return 'Revision $revision';
  }

  @override
  String historyRevisionCurrentLabel(Object revision) {
    return 'Revision $revision (Current)';
  }

  @override
  String historyRevisionBodyTitle(Object revision) {
    return 'Text of Revision $revision';
  }

  @override
  String get historyRestoreAsNewRevision => 'Restore as New Revision';

  @override
  String get backlinksHeader => 'Backlinks to This Document';

  @override
  String get backlinksEmpty => 'No backlinks.';

  @override
  String get backlinksWholeDocument => 'Whole Document';

  @override
  String get backlinksAnchorLost => 'Anchor missing';

  @override
  String get backlinksCannotOpenDoc => 'Cannot open document';

  @override
  String backlinksCountLabel(Object count) {
    return 'Backlinks ($count)';
  }

  @override
  String get refStatusActive => 'Active';

  @override
  String get refStatusNeedsReview => 'Needs Review';

  @override
  String get refStatusRangeLost => 'Range Lost';

  @override
  String get refSelectLinkSourceRange =>
      'Select text in the manuscript for the link source.';

  @override
  String get refMenuTooltip => 'Internal Links & Anchors';

  @override
  String get refCreateAnchor => 'Create Anchor';

  @override
  String get refAnchorList => 'Anchors';

  @override
  String get refAddInternalLink => 'Add Internal Link';

  @override
  String get refInternalLinkList => 'Internal Links';

  @override
  String get refSelectAnchorRange =>
      'Select text in the manuscript for the anchor.';

  @override
  String get refAnchorNameLabel => 'Anchor Name';

  @override
  String get refSelectLinkOrOpenList =>
      'Place the caret on a link or open it from the Internal Links list.';

  @override
  String get refListEmpty => 'No items registered.';

  @override
  String get refRenameShort => 'Rename';

  @override
  String get refChangeTarget => 'Change Target';

  @override
  String get refReassignSelection => 'Reassign to Selection';

  @override
  String get refUnlink => 'Unlink';

  @override
  String get refBrokenDocMissing =>
      'Broken link (document missing or in Trash)';

  @override
  String refBrokenAnchorMissing(Object label) {
    return '$label / Broken link (anchor missing)';
  }

  @override
  String get refTargetDialogTitle => 'Internal Link Target';

  @override
  String get refLinkToWholeDoc => 'Link to Whole Document';

  @override
  String get refSelectAnchorHint => 'Select Anchor';

  @override
  String get reviewScreenTitle => 'Review & Apply AI Proposals';

  @override
  String get reviewRefreshTooltip => 'Refresh';

  @override
  String get reviewEmptyMessage =>
      'No AI proposals are registered for this work or library yet.';

  @override
  String reviewOperationError(Object error) {
    return 'An error occurred: $error';
  }

  @override
  String get reviewReasonOptional => 'Reason (optional)';

  @override
  String get reviewConfirmFullApplyTitle => 'Confirm Full Apply';

  @override
  String get reviewConfirmPartialApplyTitle => 'Confirm Partial Apply';

  @override
  String reviewConfirmApplyBody(Object notes) {
    return 'Please review the notices below. Apply these changes to the manuscript?\n\n$notes';
  }

  @override
  String get reviewConfirmApplyButton => 'Apply';

  @override
  String reviewCreateDocSuccess(Object title) {
    return 'Registered new document \"$title\".';
  }

  @override
  String reviewFullApplySuccess(Object title) {
    return 'Applied full proposal to \"$title\".';
  }

  @override
  String reviewPartialApplySuccess(Object count, Object title) {
    return 'Partially applied $count selected change(s) to \"$title\".';
  }

  @override
  String get reviewBatchApplyTitle => 'Batch Apply Across Documents';

  @override
  String reviewBatchApplyBody(Object count) {
    return 'Apply $count pending proposal(s) in a single atomic transaction. If any proposal fails or conflicts, all changes are rolled back. Continue?';
  }

  @override
  String get reviewBatchApplyConfirm => 'Batch Apply';

  @override
  String reviewBatchApplySuccess(Object count) {
    return 'Batch applied $count proposal(s).';
  }

  @override
  String get reviewRejectTitle => 'Reject AI Proposal';

  @override
  String get reviewRejectHint => 'e.g., Tone does not match the work';

  @override
  String reviewRejectSuccess(Object title) {
    return 'Marked proposal for \"$title\" as rejected (history preserved).';
  }

  @override
  String reviewUndoSuccess(Object title) {
    return 'Undid applied proposal for \"$title\" (Undo).';
  }

  @override
  String reviewRedoSuccess(Object title) {
    return 'Reapplied proposal for \"$title\" (Redo).';
  }

  @override
  String reviewConfirmDecisionSuccess(Object title) {
    return 'Confirmed author decision for \"$title\" (history preserved).';
  }

  @override
  String get reviewUnconfirmTitle => 'Unconfirm Decision';

  @override
  String get reviewUnconfirmBody =>
      'Past confirmation events are never deleted. A new Unconfirm event will be appended to return to unconfirmed state. Continue?';

  @override
  String get reviewUnconfirmConfirm => 'Unconfirm';

  @override
  String get reviewUnconfirmSuccess =>
      'Decision unconfirmed and returned to unconfirmed state (logged).';

  @override
  String reviewChangeSetListHeader(Object count) {
    return 'AI Change Sets ($count)';
  }

  @override
  String get reviewChangeSetDrafting => 'Drafting';

  @override
  String reviewChangeSetMeta(
    Object createCount,
    Object editCount,
    Object summary,
  ) {
    return 'Edit $editCount / New $createCount · $summary';
  }

  @override
  String reviewSubmittedAt(Object time) {
    return '\nSubmitted: $time';
  }

  @override
  String reviewLastActionAt(Object time) {
    return ' / Last: $time';
  }

  @override
  String reviewProposalListHeader(Object count) {
    return 'Proposed Documents ($count)';
  }

  @override
  String reviewBatchApplyButton(Object count) {
    return 'Batch Apply ($count)';
  }

  @override
  String get reviewKindCreateDoc => 'New Document Proposal';

  @override
  String get reviewKindEditDoc => 'Edit Proposal';

  @override
  String get reviewConflictTag => ' (Conflict)';

  @override
  String get reviewSelectProposalPrompt =>
      'Select a proposal from the list on the left.';

  @override
  String reviewRationale(Object rationale) {
    return 'Rationale: $rationale';
  }

  @override
  String reviewPlacement(Object folder, Object position) {
    return 'Location: $folder (Position: $position)';
  }

  @override
  String get reviewPositionTail => 'End';

  @override
  String reviewRevisionCompare(Object baseRev, Object currentRev) {
    return 'Base: rev $baseRev / Current DB: rev $currentRev';
  }

  @override
  String reviewBaseSha(Object sha) {
    return 'Base SHA: $sha';
  }

  @override
  String reviewProposedSha(Object sha) {
    return 'Proposed SHA: $sha';
  }

  @override
  String reviewConflictBanner(Object messages) {
    return 'Apply blocked due to conflict:\n$messages';
  }

  @override
  String get reviewTabDiff => 'Diff & Partial Apply';

  @override
  String get reviewTabPreview => 'Result Preview & Impact';

  @override
  String get reviewTabHistory => 'Decision History';

  @override
  String get reviewApplyAllButton => 'Apply All';

  @override
  String reviewApplySelectedButton(Object selected, Object total) {
    return 'Partial Apply ($selected/$total)';
  }

  @override
  String get reviewRegisterNewDocButton => 'Register New Document';

  @override
  String get reviewRejectButton => 'Reject';

  @override
  String get reviewUndoButton => 'Undo Apply (Undo)';

  @override
  String get reviewRedoButton => 'Reapply (Redo)';

  @override
  String get reviewConfirmButton => 'Confirm Decision';

  @override
  String get reviewUnconfirmButton => 'Unconfirm';

  @override
  String reviewNewDocTitle(Object title) {
    return 'New Document Title: $title';
  }

  @override
  String get reviewNoDiff => 'No differences between base and proposed text.';

  @override
  String get reviewSelectAllHunks => 'Select All';

  @override
  String get reviewClearAllHunks => 'Clear Selection';

  @override
  String reviewSelectionSummary(
    Object selected,
    Object total,
    Object unselected,
  ) {
    return 'Selected: $selected / $total ($unselected kept as original)';
  }

  @override
  String get reviewHunkKindInsert => 'Insert';

  @override
  String get reviewHunkKindDelete => 'Delete';

  @override
  String get reviewHunkKindReplace => 'Replace';

  @override
  String reviewHunkHeader(
    Object end,
    Object kind,
    Object number,
    Object start,
  ) {
    return 'Change #$number ($kind · Lines $start–$end)';
  }

  @override
  String get reviewSelectRangeToHere => 'Select Range Here';

  @override
  String get reviewJumpToPreview => 'View in Preview';

  @override
  String get reviewChipAdopted => 'Selected';

  @override
  String get reviewChipKeepOriginal => 'Keep Original';

  @override
  String get reviewInlineDiffPrefix => 'Inline diff: ';

  @override
  String get reviewSelectAtLeastOne =>
      'Select at least one change to preview the result.';

  @override
  String get reviewAllUnselectedNotice =>
      'All changes are currently unselected (showing original text preview · select at least 1 change to apply).';

  @override
  String reviewPreviewSummary(Object selected, Object sha, Object unselected) {
    return 'Selected: $selected / Unselected: $unselected / Result SHA: $sha';
  }

  @override
  String reviewRefImpactsHeader(Object count) {
    return 'Impact on Anchors & Internal Links ($count)';
  }

  @override
  String reviewRefImpactTitle(Object kind, Object name) {
    return '$kind: $name';
  }

  @override
  String get reviewResultBodyHeader => 'Resulting Manuscript Preview';

  @override
  String get reviewHistoryEmpty =>
      'No author decision history for this proposal yet.';

  @override
  String reviewHistoryTime(Object time) {
    return 'Time: $time';
  }

  @override
  String reviewHistoryConflictCode(Object code) {
    return '\nConflict code: $code';
  }

  @override
  String reviewHistoryMemo(Object memo) {
    return '\nNote: $memo';
  }

  @override
  String get proposalStatePending => 'Pending';

  @override
  String get proposalStateAppliedUnconfirmed => 'Applied (Unconfirmed)';

  @override
  String get proposalStateUndoneUnconfirmed => 'Undone (Unconfirmed)';

  @override
  String get proposalStateRejectedUnconfirmed => 'Rejected (Unconfirmed)';

  @override
  String get proposalStateAppliedConfirmed => 'Applied (Confirmed)';

  @override
  String get proposalStateRejectedConfirmed => 'Rejected (Confirmed)';

  @override
  String get opApply => 'Apply All';

  @override
  String get opPartialApply => 'Partial Apply';

  @override
  String get opReject => 'Reject';

  @override
  String get opUndo => 'Undo Apply (Undo)';

  @override
  String get opRedo => 'Reapply (Redo)';

  @override
  String get opConfirm => 'Confirm Decision';

  @override
  String get opUnconfirm => 'Unconfirm Decision';

  @override
  String get opConflictBlocked => 'Blocked by Conflict';

  @override
  String get csSummaryDrafting => 'AI Drafting';

  @override
  String get csSummaryAllConfirmed => 'All Confirmed';

  @override
  String csSummaryPendingCount(Object count) {
    return '$count Pending';
  }

  @override
  String get csSummaryUnconfirmed => 'Unconfirmed';

  @override
  String get evalUnsupportedPlatform =>
      'This evaluation build supports Windows and Android.';

  @override
  String get evalWindowsDataDirError =>
      'Could not locate Windows local application data directory.';

  @override
  String evalLaunchFailed(Object error) {
    return 'Could not launch evaluation build.\n$error';
  }

  @override
  String get projectFileTypeZip => 'Work ZIP';

  @override
  String get projectFileTypeLegacySqlite => 'Legacy SQLite';

  @override
  String get projectErrConflictSameId =>
      'A work with the same ID already exists with different content. Existing work was not modified.';

  @override
  String get projectErrOutputExists =>
      'An output file with the same name already exists.';

  @override
  String projectErrProcessFile(Object code) {
    return 'Could not process the selected file. Check format and free space, then try again.\n($code)';
  }

  @override
  String projectErrFileAccess(Object message) {
    return 'Could not access the file. Check destination and permissions.\n$message';
  }

  @override
  String get projectErrSelectZip =>
      'Please select a Sousakutsukue work ZIP file.';

  @override
  String get projectErrSelectLegacySqlite =>
      'Please select a legacy library SQLite file.';

  @override
  String get projectNoticeZipImported => 'Work ZIP registered.';

  @override
  String get projectNoticeZipAlreadyRegistered =>
      'An identical work is already registered.';

  @override
  String get projectNoticeAllWorksMigrated =>
      'Verified and registered all works for editing. Original legacy DB is preserved.';

  @override
  String get projectInspectLegacyTitle => 'Inspect Legacy DB';

  @override
  String get projectInspectLegacyBody =>
      'Opens a temporary copy of the selected legacy SQLite. Edits in the temporary copy will be discarded and will not affect the original DB.';

  @override
  String get projectSelectLegacySqliteButton => 'Choose Legacy SQLite';

  @override
  String get projectErrMustBeLegacySqlite =>
      'Please select a legacy SQLite file.';

  @override
  String get projectListTitle => 'Projects';

  @override
  String get projectEvalSampleHint =>
      'Use an evaluation sample or copy. Uncompressed work ZIP limit is 64 MiB.';

  @override
  String get projectMigrateFromLegacy => 'Migrate Legacy SQLite';

  @override
  String get projectImportZip => 'Import Work ZIP';

  @override
  String get projectInspectPreservedLegacy => 'Inspect Preserved Legacy DB';

  @override
  String get projectReinspectList => 'Re-scan List';

  @override
  String projectPendingMigrations(Object count) {
    return '$count pending migration(s). Select the same legacy SQLite to retry.';
  }

  @override
  String get projectEmptyList =>
      'No registered projects yet. Click \"Create New Project\" to start writing from scratch, or import a legacy SQLite or Work ZIP.';

  @override
  String get projectRejectedHeader => 'Unreadable / Corrupted / Conflicts';

  @override
  String projectItemTitle(Object name) {
    return '$name Project';
  }

  @override
  String projectDuplicateSuffix(Object index) {
    return ' (Duplicate $index)';
  }

  @override
  String projectItemSubtitle(Object name, Object status) {
    return 'Work: $name\n$status';
  }

  @override
  String get projectStatusSelected => 'Active · Registered';

  @override
  String get projectStatusRegistered => 'Registered';

  @override
  String get projectDetailsTooltip => 'Project Details';

  @override
  String projectDetailsBody(Object id, Object path, Object workId) {
    return 'Project ID: $id\nWork ID: $workId\nPath: $path';
  }

  @override
  String get projectExportZipTooltip => 'Export Work ZIP';

  @override
  String get projectNoticeZipExported => 'Work ZIP exported.';

  @override
  String get projectMigrationPreviewTitle => 'Legacy Library Migration Preview';

  @override
  String get projectLegacyNovelAppDesc => 'Legacy novel app SQLite (ID 0, v10)';

  @override
  String projectDirectMigrationCounts(Object documents, Object works) {
    return 'Will migrate all $works work(s) and $documents document(s).';
  }

  @override
  String get projectDirectMigrationPreserve =>
      'Categories, legacy IDs, revision numbers, timestamps, and extra columns are preserved verbatim.';

  @override
  String projectDirectMigrationMetadata(Object count) {
    return '$count shared metadata record(s) are preserved with the import set.';
  }

  @override
  String get projectDirectMigrationDedup =>
      'Identical backups are not re-registered; different backups are imported separately.';

  @override
  String get projectNoWorksToMigrate => 'No works to migrate.';

  @override
  String get projectLegacyDeskSqlite => 'Legacy Sousakutsukue SQLite';

  @override
  String projectSqliteFormatHeader(Object appId, Object label, Object version) {
    return '$label (ID $appId, v$version)';
  }

  @override
  String get projectCannotMigrateInvalid =>
      'Cannot migrate because format, version, or data integrity could not be verified.';

  @override
  String projectLegacyCounts(
    Object documents,
    Object drafts,
    Object revisions,
    Object works,
  ) {
    return '$works work(s), $documents document(s), $revisions revision(s), $drafts draft(s).';
  }

  @override
  String projectCrossRefCounts(Object cross, Object unresolved) {
    return '$cross cross-work reference(s), $unresolved unresolved.';
  }

  @override
  String projectWorkMigrationEntry(Object id, Object name, Object status) {
    return 'Work: $name ($id)\n$status';
  }

  @override
  String get projectWorkRegisterSeparate => 'Register as separate project';

  @override
  String get projectWorkDestinationUnset => 'Destination undecided';

  @override
  String projectIssueCheck(Object code) {
    return 'Check: $code';
  }

  @override
  String projectIssueMigration(Object code) {
    return 'Migration: $code';
  }

  @override
  String projectTempSpaceEstimate(Object mib) {
    return 'Estimated temporary space: $mib MiB. Work ZIP limit is 64 MiB.';
  }

  @override
  String get projectMigrationNonDestructiveNote =>
      'Original SQLite is not modified. Per-work folders and SQLite files will be created in the workspace.';

  @override
  String get projectMigrateAllButton => 'Migrate All Works';

  @override
  String get projectErrInvalidActiveRange =>
      'Stopped Work ZIP export / integrity verification (diagnostic code: invalid_active_range). An active decoration or reference range does not match the manuscript text, so processing was halted to protect data integrity. Your original project data was not modified. Please check the decoration/reference state of the affected document.';

  @override
  String get projectCreateNewButton => 'Create New Project';

  @override
  String get projectCreateTitle => 'Create New Project';

  @override
  String get projectCreateDescription =>
      'Creates a new work project. The project name and work title share the same display name.';

  @override
  String get projectNameFieldLabel => 'Project / Work Name';

  @override
  String get projectNameFieldHint => 'e.g. New Story';

  @override
  String get projectCreateAction => 'Create';

  @override
  String projectNoticeCreated(Object name) {
    return 'Created new project \"$name\".';
  }

  @override
  String get projectErrNameEmpty => 'Please enter a project / work name.';

  @override
  String get projectErrNameTooLong =>
      'Project / work name must be 120 characters or fewer.';

  @override
  String get projectErrNameControlChars =>
      'Control characters (such as newlines or tabs) cannot be used in the name.';

  @override
  String get projectMenuTooltip => 'Project management menu';

  @override
  String get projectActionRename => 'Rename';

  @override
  String get projectActionUnregister => 'Unregister';

  @override
  String get projectActionDelete => 'Delete (Recoverable)';

  @override
  String get projectRenameTitle => 'Rename Project / Work';

  @override
  String get projectRenameDescription =>
      'Changes the display name of the project and work. Manuscript text, history, references, IDs, and storage folder remain unchanged.';

  @override
  String get projectRenameAction => 'Rename';

  @override
  String projectNoticeRenamed(Object name) {
    return 'Renamed project to \"$name\".';
  }

  @override
  String get projectUnregisterTitle => 'Unregister Project';

  @override
  String projectUnregisterBody(Object name) {
    return 'Unregisters \"$name\" from the project list. Your work data is NOT deleted and can be re-registered later from the \"Unregistered\" list.';
  }

  @override
  String get projectUnregisterAction => 'Unregister';

  @override
  String projectNoticeUnregistered(Object name) {
    return 'Unregistered \"$name\" from the list (work data is preserved).';
  }

  @override
  String projectUnregisteredListButton(Object count) {
    return 'Unregistered ($count)';
  }

  @override
  String get projectUnregisteredListTitle => 'Unregistered Projects';

  @override
  String get projectUnregisteredListEmpty => 'No unregistered projects.';

  @override
  String get projectReregisterAction => 'Re-register';

  @override
  String projectNoticeReregistered(Object name) {
    return 'Re-registered \"$name\".';
  }

  @override
  String get projectDeleteTitle => 'Delete Project (Recoverable)';

  @override
  String projectDeleteBody(Object name) {
    return 'Moves \"$name\" to the Deleted list. It will be hidden from the main list, while the database, manuscript, and history remain safely preserved and can be restored anytime (unlike Unregister, it is marked as deleted).';
  }

  @override
  String projectDeleteDraftWarning(Object count) {
    return 'Warning: This project has $count uncommitted draft(s). Drafts are preserved after deletion, but consider saving them first.';
  }

  @override
  String get projectDeleteAction => 'Delete';

  @override
  String projectNoticeDeleted(Object name) {
    return 'Deleted \"$name\" (recoverable from the Deleted list).';
  }

  @override
  String projectTrashListButton(Object count) {
    return 'Deleted ($count)';
  }

  @override
  String get projectTrashListTitle => 'Deleted Projects (Recoverable)';

  @override
  String get projectTrashListNote =>
      'To prevent accidental manuscript loss, deleted projects are never permanently erased automatically. Use \"Restore\" to bring a project back intact.';

  @override
  String get projectTrashListEmpty => 'No deleted projects.';

  @override
  String get projectRestoreAction => 'Restore';

  @override
  String projectNoticeRestored(Object name) {
    return 'Restored \"$name\".';
  }

  @override
  String get csSummaryDraftingNotApplicable => 'Drafting (cannot apply)';

  @override
  String get csSummaryDigestMismatch => 'Digest mismatch (blocked)';

  @override
  String get csSummaryHasConflict => 'Conflict detected (review needed)';

  @override
  String get csSummaryNoProposals => 'No proposals';

  @override
  String get csSummaryPending => 'Pending';

  @override
  String csSummaryInProgress(Object confirmed, Object total) {
    return 'In progress ($confirmed/$total confirmed)';
  }

  @override
  String get refImpactPreexistingRangeLost =>
      'Already in \"Range Lost\" state before apply.';

  @override
  String get refImpactPreexistingNeedsReview =>
      'Already in \"Needs Review\" state before apply.';

  @override
  String get refImpactFullyCovered =>
      'Fully covered by selected changes; reference range will be lost (no automatic reconnection).';

  @override
  String get refImpactOverlapped =>
      'Overlaps with selected changes and will be marked \"Needs Review\" (no automatic reconnection).';

  @override
  String get refImpactBoundaryInvalid =>
      'Marked \"Needs Review\" because the tracked grapheme boundary or quoted text no longer matches.';

  @override
  String get refImpactMaintainedNoShift => 'Maintained at the same position.';

  @override
  String refImpactMaintainedShifted(Object shift) {
    return 'Maintained with position shifted by $shift UTF-16 code unit(s).';
  }

  @override
  String get reviewNoticeDrafting =>
      'This change set is still drafting and cannot be applied.';

  @override
  String get reviewNoticeDigestInvalid =>
      'The submitted change set digest or body blob is corrupted or tampered with.';

  @override
  String reviewNoticeHistoryInconsistent(Object detail) {
    return 'Inconsistency detected in author decision history: $detail';
  }

  @override
  String get reviewNoticeProposedBlobMismatch =>
      'Proposed body blob SHA-256 does not match.';

  @override
  String get reviewNoticeBaseBlobMismatch =>
      'Base body blob SHA-256 does not match.';

  @override
  String reviewNoticeTicketAdvanced(Object baseTicket, Object liveTicket) {
    return 'Project generation advanced after submission (base ticket=$baseTicket / current ticket=$liveTicket). Please verify the target document matches.';
  }

  @override
  String reviewNoticeParentFolderInvalid(Object detail) {
    return 'Target parent folder is invalid: $detail';
  }

  @override
  String get reviewNoticeCreateAlreadyRegistered =>
      'This new document proposal has already been registered.';

  @override
  String get reviewNoticeDraftBaseBlocked =>
      'Draft-based proposals cannot be auto-applied. Commit the manuscript first and re-propose.';

  @override
  String reviewNoticeDbDraftExists(Object count) {
    return 'Target document has $count uncommitted draft(s) in the database. Save or resolve drafts first.';
  }

  @override
  String get reviewNoticeNullMismatch =>
      'Target document NULL body state does not match the proposal base.';

  @override
  String get reviewNoticeBodyChanged =>
      'Target document body has changed since the proposal base (automatic overwrite is disabled).';

  @override
  String reviewNoticeRevisionMismatch(Object baseRev, Object currentRev) {
    return 'Target document revision (rev $currentRev) differs from proposal base (rev $baseRev).';
  }

  @override
  String reviewNoticeRefWarnings(Object count) {
    return '$count link(s)/anchor(s) will become \"Needs Review\" or \"Range Lost\" (no automatic reconnection).';
  }

  @override
  String reviewNoticeNotationImpact(Object invalidCount, Object lostCount) {
    return 'Impact on ruby/emphasis notation detected ($invalidCount syntax warning(s), $lostCount valid notation(s) lost).';
  }

  @override
  String reviewNoticeCapacityExceed(Object mib) {
    return 'Database size ($mib MiB) is expected to reach or exceed the 64 MiB work ZIP export limit. You can continue, but ZIP export may become unavailable.';
  }

  @override
  String reviewNoticeCapacityWarn(Object mib) {
    return 'Database size ($mib MiB) is approaching the 64 MiB work ZIP export limit.';
  }

  @override
  String get reviewNoticeWorkMissing => 'Target work does not exist.';

  @override
  String get reviewNoticeWorkTrashed =>
      'Target work is in the trash and cannot be modified.';

  @override
  String get reviewNoticeFolderMissing => 'Target folder does not exist.';

  @override
  String get reviewNoticeDocMissing => 'Target document does not exist.';

  @override
  String get reviewNoticeNodeWorkKindMismatch =>
      'Target node work or kind does not match.';

  @override
  String get reviewNoticeFolderTrashed => 'Target folder is in the trash.';

  @override
  String get reviewNoticeDocTrashed => 'Target document is in the trash.';

  @override
  String get reviewNoticeFolderCycle =>
      'A cycle was detected in folder hierarchy.';

  @override
  String get reviewNoticeAncestorInvalid =>
      'Ancestor folder integrity is invalid.';

  @override
  String get reviewNoticeAncestorTrashed =>
      'A parent or ancestor folder is in the trash.';

  @override
  String get reviewNoticeReuseDeletedMismatch =>
      'Previously created document is not in expected trashed state (deleted=1).';

  @override
  String get reviewNoticeReuseWorkKindMismatch =>
      'Previously created document work or kind does not match the proposal.';

  @override
  String get reviewNoticeReuseParentChanged =>
      'Previously created document was moved to a different folder and cannot be reapplied.';

  @override
  String get reviewNoticeReuseTitleChanged =>
      'Previously created document title was modified and cannot be reapplied.';

  @override
  String get reviewNoticeReuseBodyChanged =>
      'Previously created document body was edited; reapply stopped for safety.';

  @override
  String get reviewNoticeReuseDraftExists =>
      'Previously created document has uncommitted drafts and cannot be reapplied.';

  @override
  String reviewNoticePositionOutOfRange(Object maxCount, Object position) {
    return 'Specified position ($position) is out of range for current folder item count (0–$maxCount); stopped without silently appending.';
  }

  @override
  String get reviewNoticeGuiComposing =>
      'IME composition is in progress. Please commit text input before continuing.';

  @override
  String get reviewNoticeGuiSaving =>
      'Save is currently in progress. Please wait for it to finish and retry.';

  @override
  String get reviewNoticeGuiSaveFailed =>
      'Target document has a save error. Resolve the error before continuing.';

  @override
  String get reviewNoticeGuiRecoveredDraft =>
      'Target document has an uncommitted recovered draft. Save or discard it first.';

  @override
  String get reviewNoticeGuiDirty =>
      'Target document has unsaved edits. Keep your current edits or save before re-reviewing.';

  @override
  String reviewNoticeGuiRevMismatch(Object dbRev, Object editorRev) {
    return 'Editor base revision (rev $editorRev) does not match latest DB revision (rev $dbRev).';
  }

  @override
  String get reviewNoticeGuiBodyMismatch =>
      'Editor text does not match the committed database text.';

  @override
  String get reviewNoticeGuiRefsMismatch =>
      'Editor references/anchors do not match the committed database state.';

  @override
  String reviewNoticeDiffTokensExceeded(Object limit) {
    return 'Changed lines exceeded the safe partial-apply limit ($limit tokens). Use Apply All or manual editing.';
  }

  @override
  String reviewNoticeDiffStepsExceeded(Object limit) {
    return 'Diff search exceeded the safe limit ($limit steps). Use Apply All or manual editing.';
  }

  @override
  String get replaceBlockedEmptySearch => 'Please enter search text.';

  @override
  String get replaceBlockedSameText =>
      'Search text and replacement text are identical.';

  @override
  String get replaceBlockedInvalidUnicode =>
      'Search or replacement text contains invalid Unicode boundaries.';

  @override
  String replaceBlockedMidGrapheme(Object name) {
    return '\"$name\" contains a match splitting a character boundary.';
  }

  @override
  String replaceBlockedHasDraft(Object name) {
    return '\"$name\" has an unsaved draft. Save or resolve conflicts first.';
  }

  @override
  String replaceBlockedLinkOverlap(Object name) {
    return '\"$name\" has a match overlapping a link or anchor. Please check the range.';
  }

  @override
  String replaceBlockedLinkBoundary(Object name) {
    return 'Could not preserve link or anchor boundaries in \"$name\".';
  }

  @override
  String get replaceBlockedDocChanged =>
      'Documents or revisions changed after preview. Please preview again.';

  @override
  String get replaceBlockedHistoryChanged =>
      'The document or its current revision has changed. Please reopen history.';

  @override
  String get defaultExportDbFilename => 'sousakutsukue.db';

  @override
  String get defaultRescueTxtFilename => 'unsaved-manuscript.txt';

  @override
  String historyDiagEventScopeMismatch(Object eventId) {
    return 'Event $eventId does not match the parent change set or proposal ID.';
  }

  @override
  String historyDiagEventTargetMissing(Object eventId, Object targetEventId) {
    return 'Event $eventId references missing or later event $targetEventId.';
  }

  @override
  String historyDiagConflictOutcomeInvalid(Object eventId) {
    return 'conflict_blocked event $eventId has an invalid outcome.';
  }

  @override
  String historyDiagInvalidTransition(
    Object eventId,
    Object operation,
    Object state,
  ) {
    return 'Event $eventId ($operation) transitioned from an invalid state $state.';
  }

  @override
  String historyDiagUndoMismatch(Object eventId) {
    return 'Event $eventId (undo) has an inconsistent state or target event.';
  }

  @override
  String historyDiagRedoMismatch(Object eventId) {
    return 'Event $eventId (redo) has an inconsistent state or target event.';
  }

  @override
  String historyDiagConfirmTargetMismatch(Object eventId) {
    return 'Event $eventId (confirm) target event does not match the latest effective event.';
  }

  @override
  String historyDiagUnconfirmTargetMismatch(Object eventId) {
    return 'Event $eventId (unconfirm) target event does not match the latest effective event.';
  }

  @override
  String historyDiagUnknownOperation(Object operation) {
    return 'Unknown operation type: $operation';
  }

  @override
  String historyDiagNonPendingWithoutEvents(Object proposalId) {
    return 'Proposal $proposalId has zero events but a non-pending state row.';
  }

  @override
  String historyDiagProjectionMismatch(Object proposalId) {
    return 'State projection table for proposal $proposalId does not match reconstructed event history.';
  }

  @override
  String get partialApplyErrNoChanges =>
      'No differences between the proposal and the base manuscript.';

  @override
  String get partialApplyErrEmptySelection =>
      'Select at least one change to apply.';

  @override
  String partialApplyErrUnknownHunkId(Object hunkId) {
    return 'Unknown change hunk ID specified: $hunkId';
  }

  @override
  String get partialApplyErrUnsupported =>
      'Partial apply is not supported for this proposal. Use Apply All or manual editing.';

  @override
  String get partialApplyErrInvalidHunkRange =>
      'Selected change ranges overlap or are out of order.';

  @override
  String get partialApplyErrGraphemeBoundary =>
      'Stopped automatic apply because a selected change boundary splits a grapheme cluster.';

  @override
  String get partialApplyErrCrlfFusion =>
      'Stopped automatic apply because a standalone CR and LF would fuse across a partial-apply boundary.';

  @override
  String get partialApplyErrFullApplyMismatch =>
      'Assembled result of selecting all hunks did not match the proposed body; stopped for safety.';

  @override
  String get partialApplyErrResultGraphemeFusion =>
      'Stopped automatic apply because combining marks or graphemes would fuse across a partial-apply splice boundary.';
}
