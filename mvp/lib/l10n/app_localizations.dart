// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ja'),
    Locale('en'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In ja, this message translates to:
  /// **'創作机'**
  String get appTitle;

  /// No description provided for @appEvaluationTitle.
  ///
  /// In ja, this message translates to:
  /// **'創作机 v0.1.3 評価版'**
  String get appEvaluationTitle;

  /// No description provided for @appProjectValidationTitle.
  ///
  /// In ja, this message translates to:
  /// **'創作机 プロジェクト検証'**
  String get appProjectValidationTitle;

  /// No description provided for @commonCancel.
  ///
  /// In ja, this message translates to:
  /// **'取消'**
  String get commonCancel;

  /// No description provided for @commonCancelAction.
  ///
  /// In ja, this message translates to:
  /// **'キャンセル'**
  String get commonCancelAction;

  /// No description provided for @commonClose.
  ///
  /// In ja, this message translates to:
  /// **'閉じる'**
  String get commonClose;

  /// No description provided for @commonConfirm.
  ///
  /// In ja, this message translates to:
  /// **'確定'**
  String get commonConfirm;

  /// No description provided for @commonSave.
  ///
  /// In ja, this message translates to:
  /// **'保存'**
  String get commonSave;

  /// No description provided for @commonDelete.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get commonDelete;

  /// No description provided for @commonRename.
  ///
  /// In ja, this message translates to:
  /// **'名前を変更'**
  String get commonRename;

  /// No description provided for @commonMove.
  ///
  /// In ja, this message translates to:
  /// **'移動'**
  String get commonMove;

  /// No description provided for @commonMoveUp.
  ///
  /// In ja, this message translates to:
  /// **'上へ'**
  String get commonMoveUp;

  /// No description provided for @commonMoveDown.
  ///
  /// In ja, this message translates to:
  /// **'下へ'**
  String get commonMoveDown;

  /// No description provided for @commonBack.
  ///
  /// In ja, this message translates to:
  /// **'戻る'**
  String get commonBack;

  /// No description provided for @commonExecute.
  ///
  /// In ja, this message translates to:
  /// **'実行'**
  String get commonExecute;

  /// No description provided for @commonRetry.
  ///
  /// In ja, this message translates to:
  /// **'再試行'**
  String get commonRetry;

  /// No description provided for @commonName.
  ///
  /// In ja, this message translates to:
  /// **'名前'**
  String get commonName;

  /// No description provided for @commonWork.
  ///
  /// In ja, this message translates to:
  /// **'作品'**
  String get commonWork;

  /// No description provided for @commonDocument.
  ///
  /// In ja, this message translates to:
  /// **'文書'**
  String get commonDocument;

  /// No description provided for @commonFolder.
  ///
  /// In ja, this message translates to:
  /// **'フォルダ'**
  String get commonFolder;

  /// No description provided for @commonWorkRoot.
  ///
  /// In ja, this message translates to:
  /// **'作品の直下'**
  String get commonWorkRoot;

  /// No description provided for @commonWorkRootShort.
  ///
  /// In ja, this message translates to:
  /// **'作品直下'**
  String get commonWorkRootShort;

  /// No description provided for @commonTrash.
  ///
  /// In ja, this message translates to:
  /// **'ごみ箱'**
  String get commonTrash;

  /// No description provided for @commonMoveToTrash.
  ///
  /// In ja, this message translates to:
  /// **'ごみ箱へ'**
  String get commonMoveToTrash;

  /// No description provided for @commonEdit.
  ///
  /// In ja, this message translates to:
  /// **'編集'**
  String get commonEdit;

  /// No description provided for @commonReference.
  ///
  /// In ja, this message translates to:
  /// **'参照'**
  String get commonReference;

  /// No description provided for @commonProcessing.
  ///
  /// In ja, this message translates to:
  /// **'処理中…'**
  String get commonProcessing;

  /// No description provided for @commonUnknown.
  ///
  /// In ja, this message translates to:
  /// **'不明'**
  String get commonUnknown;

  /// No description provided for @settingsTitle.
  ///
  /// In ja, this message translates to:
  /// **'設定'**
  String get settingsTitle;

  /// No description provided for @appearanceSettingsTitle.
  ///
  /// In ja, this message translates to:
  /// **'外観の設定'**
  String get appearanceSettingsTitle;

  /// No description provided for @appearanceSystem.
  ///
  /// In ja, this message translates to:
  /// **'システム設定に従う'**
  String get appearanceSystem;

  /// No description provided for @appearanceLight.
  ///
  /// In ja, this message translates to:
  /// **'ライト'**
  String get appearanceLight;

  /// No description provided for @appearanceDark.
  ///
  /// In ja, this message translates to:
  /// **'ダーク'**
  String get appearanceDark;

  /// No description provided for @appearanceSaveFailed.
  ///
  /// In ja, this message translates to:
  /// **'外観の設定を保存できませんでした。'**
  String get appearanceSaveFailed;

  /// No description provided for @languageSettingsTitle.
  ///
  /// In ja, this message translates to:
  /// **'表示言語'**
  String get languageSettingsTitle;

  /// No description provided for @languageSystem.
  ///
  /// In ja, this message translates to:
  /// **'OS設定に従う'**
  String get languageSystem;

  /// No description provided for @languageJapanese.
  ///
  /// In ja, this message translates to:
  /// **'日本語'**
  String get languageJapanese;

  /// No description provided for @languageEnglish.
  ///
  /// In ja, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageTraditionalChinese.
  ///
  /// In ja, this message translates to:
  /// **'繁體中文'**
  String get languageTraditionalChinese;

  /// No description provided for @languageSaveFailed.
  ///
  /// In ja, this message translates to:
  /// **'表示言語の設定を保存できませんでした。'**
  String get languageSaveFailed;

  /// No description provided for @settingsMenuTooltip.
  ///
  /// In ja, this message translates to:
  /// **'ファイルと設定'**
  String get settingsMenuTooltip;

  /// No description provided for @settingsLanguageAndAppearance.
  ///
  /// In ja, this message translates to:
  /// **'表示言語と外観'**
  String get settingsLanguageAndAppearance;

  /// No description provided for @libraryOpenFailedWithError.
  ///
  /// In ja, this message translates to:
  /// **'ライブラリを開けませんでした。\n{error}'**
  String libraryOpenFailedWithError(Object error);

  /// No description provided for @libraryOpenFailedTitle.
  ///
  /// In ja, this message translates to:
  /// **'ライブラリを開けませんでした'**
  String get libraryOpenFailedTitle;

  /// No description provided for @libraryOpenFailedHint.
  ///
  /// In ja, this message translates to:
  /// **'元のファイルは保持されます。開くファイルまたは復旧方法を選んでください。'**
  String get libraryOpenFailedHint;

  /// No description provided for @libraryOpenTitle.
  ///
  /// In ja, this message translates to:
  /// **'ライブラリを開く'**
  String get libraryOpenTitle;

  /// No description provided for @libraryReregisterTitle.
  ///
  /// In ja, this message translates to:
  /// **'台帳を再登録しますか？'**
  String get libraryReregisterTitle;

  /// No description provided for @libraryReregisterBody.
  ///
  /// In ja, this message translates to:
  /// **'選択したDB: {name}\n現在の台帳は保持し、別名の台帳に登録します。'**
  String libraryReregisterBody(Object name);

  /// No description provided for @libraryInspectAndReregister.
  ///
  /// In ja, this message translates to:
  /// **'検査して再登録'**
  String get libraryInspectAndReregister;

  /// No description provided for @libraryRestoreFromBackup.
  ///
  /// In ja, this message translates to:
  /// **'SQLiteバックアップから復元'**
  String get libraryRestoreFromBackup;

  /// No description provided for @libraryCreateRecoveryTitle.
  ///
  /// In ja, this message translates to:
  /// **'空の復旧用ライブラリを作成しますか？'**
  String get libraryCreateRecoveryTitle;

  /// No description provided for @libraryCreateRecoveryBody.
  ///
  /// In ja, this message translates to:
  /// **'別名で作成し、選択先を変更します。元のファイルは保持されます。'**
  String get libraryCreateRecoveryBody;

  /// No description provided for @libraryCreateWithNewName.
  ///
  /// In ja, this message translates to:
  /// **'別名で作成'**
  String get libraryCreateWithNewName;

  /// No description provided for @libraryCreateRecoveryButton.
  ///
  /// In ja, this message translates to:
  /// **'空の復旧用ライブラリを作成'**
  String get libraryCreateRecoveryButton;

  /// No description provided for @statusSaved.
  ///
  /// In ja, this message translates to:
  /// **'保存済み'**
  String get statusSaved;

  /// No description provided for @statusSaving.
  ///
  /// In ja, this message translates to:
  /// **'保存中'**
  String get statusSaving;

  /// No description provided for @statusDraftRestoredUnsaved.
  ///
  /// In ja, this message translates to:
  /// **'下書きを復元・未保存'**
  String get statusDraftRestoredUnsaved;

  /// No description provided for @statusDraftConflicted.
  ///
  /// In ja, this message translates to:
  /// **'以前の版の下書き・元原稿との競合あり'**
  String get statusDraftConflicted;

  /// No description provided for @statusAiProposalSynced.
  ///
  /// In ja, this message translates to:
  /// **'AI変更案を同期済み'**
  String get statusAiProposalSynced;

  /// No description provided for @statusSaveFailedKeptDraft.
  ///
  /// In ja, this message translates to:
  /// **'保存失敗・下書き保持: {detail}'**
  String statusSaveFailedKeptDraft(Object detail);

  /// No description provided for @statusSaveConflictKeptDraft.
  ///
  /// In ja, this message translates to:
  /// **'保存競合・下書き保持'**
  String get statusSaveConflictKeptDraft;

  /// No description provided for @statusDraftSavedUnsaved.
  ///
  /// In ja, this message translates to:
  /// **'下書き保存済み・未保存'**
  String get statusDraftSavedUnsaved;

  /// No description provided for @statusDraftWriteFailed.
  ///
  /// In ja, this message translates to:
  /// **'下書き書込み失敗: {detail}'**
  String statusDraftWriteFailed(Object detail);

  /// No description provided for @statusSaveAndDraftFailed.
  ///
  /// In ja, this message translates to:
  /// **'保存失敗: {saveError}／下書き書込み失敗: {draftError}'**
  String statusSaveAndDraftFailed(Object draftError, Object saveError);

  /// No description provided for @statusComposingUnsaved.
  ///
  /// In ja, this message translates to:
  /// **'未保存・変換を確定してから保存してください。'**
  String get statusComposingUnsaved;

  /// No description provided for @deskEditingTitle.
  ///
  /// In ja, this message translates to:
  /// **'編集中：{name}'**
  String deskEditingTitle(Object name);

  /// No description provided for @deskDocumentListTooltip.
  ///
  /// In ja, this message translates to:
  /// **'文書一覧'**
  String get deskDocumentListTooltip;

  /// No description provided for @deskProjectListTooltip.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクト一覧'**
  String get deskProjectListTooltip;

  /// No description provided for @deskTitleSearchTooltip.
  ///
  /// In ja, this message translates to:
  /// **'文書タイトル検索'**
  String get deskTitleSearchTooltip;

  /// No description provided for @deskWorkSearchTooltip.
  ///
  /// In ja, this message translates to:
  /// **'作品全体を検索'**
  String get deskWorkSearchTooltip;

  /// No description provided for @deskDocFindTooltip.
  ///
  /// In ja, this message translates to:
  /// **'文書内検索'**
  String get deskDocFindTooltip;

  /// No description provided for @deskAiProposalsTooltip.
  ///
  /// In ja, this message translates to:
  /// **'AI変更案'**
  String get deskAiProposalsTooltip;

  /// No description provided for @deskReplaceTooltip.
  ///
  /// In ja, this message translates to:
  /// **'文字列を置換'**
  String get deskReplaceTooltip;

  /// No description provided for @deskExpandCollapseTooltip.
  ///
  /// In ja, this message translates to:
  /// **'開閉'**
  String get deskExpandCollapseTooltip;

  /// No description provided for @deskOpenInReference.
  ///
  /// In ja, this message translates to:
  /// **'参照に開く'**
  String get deskOpenInReference;

  /// No description provided for @deskSelectWorkHint.
  ///
  /// In ja, this message translates to:
  /// **'作品を選択'**
  String get deskSelectWorkHint;

  /// No description provided for @deskNewWork.
  ///
  /// In ja, this message translates to:
  /// **'新しい作品'**
  String get deskNewWork;

  /// No description provided for @deskNewFolder.
  ///
  /// In ja, this message translates to:
  /// **'新しいフォルダ'**
  String get deskNewFolder;

  /// No description provided for @deskNewDocument.
  ///
  /// In ja, this message translates to:
  /// **'新しい文書'**
  String get deskNewDocument;

  /// No description provided for @deskWorkActionsTooltip.
  ///
  /// In ja, this message translates to:
  /// **'作品の操作'**
  String get deskWorkActionsTooltip;

  /// No description provided for @deskRenameWork.
  ///
  /// In ja, this message translates to:
  /// **'作品名を変更'**
  String get deskRenameWork;

  /// No description provided for @deskTrashWork.
  ///
  /// In ja, this message translates to:
  /// **'作品をごみ箱へ'**
  String get deskTrashWork;

  /// No description provided for @deskMoveDestination.
  ///
  /// In ja, this message translates to:
  /// **'移動先'**
  String get deskMoveDestination;

  /// No description provided for @deskEmptySelectDocument.
  ///
  /// In ja, this message translates to:
  /// **'執筆する文書を選択'**
  String get deskEmptySelectDocument;

  /// No description provided for @deskEmptyNoWorksInProject.
  ///
  /// In ja, this message translates to:
  /// **'このプロジェクトに表示できる作品はありません'**
  String get deskEmptyNoWorksInProject;

  /// No description provided for @deskEmptyCreateWorkToStart.
  ///
  /// In ja, this message translates to:
  /// **'作品を作成して執筆を始める'**
  String get deskEmptyCreateWorkToStart;

  /// No description provided for @deskCharacterCountSuffix.
  ///
  /// In ja, this message translates to:
  /// **' 字'**
  String get deskCharacterCountSuffix;

  /// No description provided for @deskSplitClose.
  ///
  /// In ja, this message translates to:
  /// **'分割を解除'**
  String get deskSplitClose;

  /// No description provided for @deskSplitOpen.
  ///
  /// In ja, this message translates to:
  /// **'左右分割'**
  String get deskSplitOpen;

  /// No description provided for @deskReturnToEditor.
  ///
  /// In ja, this message translates to:
  /// **'執筆に戻る'**
  String get deskReturnToEditor;

  /// No description provided for @deskShowReference.
  ///
  /// In ja, this message translates to:
  /// **'参照を表示'**
  String get deskShowReference;

  /// No description provided for @deskCloseTab.
  ///
  /// In ja, this message translates to:
  /// **'タブを閉じる'**
  String get deskCloseTab;

  /// No description provided for @deskCloseReferenceTab.
  ///
  /// In ja, this message translates to:
  /// **'参照タブを閉じる'**
  String get deskCloseReferenceTab;

  /// No description provided for @deskReferenceReadOnlyHeader.
  ///
  /// In ja, this message translates to:
  /// **'参照（読み取り専用） · {title}'**
  String deskReferenceReadOnlyHeader(Object title);

  /// No description provided for @deskWriteFromHere.
  ///
  /// In ja, this message translates to:
  /// **'ここから執筆'**
  String get deskWriteFromHere;

  /// No description provided for @deskOpenLink.
  ///
  /// In ja, this message translates to:
  /// **'リンクを開く'**
  String get deskOpenLink;

  /// No description provided for @deskImeReconvert.
  ///
  /// In ja, this message translates to:
  /// **'再変換'**
  String get deskImeReconvert;

  /// No description provided for @menuImportLegacySqlite.
  ///
  /// In ja, this message translates to:
  /// **'旧SQLiteを取り込む'**
  String get menuImportLegacySqlite;

  /// No description provided for @menuExportSqlite.
  ///
  /// In ja, this message translates to:
  /// **'SQLiteを書き出す'**
  String get menuExportSqlite;

  /// No description provided for @menuRestoreExportedSqlite.
  ///
  /// In ja, this message translates to:
  /// **'出力したSQLiteから復元'**
  String get menuRestoreExportedSqlite;

  /// No description provided for @menuSwitchLibrary.
  ///
  /// In ja, this message translates to:
  /// **'ライブラリを切り替える'**
  String get menuSwitchLibrary;

  /// No description provided for @menuEditDefaultCategories.
  ///
  /// In ja, this message translates to:
  /// **'デフォルト分類を編集'**
  String get menuEditDefaultCategories;

  /// No description provided for @menuAddBookmark.
  ///
  /// In ja, this message translates to:
  /// **'しおりを追加'**
  String get menuAddBookmark;

  /// No description provided for @menuBookmarkList.
  ///
  /// In ja, this message translates to:
  /// **'しおり一覧'**
  String get menuBookmarkList;

  /// No description provided for @menuPreviousEditPos.
  ///
  /// In ja, this message translates to:
  /// **'前の編集位置へ戻る'**
  String get menuPreviousEditPos;

  /// No description provided for @menuNextEditPos.
  ///
  /// In ja, this message translates to:
  /// **'次の編集位置へ進む'**
  String get menuNextEditPos;

  /// No description provided for @menuRecentEditPos.
  ///
  /// In ja, this message translates to:
  /// **'最近の編集位置'**
  String get menuRecentEditPos;

  /// No description provided for @menuResumeFromDraft.
  ///
  /// In ja, this message translates to:
  /// **'下書きから再開'**
  String get menuResumeFromDraft;

  /// No description provided for @menuDocumentHistory.
  ///
  /// In ja, this message translates to:
  /// **'本文の履歴'**
  String get menuDocumentHistory;

  /// No description provided for @menuRescueTextToTxt.
  ///
  /// In ja, this message translates to:
  /// **'現在の本文をTXTへ退避'**
  String get menuRescueTextToTxt;

  /// No description provided for @menuCheckSqliteIntegrity.
  ///
  /// In ja, this message translates to:
  /// **'SQLiteの整合性を検査'**
  String get menuCheckSqliteIntegrity;

  /// No description provided for @msgSqliteIntegrityPassed.
  ///
  /// In ja, this message translates to:
  /// **'SQLiteの整合性検査を通過しました。'**
  String get msgSqliteIntegrityPassed;

  /// No description provided for @msgWorkChanged.
  ///
  /// In ja, this message translates to:
  /// **'作業中の作品が変わりました。'**
  String get msgWorkChanged;

  /// No description provided for @msgFinishImeAndSave.
  ///
  /// In ja, this message translates to:
  /// **'日本語変換を確定し、保存が完了してから操作してください。'**
  String get msgFinishImeAndSave;

  /// No description provided for @msgSaveTargetDocFirst.
  ///
  /// In ja, this message translates to:
  /// **'対象の編集中の文書を保存してから操作してください。'**
  String get msgSaveTargetDocFirst;

  /// No description provided for @msgDocRevisionChanged.
  ///
  /// In ja, this message translates to:
  /// **'開いている文書の版が変わりました。文書を開き直してください。'**
  String get msgDocRevisionChanged;

  /// No description provided for @msgReplaceCompleted.
  ///
  /// In ja, this message translates to:
  /// **'{docCount}文書の{matchCount}件を変更しました。'**
  String msgReplaceCompleted(Object docCount, Object matchCount);

  /// No description provided for @msgReplaceSaveFailed.
  ///
  /// In ja, this message translates to:
  /// **'置換を保存できませんでした。対象文書の置換は中止しました。'**
  String get msgReplaceSaveFailed;

  /// No description provided for @msgRevisionRestored.
  ///
  /// In ja, this message translates to:
  /// **'第{revision}版の本文を復元しました。'**
  String msgRevisionRestored(Object revision);

  /// No description provided for @msgHistoryLoadOrRestoreFailed.
  ///
  /// In ja, this message translates to:
  /// **'履歴を読み込めないか、復元を保存できませんでした。'**
  String get msgHistoryLoadOrRestoreFailed;

  /// No description provided for @msgBodyChangedAfterSearch.
  ///
  /// In ja, this message translates to:
  /// **'検索後に本文が変わりました。もう一度検索してください。'**
  String get msgBodyChangedAfterSearch;

  /// No description provided for @msgWaitImeOrSaveBeforeSwitch.
  ///
  /// In ja, this message translates to:
  /// **'日本語変換または保存が完了してから切り替えてください。'**
  String get msgWaitImeOrSaveBeforeSwitch;

  /// No description provided for @msgDraftWriteErrorRescue.
  ///
  /// In ja, this message translates to:
  /// **'下書きを書き込めません。再試行するか、本文を別ファイルへ退避してください。'**
  String get msgDraftWriteErrorRescue;

  /// No description provided for @msgOpenDocInfoWriteFailed.
  ///
  /// In ja, this message translates to:
  /// **'開いている文書の情報を書き込めません。'**
  String get msgOpenDocInfoWriteFailed;

  /// No description provided for @msgFinishImeBeforeSwitch.
  ///
  /// In ja, this message translates to:
  /// **'日本語変換を確定してから切り替えてください。'**
  String get msgFinishImeBeforeSwitch;

  /// No description provided for @msgCheckLinkSourceRange.
  ///
  /// In ja, this message translates to:
  /// **'リンク元の範囲を確認してください。'**
  String get msgCheckLinkSourceRange;

  /// No description provided for @msgTargetProjectUnknown.
  ///
  /// In ja, this message translates to:
  /// **'宛先の所属プロジェクトを確認できません。'**
  String get msgTargetProjectUnknown;

  /// No description provided for @msgTargetProjectUnregistered.
  ///
  /// In ja, this message translates to:
  /// **'宛先のプロジェクトは未登録です。'**
  String get msgTargetProjectUnregistered;

  /// No description provided for @msgSourceProjectUnregistered.
  ///
  /// In ja, this message translates to:
  /// **'参照元のプロジェクトは未登録です。'**
  String get msgSourceProjectUnregistered;

  /// No description provided for @msgDocMissingOrTrashed.
  ///
  /// In ja, this message translates to:
  /// **'文書が見つからないか、ごみ箱にあります。'**
  String get msgDocMissingOrTrashed;

  /// No description provided for @msgBrokenLinkDeleted.
  ///
  /// In ja, this message translates to:
  /// **'リンク切れです。参照先または参照元が削除されています。'**
  String get msgBrokenLinkDeleted;

  /// No description provided for @msgReferencePositionUncertain.
  ///
  /// In ja, this message translates to:
  /// **'参照位置を確定できません。対象文書の参照一覧を確認してください。'**
  String get msgReferencePositionUncertain;

  /// No description provided for @msgCheckPosition.
  ///
  /// In ja, this message translates to:
  /// **'位置を確認してください。'**
  String get msgCheckPosition;

  /// No description provided for @dialogRestoreFromTrash.
  ///
  /// In ja, this message translates to:
  /// **'ごみ箱から復元'**
  String get dialogRestoreFromTrash;

  /// No description provided for @trashWorkPrefix.
  ///
  /// In ja, this message translates to:
  /// **'作品 · {name}'**
  String trashWorkPrefix(Object name);

  /// No description provided for @msgRestoreParentFolderFirst.
  ///
  /// In ja, this message translates to:
  /// **'先に親フォルダを復元してください。'**
  String get msgRestoreParentFolderFirst;

  /// No description provided for @msgRestoreWorkFirst.
  ///
  /// In ja, this message translates to:
  /// **'先に作品をごみ箱から復元してください。'**
  String get msgRestoreWorkFirst;

  /// No description provided for @msgRestoreDocOrParentFirst.
  ///
  /// In ja, this message translates to:
  /// **'先に文書または親フォルダをごみ箱から復元してください。'**
  String get msgRestoreDocOrParentFirst;

  /// No description provided for @dialogImportLegacySummary.
  ///
  /// In ja, this message translates to:
  /// **'{works}作品・{items}文書\n{warnings}'**
  String dialogImportLegacySummary(Object items, Object warnings, Object works);

  /// No description provided for @buttonImportAsCopy.
  ///
  /// In ja, this message translates to:
  /// **'複製として取込'**
  String get buttonImportAsCopy;

  /// No description provided for @buttonImportNormal.
  ///
  /// In ja, this message translates to:
  /// **'通常取込'**
  String get buttonImportNormal;

  /// No description provided for @msgImportResult.
  ///
  /// In ja, this message translates to:
  /// **'取込結果: {count}作品。既存の取込結果はそのまま表示します。'**
  String msgImportResult(Object count);

  /// No description provided for @msgSqliteExportedAndroid.
  ///
  /// In ja, this message translates to:
  /// **'選択した保存先にSQLiteを書き出しました。'**
  String get msgSqliteExportedAndroid;

  /// No description provided for @msgSqliteExtRequired.
  ///
  /// In ja, this message translates to:
  /// **'.db または .db.bak を指定してください。'**
  String get msgSqliteExtRequired;

  /// No description provided for @msgSqliteExportedPath.
  ///
  /// In ja, this message translates to:
  /// **'SQLiteを出力しました。\n{path}'**
  String msgSqliteExportedPath(Object path);

  /// No description provided for @msgTextRescuedPath.
  ///
  /// In ja, this message translates to:
  /// **'本文を退避しました。\n{path}'**
  String msgTextRescuedPath(Object path);

  /// No description provided for @dialogDefaultCategoriesTitle.
  ///
  /// In ja, this message translates to:
  /// **'デフォルト分類'**
  String get dialogDefaultCategoriesTitle;

  /// No description provided for @dialogAddCategory.
  ///
  /// In ja, this message translates to:
  /// **'分類を追加'**
  String get dialogAddCategory;

  /// No description provided for @dialogRenameCategory.
  ///
  /// In ja, this message translates to:
  /// **'分類名を変更'**
  String get dialogRenameCategory;

  /// No description provided for @buttonResetToDefault.
  ///
  /// In ja, this message translates to:
  /// **'標準に戻す'**
  String get buttonResetToDefault;

  /// No description provided for @msgNoEditPosToMove.
  ///
  /// In ja, this message translates to:
  /// **'移動できる編集位置はありません。'**
  String get msgNoEditPosToMove;

  /// No description provided for @msgNoRecentEditPos.
  ///
  /// In ja, this message translates to:
  /// **'最近の編集位置はまだありません。'**
  String get msgNoRecentEditPos;

  /// No description provided for @msgPositionUnknown.
  ///
  /// In ja, this message translates to:
  /// **'位置を確認できません'**
  String get msgPositionUnknown;

  /// No description provided for @msgCannotOpenDocument.
  ///
  /// In ja, this message translates to:
  /// **'この文書は開けません。'**
  String get msgCannotOpenDocument;

  /// No description provided for @msgBodyChangedRecheckBookmark.
  ///
  /// In ja, this message translates to:
  /// **'本文が変わりました。位置を確かめてからしおりを追加してください。'**
  String get msgBodyChangedRecheckBookmark;

  /// No description provided for @msgBookmarkWriteFailed.
  ///
  /// In ja, this message translates to:
  /// **'しおりを書き込めません。'**
  String get msgBookmarkWriteFailed;

  /// No description provided for @dialogRenameBookmark.
  ///
  /// In ja, this message translates to:
  /// **'しおり名を変更'**
  String get dialogRenameBookmark;

  /// No description provided for @bookmarkEmpty.
  ///
  /// In ja, this message translates to:
  /// **'しおりはありません。'**
  String get bookmarkEmpty;

  /// No description provided for @bookmarkStatusCheck.
  ///
  /// In ja, this message translates to:
  /// **'位置を確認してください'**
  String get bookmarkStatusCheck;

  /// No description provided for @bookmarkStatusValid.
  ///
  /// In ja, this message translates to:
  /// **'有効'**
  String get bookmarkStatusValid;

  /// No description provided for @bookmarkStatusVerifyOnJump.
  ///
  /// In ja, this message translates to:
  /// **'移動時に照合'**
  String get bookmarkStatusVerifyOnJump;

  /// No description provided for @bookmarkDeletedDoc.
  ///
  /// In ja, this message translates to:
  /// **'削除済み文書'**
  String get bookmarkDeletedDoc;

  /// No description provided for @bookmarkNoDoc.
  ///
  /// In ja, this message translates to:
  /// **'文書なし'**
  String get bookmarkNoDoc;

  /// No description provided for @bookmarkActionsTooltip.
  ///
  /// In ja, this message translates to:
  /// **'しおり操作 · {name}'**
  String bookmarkActionsTooltip(Object name);

  /// No description provided for @bookmarkOpenInEditor.
  ///
  /// In ja, this message translates to:
  /// **'編集で開く'**
  String get bookmarkOpenInEditor;

  /// No description provided for @bookmarkOpenInReference.
  ///
  /// In ja, this message translates to:
  /// **'参照で開く'**
  String get bookmarkOpenInReference;

  /// No description provided for @bookmarkResetToCurrent.
  ///
  /// In ja, this message translates to:
  /// **'現在位置へ再設定'**
  String get bookmarkResetToCurrent;

  /// No description provided for @bookmarkNameOptional.
  ///
  /// In ja, this message translates to:
  /// **'名前（省略可）'**
  String get bookmarkNameOptional;

  /// No description provided for @lineStatus.
  ///
  /// In ja, this message translates to:
  /// **'現在 {current}行目 / 全{total}行'**
  String lineStatus(Object current, Object total);

  /// No description provided for @previewSingleLine.
  ///
  /// In ja, this message translates to:
  /// **'行 {line}'**
  String previewSingleLine(Object line);

  /// No description provided for @previewLineRange.
  ///
  /// In ja, this message translates to:
  /// **'行 {start}〜{end}'**
  String previewLineRange(Object end, Object start);

  /// No description provided for @previewJumpUnselected.
  ///
  /// In ja, this message translates to:
  /// **'変更 #{number}（未採用・原文保持）· {lineText}'**
  String previewJumpUnselected(Object lineText, Object number);

  /// No description provided for @previewJumpDeletionBoundary.
  ///
  /// In ja, this message translates to:
  /// **'変更 #{number}（削除境界）· {lineText}'**
  String previewJumpDeletionBoundary(Object lineText, Object number);

  /// No description provided for @previewJumpAdopted.
  ///
  /// In ja, this message translates to:
  /// **'変更 #{number}（採用）· {lineText}'**
  String previewJumpAdopted(Object lineText, Object number);

  /// No description provided for @findMatchCountZero.
  ///
  /// In ja, this message translates to:
  /// **'0件'**
  String get findMatchCountZero;

  /// No description provided for @findPrevTooltip.
  ///
  /// In ja, this message translates to:
  /// **'前の一致'**
  String get findPrevTooltip;

  /// No description provided for @findNextTooltip.
  ///
  /// In ja, this message translates to:
  /// **'次の一致'**
  String get findNextTooltip;

  /// No description provided for @findCloseTooltip.
  ///
  /// In ja, this message translates to:
  /// **'検索を閉じる'**
  String get findCloseTooltip;

  /// No description provided for @workFindContinueFailed.
  ///
  /// In ja, this message translates to:
  /// **'検索を続けられませんでした。もう一度検索してください。'**
  String get workFindContinueFailed;

  /// No description provided for @workFindRunTooltip.
  ///
  /// In ja, this message translates to:
  /// **'作品を検索'**
  String get workFindRunTooltip;

  /// No description provided for @workFindCloseTooltip.
  ///
  /// In ja, this message translates to:
  /// **'作品検索を閉じる'**
  String get workFindCloseTooltip;

  /// No description provided for @workFindCancel.
  ///
  /// In ja, this message translates to:
  /// **'検索を中断'**
  String get workFindCancel;

  /// No description provided for @workFindNoMatches.
  ///
  /// In ja, this message translates to:
  /// **'この範囲に一致はありません。'**
  String get workFindNoMatches;

  /// No description provided for @workFindDocHitCount.
  ///
  /// In ja, this message translates to:
  /// **'{title} · 文書内 {count}件'**
  String workFindDocHitCount(Object count, Object title);

  /// No description provided for @workFindLoadMore.
  ///
  /// In ja, this message translates to:
  /// **'次の結果を読み込む'**
  String get workFindLoadMore;

  /// No description provided for @titlePaletteNoMatches.
  ///
  /// In ja, this message translates to:
  /// **'一致する文書はありません。'**
  String get titlePaletteNoMatches;

  /// No description provided for @titlePaletteOpenRefTooltip.
  ///
  /// In ja, this message translates to:
  /// **'参照で開く · {name}'**
  String titlePaletteOpenRefTooltip(Object name);

  /// No description provided for @replaceImeError.
  ///
  /// In ja, this message translates to:
  /// **'検索・置換文字列の日本語変換を確定してください。'**
  String get replaceImeError;

  /// No description provided for @replacePreviewFailed.
  ///
  /// In ja, this message translates to:
  /// **'プレビューを作成できませんでした。'**
  String get replacePreviewFailed;

  /// No description provided for @replaceVerbDelete.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get replaceVerbDelete;

  /// No description provided for @replaceVerbReplace.
  ///
  /// In ja, this message translates to:
  /// **'置換'**
  String get replaceVerbReplace;

  /// No description provided for @replaceConfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'{verb}を実行しますか'**
  String replaceConfirmTitle(Object verb);

  /// No description provided for @replaceConfirmBody.
  ///
  /// In ja, this message translates to:
  /// **'{docCount}文書の{matchCount}件を{verb}します。変更前の本文と内部参照は履歴に残ります。'**
  String replaceConfirmBody(Object docCount, Object matchCount, Object verb);

  /// No description provided for @replaceConfirmNotationWarning.
  ///
  /// In ja, this message translates to:
  /// **'\n記法に要確認箇所があります。プレビューの文字列をそのまま保存します。'**
  String get replaceConfirmNotationWarning;

  /// No description provided for @replaceConfirmExecute.
  ///
  /// In ja, this message translates to:
  /// **'{verb}を実行'**
  String replaceConfirmExecute(Object verb);

  /// No description provided for @replaceDocHitCount.
  ///
  /// In ja, this message translates to:
  /// **'{name} · {count}件'**
  String replaceDocHitCount(Object count, Object name);

  /// No description provided for @replaceBeforePrefix.
  ///
  /// In ja, this message translates to:
  /// **'前  {excerpt}'**
  String replaceBeforePrefix(Object excerpt);

  /// No description provided for @replaceAfterPrefix.
  ///
  /// In ja, this message translates to:
  /// **'後  {excerpt}'**
  String replaceAfterPrefix(Object excerpt);

  /// No description provided for @replaceNotationWarningCount.
  ///
  /// In ja, this message translates to:
  /// **'記法の要確認 {count}件'**
  String replaceNotationWarningCount(Object count);

  /// No description provided for @replaceSearchLabel.
  ///
  /// In ja, this message translates to:
  /// **'検索文字列'**
  String get replaceSearchLabel;

  /// No description provided for @replaceReplacementLabel.
  ///
  /// In ja, this message translates to:
  /// **'置換後の文字列'**
  String get replaceReplacementLabel;

  /// No description provided for @replaceScopeCurrentDoc.
  ///
  /// In ja, this message translates to:
  /// **'現在の文書'**
  String get replaceScopeCurrentDoc;

  /// No description provided for @replaceScopeWholeWork.
  ///
  /// In ja, this message translates to:
  /// **'作品全体'**
  String get replaceScopeWholeWork;

  /// No description provided for @replaceSummaryCounts.
  ///
  /// In ja, this message translates to:
  /// **'{matchCount}件 / {docCount}文書'**
  String replaceSummaryCounts(Object docCount, Object matchCount);

  /// No description provided for @replaceSummaryFirstMatchNote.
  ///
  /// In ja, this message translates to:
  /// **' · 各文書の最初の一致付近'**
  String get replaceSummaryFirstMatchNote;

  /// No description provided for @replacePreviewButton.
  ///
  /// In ja, this message translates to:
  /// **'プレビュー'**
  String get replacePreviewButton;

  /// No description provided for @replaceReviewButton.
  ///
  /// In ja, this message translates to:
  /// **'置換を確認'**
  String get replaceReviewButton;

  /// No description provided for @historyRevisionLabel.
  ///
  /// In ja, this message translates to:
  /// **'第{revision}版'**
  String historyRevisionLabel(Object revision);

  /// No description provided for @historyRevisionCurrentLabel.
  ///
  /// In ja, this message translates to:
  /// **'第{revision}版（現在）'**
  String historyRevisionCurrentLabel(Object revision);

  /// No description provided for @historyRevisionBodyTitle.
  ///
  /// In ja, this message translates to:
  /// **'第{revision}版の本文'**
  String historyRevisionBodyTitle(Object revision);

  /// No description provided for @historyRestoreAsNewRevision.
  ///
  /// In ja, this message translates to:
  /// **'この版を新しい版として復元'**
  String get historyRestoreAsNewRevision;

  /// No description provided for @backlinksHeader.
  ///
  /// In ja, this message translates to:
  /// **'この文書の参照元'**
  String get backlinksHeader;

  /// No description provided for @backlinksEmpty.
  ///
  /// In ja, this message translates to:
  /// **'参照元はありません。'**
  String get backlinksEmpty;

  /// No description provided for @backlinksWholeDocument.
  ///
  /// In ja, this message translates to:
  /// **'文書全体'**
  String get backlinksWholeDocument;

  /// No description provided for @backlinksAnchorLost.
  ///
  /// In ja, this message translates to:
  /// **'アンカー消失'**
  String get backlinksAnchorLost;

  /// No description provided for @backlinksCannotOpenDoc.
  ///
  /// In ja, this message translates to:
  /// **'文書を開けません'**
  String get backlinksCannotOpenDoc;

  /// No description provided for @backlinksCountLabel.
  ///
  /// In ja, this message translates to:
  /// **'参照元 {count}件'**
  String backlinksCountLabel(Object count);

  /// No description provided for @refStatusActive.
  ///
  /// In ja, this message translates to:
  /// **'正常'**
  String get refStatusActive;

  /// No description provided for @refStatusNeedsReview.
  ///
  /// In ja, this message translates to:
  /// **'要確認'**
  String get refStatusNeedsReview;

  /// No description provided for @refStatusRangeLost.
  ///
  /// In ja, this message translates to:
  /// **'参照範囲消失'**
  String get refStatusRangeLost;

  /// No description provided for @refSelectLinkSourceRange.
  ///
  /// In ja, this message translates to:
  /// **'本文のリンク元範囲を選択してください。'**
  String get refSelectLinkSourceRange;

  /// No description provided for @refMenuTooltip.
  ///
  /// In ja, this message translates to:
  /// **'内部リンク・アンカー'**
  String get refMenuTooltip;

  /// No description provided for @refCreateAnchor.
  ///
  /// In ja, this message translates to:
  /// **'アンカーを作成'**
  String get refCreateAnchor;

  /// No description provided for @refAnchorList.
  ///
  /// In ja, this message translates to:
  /// **'アンカー一覧'**
  String get refAnchorList;

  /// No description provided for @refAddInternalLink.
  ///
  /// In ja, this message translates to:
  /// **'内部リンクを追加'**
  String get refAddInternalLink;

  /// No description provided for @refInternalLinkList.
  ///
  /// In ja, this message translates to:
  /// **'内部リンク一覧'**
  String get refInternalLinkList;

  /// No description provided for @refSelectAnchorRange.
  ///
  /// In ja, this message translates to:
  /// **'本文のアンカー範囲を選択してください。'**
  String get refSelectAnchorRange;

  /// No description provided for @refAnchorNameLabel.
  ///
  /// In ja, this message translates to:
  /// **'アンカー名'**
  String get refAnchorNameLabel;

  /// No description provided for @refSelectLinkOrOpenList.
  ///
  /// In ja, this message translates to:
  /// **'本文でリンクの位置を選ぶか、内部リンク一覧から開いてください。'**
  String get refSelectLinkOrOpenList;

  /// No description provided for @refListEmpty.
  ///
  /// In ja, this message translates to:
  /// **'登録がありません。'**
  String get refListEmpty;

  /// No description provided for @refRenameShort.
  ///
  /// In ja, this message translates to:
  /// **'改名'**
  String get refRenameShort;

  /// No description provided for @refChangeTarget.
  ///
  /// In ja, this message translates to:
  /// **'リンク先変更'**
  String get refChangeTarget;

  /// No description provided for @refReassignSelection.
  ///
  /// In ja, this message translates to:
  /// **'選択範囲に再指定'**
  String get refReassignSelection;

  /// No description provided for @refUnlink.
  ///
  /// In ja, this message translates to:
  /// **'解除'**
  String get refUnlink;

  /// No description provided for @refBrokenDocMissing.
  ///
  /// In ja, this message translates to:
  /// **'リンク切れ（文書が見つからないか、ごみ箱にあります）'**
  String get refBrokenDocMissing;

  /// No description provided for @refBrokenAnchorMissing.
  ///
  /// In ja, this message translates to:
  /// **'{label} / リンク切れ（アンカーがありません）'**
  String refBrokenAnchorMissing(Object label);

  /// No description provided for @refTargetDialogTitle.
  ///
  /// In ja, this message translates to:
  /// **'内部リンクの移動先'**
  String get refTargetDialogTitle;

  /// No description provided for @refLinkToWholeDoc.
  ///
  /// In ja, this message translates to:
  /// **'文書全体にリンク'**
  String get refLinkToWholeDoc;

  /// No description provided for @refSelectAnchorHint.
  ///
  /// In ja, this message translates to:
  /// **'アンカーを選択'**
  String get refSelectAnchorHint;

  /// No description provided for @reviewScreenTitle.
  ///
  /// In ja, this message translates to:
  /// **'AI変更案のレビューと適用'**
  String get reviewScreenTitle;

  /// No description provided for @reviewRefreshTooltip.
  ///
  /// In ja, this message translates to:
  /// **'最新状態に更新'**
  String get reviewRefreshTooltip;

  /// No description provided for @reviewEmptyMessage.
  ///
  /// In ja, this message translates to:
  /// **'この作品（またはライブラリ）にはAI変更案がまだ登録されていません。'**
  String get reviewEmptyMessage;

  /// No description provided for @reviewOperationError.
  ///
  /// In ja, this message translates to:
  /// **'操作中にエラーが発生しました: {error}'**
  String reviewOperationError(Object error);

  /// No description provided for @reviewReasonOptional.
  ///
  /// In ja, this message translates to:
  /// **'理由（任意）'**
  String get reviewReasonOptional;

  /// No description provided for @reviewConfirmFullApplyTitle.
  ///
  /// In ja, this message translates to:
  /// **'全文適用の確認'**
  String get reviewConfirmFullApplyTitle;

  /// No description provided for @reviewConfirmPartialApplyTitle.
  ///
  /// In ja, this message translates to:
  /// **'選択部分適用の確認'**
  String get reviewConfirmPartialApplyTitle;

  /// No description provided for @reviewConfirmApplyBody.
  ///
  /// In ja, this message translates to:
  /// **'以下の注意があります。このまま正式原稿へ反映しますか？\n\n{notes}'**
  String reviewConfirmApplyBody(Object notes);

  /// No description provided for @reviewConfirmApplyButton.
  ///
  /// In ja, this message translates to:
  /// **'適用する'**
  String get reviewConfirmApplyButton;

  /// No description provided for @reviewCreateDocSuccess.
  ///
  /// In ja, this message translates to:
  /// **'新規文書「{title}」を正式登録しました。'**
  String reviewCreateDocSuccess(Object title);

  /// No description provided for @reviewFullApplySuccess.
  ///
  /// In ja, this message translates to:
  /// **'「{title}」へ変更案を全文適用しました。'**
  String reviewFullApplySuccess(Object title);

  /// No description provided for @reviewPartialApplySuccess.
  ///
  /// In ja, this message translates to:
  /// **'「{title}」へ選択した {count} 箇所を部分適用しました。'**
  String reviewPartialApplySuccess(Object count, Object title);

  /// No description provided for @reviewBatchApplyTitle.
  ///
  /// In ja, this message translates to:
  /// **'複数文書の一括適用'**
  String get reviewBatchApplyTitle;

  /// No description provided for @reviewBatchApplyBody.
  ///
  /// In ja, this message translates to:
  /// **'未適用の {count} 件の提案を単一トランザクションで一括適用します。途中で1件でも競合・失敗した場合は全件ロールバックされます。実行しますか？'**
  String reviewBatchApplyBody(Object count);

  /// No description provided for @reviewBatchApplyConfirm.
  ///
  /// In ja, this message translates to:
  /// **'一括適用する'**
  String get reviewBatchApplyConfirm;

  /// No description provided for @reviewBatchApplySuccess.
  ///
  /// In ja, this message translates to:
  /// **'{count} 件の提案を一括適用しました。'**
  String reviewBatchApplySuccess(Object count);

  /// No description provided for @reviewRejectTitle.
  ///
  /// In ja, this message translates to:
  /// **'変更案を不採用にする'**
  String get reviewRejectTitle;

  /// No description provided for @reviewRejectHint.
  ///
  /// In ja, this message translates to:
  /// **'例：文体が作品と合わないため不採用'**
  String get reviewRejectHint;

  /// No description provided for @reviewRejectSuccess.
  ///
  /// In ja, this message translates to:
  /// **'「{title}」の変更案を不採用として記録しました（提案履歴は保持されます）。'**
  String reviewRejectSuccess(Object title);

  /// No description provided for @reviewUndoSuccess.
  ///
  /// In ja, this message translates to:
  /// **'「{title}」の適用を取り消しました（Undo）。'**
  String reviewUndoSuccess(Object title);

  /// No description provided for @reviewRedoSuccess.
  ///
  /// In ja, this message translates to:
  /// **'「{title}」の取消を再適用しました（Redo）。'**
  String reviewRedoSuccess(Object title);

  /// No description provided for @reviewConfirmDecisionSuccess.
  ///
  /// In ja, this message translates to:
  /// **'「{title}」の作者判断を確定しました（過去履歴は保持されます）。'**
  String reviewConfirmDecisionSuccess(Object title);

  /// No description provided for @reviewUnconfirmTitle.
  ///
  /// In ja, this message translates to:
  /// **'確定の取消'**
  String get reviewUnconfirmTitle;

  /// No description provided for @reviewUnconfirmBody.
  ///
  /// In ja, this message translates to:
  /// **'過去の確定イベントは削除せず、新しく「確定取消」イベントを追記して未確定状態へ戻します。続行しますか？'**
  String get reviewUnconfirmBody;

  /// No description provided for @reviewUnconfirmConfirm.
  ///
  /// In ja, this message translates to:
  /// **'確定を取り消す'**
  String get reviewUnconfirmConfirm;

  /// No description provided for @reviewUnconfirmSuccess.
  ///
  /// In ja, this message translates to:
  /// **'確定を取り消して未確定状態へ戻しました（履歴追記済み）。'**
  String get reviewUnconfirmSuccess;

  /// No description provided for @reviewChangeSetListHeader.
  ///
  /// In ja, this message translates to:
  /// **'AI変更セット一覧（{count}件）'**
  String reviewChangeSetListHeader(Object count);

  /// No description provided for @reviewChangeSetDrafting.
  ///
  /// In ja, this message translates to:
  /// **'作業中'**
  String get reviewChangeSetDrafting;

  /// No description provided for @reviewChangeSetMeta.
  ///
  /// In ja, this message translates to:
  /// **'編集{editCount} / 新規{createCount} · {summary}'**
  String reviewChangeSetMeta(
    Object createCount,
    Object editCount,
    Object summary,
  );

  /// No description provided for @reviewSubmittedAt.
  ///
  /// In ja, this message translates to:
  /// **'\n提出: {time}'**
  String reviewSubmittedAt(Object time);

  /// No description provided for @reviewLastActionAt.
  ///
  /// In ja, this message translates to:
  /// **' / 最終: {time}'**
  String reviewLastActionAt(Object time);

  /// No description provided for @reviewProposalListHeader.
  ///
  /// In ja, this message translates to:
  /// **'提案文書一覧（{count}件）'**
  String reviewProposalListHeader(Object count);

  /// No description provided for @reviewBatchApplyButton.
  ///
  /// In ja, this message translates to:
  /// **'一括適用({count})'**
  String reviewBatchApplyButton(Object count);

  /// No description provided for @reviewKindCreateDoc.
  ///
  /// In ja, this message translates to:
  /// **'新規作成案'**
  String get reviewKindCreateDoc;

  /// No description provided for @reviewKindEditDoc.
  ///
  /// In ja, this message translates to:
  /// **'本文修正案'**
  String get reviewKindEditDoc;

  /// No description provided for @reviewConflictTag.
  ///
  /// In ja, this message translates to:
  /// **'（競合停止）'**
  String get reviewConflictTag;

  /// No description provided for @reviewSelectProposalPrompt.
  ///
  /// In ja, this message translates to:
  /// **'左の一覧から変更案を選択してください。'**
  String get reviewSelectProposalPrompt;

  /// No description provided for @reviewRationale.
  ///
  /// In ja, this message translates to:
  /// **'変更理由: {rationale}'**
  String reviewRationale(Object rationale);

  /// No description provided for @reviewPlacement.
  ///
  /// In ja, this message translates to:
  /// **'配置先: {folder}（位置: {position}）'**
  String reviewPlacement(Object folder, Object position);

  /// No description provided for @reviewPositionTail.
  ///
  /// In ja, this message translates to:
  /// **'末尾'**
  String get reviewPositionTail;

  /// No description provided for @reviewRevisionCompare.
  ///
  /// In ja, this message translates to:
  /// **'基準版: rev {baseRev} / 現在DB: rev {currentRev}'**
  String reviewRevisionCompare(Object baseRev, Object currentRev);

  /// No description provided for @reviewBaseSha.
  ///
  /// In ja, this message translates to:
  /// **'基準SHA: {sha}'**
  String reviewBaseSha(Object sha);

  /// No description provided for @reviewProposedSha.
  ///
  /// In ja, this message translates to:
  /// **'提案SHA: {sha}'**
  String reviewProposedSha(Object sha);

  /// No description provided for @reviewConflictBanner.
  ///
  /// In ja, this message translates to:
  /// **'競合により適用を停止しています:\n{messages}'**
  String reviewConflictBanner(Object messages);

  /// No description provided for @reviewTabDiff.
  ///
  /// In ja, this message translates to:
  /// **'差分と部分採用'**
  String get reviewTabDiff;

  /// No description provided for @reviewTabPreview.
  ///
  /// In ja, this message translates to:
  /// **'完成本文プレビュー・影響'**
  String get reviewTabPreview;

  /// No description provided for @reviewTabHistory.
  ///
  /// In ja, this message translates to:
  /// **'作者判断履歴'**
  String get reviewTabHistory;

  /// No description provided for @reviewApplyAllButton.
  ///
  /// In ja, this message translates to:
  /// **'全文適用'**
  String get reviewApplyAllButton;

  /// No description provided for @reviewApplySelectedButton.
  ///
  /// In ja, this message translates to:
  /// **'選択部分を適用 ({selected}/{total})'**
  String reviewApplySelectedButton(Object selected, Object total);

  /// No description provided for @reviewRegisterNewDocButton.
  ///
  /// In ja, this message translates to:
  /// **'新規文書を正式登録'**
  String get reviewRegisterNewDocButton;

  /// No description provided for @reviewRejectButton.
  ///
  /// In ja, this message translates to:
  /// **'不採用'**
  String get reviewRejectButton;

  /// No description provided for @reviewUndoButton.
  ///
  /// In ja, this message translates to:
  /// **'適用を取消 (Undo)'**
  String get reviewUndoButton;

  /// No description provided for @reviewRedoButton.
  ///
  /// In ja, this message translates to:
  /// **'再適用 (Redo)'**
  String get reviewRedoButton;

  /// No description provided for @reviewConfirmButton.
  ///
  /// In ja, this message translates to:
  /// **'判断を確定'**
  String get reviewConfirmButton;

  /// No description provided for @reviewUnconfirmButton.
  ///
  /// In ja, this message translates to:
  /// **'確定を取消'**
  String get reviewUnconfirmButton;

  /// No description provided for @reviewNewDocTitle.
  ///
  /// In ja, this message translates to:
  /// **'新規文書タイトル: {title}'**
  String reviewNewDocTitle(Object title);

  /// No description provided for @reviewNoDiff.
  ///
  /// In ja, this message translates to:
  /// **'基準本文と提案本文に差分はありません。'**
  String get reviewNoDiff;

  /// No description provided for @reviewSelectAllHunks.
  ///
  /// In ja, this message translates to:
  /// **'全変更を選択'**
  String get reviewSelectAllHunks;

  /// No description provided for @reviewClearAllHunks.
  ///
  /// In ja, this message translates to:
  /// **'全選択を解除'**
  String get reviewClearAllHunks;

  /// No description provided for @reviewSelectionSummary.
  ///
  /// In ja, this message translates to:
  /// **'選択中: {selected} / {total} 箇所（未選択 {unselected} 箇所は原文保持）'**
  String reviewSelectionSummary(
    Object selected,
    Object total,
    Object unselected,
  );

  /// No description provided for @reviewHunkKindInsert.
  ///
  /// In ja, this message translates to:
  /// **'追加'**
  String get reviewHunkKindInsert;

  /// No description provided for @reviewHunkKindDelete.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get reviewHunkKindDelete;

  /// No description provided for @reviewHunkKindReplace.
  ///
  /// In ja, this message translates to:
  /// **'変更'**
  String get reviewHunkKindReplace;

  /// No description provided for @reviewHunkHeader.
  ///
  /// In ja, this message translates to:
  /// **'変更 #{number}（{kind} · 行 {start}〜{end}）'**
  String reviewHunkHeader(Object end, Object kind, Object number, Object start);

  /// No description provided for @reviewSelectRangeToHere.
  ///
  /// In ja, this message translates to:
  /// **'ここまで連続選択'**
  String get reviewSelectRangeToHere;

  /// No description provided for @reviewJumpToPreview.
  ///
  /// In ja, this message translates to:
  /// **'完成本文で確認'**
  String get reviewJumpToPreview;

  /// No description provided for @reviewChipAdopted.
  ///
  /// In ja, this message translates to:
  /// **'採用'**
  String get reviewChipAdopted;

  /// No description provided for @reviewChipKeepOriginal.
  ///
  /// In ja, this message translates to:
  /// **'不採用（原文保持）'**
  String get reviewChipKeepOriginal;

  /// No description provided for @reviewInlineDiffPrefix.
  ///
  /// In ja, this message translates to:
  /// **'行内差分: '**
  String get reviewInlineDiffPrefix;

  /// No description provided for @reviewSelectAtLeastOne.
  ///
  /// In ja, this message translates to:
  /// **'適用する変更箇所を1件以上選択すると完成本文をプレビューできます。'**
  String get reviewSelectAtLeastOne;

  /// No description provided for @reviewAllUnselectedNotice.
  ///
  /// In ja, this message translates to:
  /// **'現在すべての変更が未選択です（原文保持のプレビューを表示中 · 適用するには1件以上選択してください）'**
  String get reviewAllUnselectedNotice;

  /// No description provided for @reviewPreviewSummary.
  ///
  /// In ja, this message translates to:
  /// **'採用: {selected} 箇所 / 未採用: {unselected} 箇所 / 結果SHA: {sha}'**
  String reviewPreviewSummary(Object selected, Object sha, Object unselected);

  /// No description provided for @reviewRefImpactsHeader.
  ///
  /// In ja, this message translates to:
  /// **'アンカー・内部リンクへの影響（{count}件）'**
  String reviewRefImpactsHeader(Object count);

  /// No description provided for @reviewRefImpactTitle.
  ///
  /// In ja, this message translates to:
  /// **'{kind}: {name}'**
  String reviewRefImpactTitle(Object kind, Object name);

  /// No description provided for @reviewResultBodyHeader.
  ///
  /// In ja, this message translates to:
  /// **'適用後の完成本文'**
  String get reviewResultBodyHeader;

  /// No description provided for @reviewHistoryEmpty.
  ///
  /// In ja, this message translates to:
  /// **'この提案に対する作者判断履歴はまだありません。'**
  String get reviewHistoryEmpty;

  /// No description provided for @reviewHistoryTime.
  ///
  /// In ja, this message translates to:
  /// **'日時: {time}'**
  String reviewHistoryTime(Object time);

  /// No description provided for @reviewHistoryConflictCode.
  ///
  /// In ja, this message translates to:
  /// **'\n競合コード: {code}'**
  String reviewHistoryConflictCode(Object code);

  /// No description provided for @reviewHistoryMemo.
  ///
  /// In ja, this message translates to:
  /// **'\nメモ: {memo}'**
  String reviewHistoryMemo(Object memo);

  /// No description provided for @proposalStatePending.
  ///
  /// In ja, this message translates to:
  /// **'未判断'**
  String get proposalStatePending;

  /// No description provided for @proposalStateAppliedUnconfirmed.
  ///
  /// In ja, this message translates to:
  /// **'適用済み・未確定'**
  String get proposalStateAppliedUnconfirmed;

  /// No description provided for @proposalStateUndoneUnconfirmed.
  ///
  /// In ja, this message translates to:
  /// **'取消済み・未確定'**
  String get proposalStateUndoneUnconfirmed;

  /// No description provided for @proposalStateRejectedUnconfirmed.
  ///
  /// In ja, this message translates to:
  /// **'不採用・未確定'**
  String get proposalStateRejectedUnconfirmed;

  /// No description provided for @proposalStateAppliedConfirmed.
  ///
  /// In ja, this message translates to:
  /// **'適用済み・確定'**
  String get proposalStateAppliedConfirmed;

  /// No description provided for @proposalStateRejectedConfirmed.
  ///
  /// In ja, this message translates to:
  /// **'不採用・確定'**
  String get proposalStateRejectedConfirmed;

  /// No description provided for @opApply.
  ///
  /// In ja, this message translates to:
  /// **'全文適用'**
  String get opApply;

  /// No description provided for @opPartialApply.
  ///
  /// In ja, this message translates to:
  /// **'部分適用'**
  String get opPartialApply;

  /// No description provided for @opReject.
  ///
  /// In ja, this message translates to:
  /// **'不採用'**
  String get opReject;

  /// No description provided for @opUndo.
  ///
  /// In ja, this message translates to:
  /// **'適用取消 (Undo)'**
  String get opUndo;

  /// No description provided for @opRedo.
  ///
  /// In ja, this message translates to:
  /// **'再適用 (Redo)'**
  String get opRedo;

  /// No description provided for @opConfirm.
  ///
  /// In ja, this message translates to:
  /// **'判断確定 (Confirm)'**
  String get opConfirm;

  /// No description provided for @opUnconfirm.
  ///
  /// In ja, this message translates to:
  /// **'確定取消 (Unconfirm)'**
  String get opUnconfirm;

  /// No description provided for @opConflictBlocked.
  ///
  /// In ja, this message translates to:
  /// **'競合により停止'**
  String get opConflictBlocked;

  /// No description provided for @csSummaryDrafting.
  ///
  /// In ja, this message translates to:
  /// **'AI作業中'**
  String get csSummaryDrafting;

  /// No description provided for @csSummaryAllConfirmed.
  ///
  /// In ja, this message translates to:
  /// **'全件確定済み'**
  String get csSummaryAllConfirmed;

  /// No description provided for @csSummaryPendingCount.
  ///
  /// In ja, this message translates to:
  /// **'未判断{count}件'**
  String csSummaryPendingCount(Object count);

  /// No description provided for @csSummaryUnconfirmed.
  ///
  /// In ja, this message translates to:
  /// **'未確定あり'**
  String get csSummaryUnconfirmed;

  /// No description provided for @evalUnsupportedPlatform.
  ///
  /// In ja, this message translates to:
  /// **'この評価版はWindowsとAndroidに対応しています。'**
  String get evalUnsupportedPlatform;

  /// No description provided for @evalWindowsDataDirError.
  ///
  /// In ja, this message translates to:
  /// **'Windowsのローカルデータ領域を確認できません。'**
  String get evalWindowsDataDirError;

  /// No description provided for @evalLaunchFailed.
  ///
  /// In ja, this message translates to:
  /// **'評価版を起動できませんでした。\n{error}'**
  String evalLaunchFailed(Object error);

  /// No description provided for @projectFileTypeZip.
  ///
  /// In ja, this message translates to:
  /// **'作品ZIP'**
  String get projectFileTypeZip;

  /// No description provided for @projectFileTypeLegacySqlite.
  ///
  /// In ja, this message translates to:
  /// **'旧SQLite'**
  String get projectFileTypeLegacySqlite;

  /// No description provided for @projectErrConflictSameId.
  ///
  /// In ja, this message translates to:
  /// **'同じIDの作品が異なる内容で登録されています。既存作品は変更していません。'**
  String get projectErrConflictSameId;

  /// No description provided for @projectErrOutputExists.
  ///
  /// In ja, this message translates to:
  /// **'同名の出力先が既にあります。'**
  String get projectErrOutputExists;

  /// No description provided for @projectErrProcessFile.
  ///
  /// In ja, this message translates to:
  /// **'選んだファイルを処理できませんでした。対応する形式と空き容量を確認し、選び直してください。\n（{code}）'**
  String projectErrProcessFile(Object code);

  /// No description provided for @projectErrFileAccess.
  ///
  /// In ja, this message translates to:
  /// **'ファイルにアクセスできませんでした。保存先またはアクセス権を確認してください。\n{message}'**
  String projectErrFileAccess(Object message);

  /// No description provided for @projectErrSelectZip.
  ///
  /// In ja, this message translates to:
  /// **'創作机の作品ZIPを選んでください。'**
  String get projectErrSelectZip;

  /// No description provided for @projectErrSelectLegacySqlite.
  ///
  /// In ja, this message translates to:
  /// **'旧ライブラリのSQLiteファイルを選んでください。'**
  String get projectErrSelectLegacySqlite;

  /// No description provided for @projectNoticeZipImported.
  ///
  /// In ja, this message translates to:
  /// **'作品ZIPを登録しました。'**
  String get projectNoticeZipImported;

  /// No description provided for @projectNoticeZipAlreadyRegistered.
  ///
  /// In ja, this message translates to:
  /// **'同じ内容の作品が登録済みです。'**
  String get projectNoticeZipAlreadyRegistered;

  /// No description provided for @projectNoticeAllWorksMigrated.
  ///
  /// In ja, this message translates to:
  /// **'全作品を照合し、編集用に登録しました。旧DBは保全されています。'**
  String get projectNoticeAllWorksMigrated;

  /// No description provided for @projectInspectLegacyTitle.
  ///
  /// In ja, this message translates to:
  /// **'旧DBの内容を確認'**
  String get projectInspectLegacyTitle;

  /// No description provided for @projectInspectLegacyBody.
  ///
  /// In ja, this message translates to:
  /// **'選んだ旧SQLiteの一時コピーを開きます。一時コピーでの編集は破棄されます。新方式で追加した編集は旧DBに反映されません。'**
  String get projectInspectLegacyBody;

  /// No description provided for @projectSelectLegacySqliteButton.
  ///
  /// In ja, this message translates to:
  /// **'旧SQLiteを選ぶ'**
  String get projectSelectLegacySqliteButton;

  /// No description provided for @projectErrMustBeLegacySqlite.
  ///
  /// In ja, this message translates to:
  /// **'旧SQLiteを選んでください。'**
  String get projectErrMustBeLegacySqlite;

  /// No description provided for @projectListTitle.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクト一覧'**
  String get projectListTitle;

  /// No description provided for @projectEvalSampleHint.
  ///
  /// In ja, this message translates to:
  /// **'評価用サンプルまたはコピーを使ってください。作品ZIPは無圧縮で最大64 MiBです。'**
  String get projectEvalSampleHint;

  /// No description provided for @projectMigrateFromLegacy.
  ///
  /// In ja, this message translates to:
  /// **'旧SQLiteから移行'**
  String get projectMigrateFromLegacy;

  /// No description provided for @projectImportZip.
  ///
  /// In ja, this message translates to:
  /// **'作品ZIPを取り込む'**
  String get projectImportZip;

  /// No description provided for @projectInspectPreservedLegacy.
  ///
  /// In ja, this message translates to:
  /// **'保全した旧DBを確認'**
  String get projectInspectPreservedLegacy;

  /// No description provided for @projectReinspectList.
  ///
  /// In ja, this message translates to:
  /// **'一覧を再検査'**
  String get projectReinspectList;

  /// No description provided for @projectPendingMigrations.
  ///
  /// In ja, this message translates to:
  /// **'未登録の移行 {count} 件。同じ旧SQLiteを選び、再試行できます。'**
  String projectPendingMigrations(Object count);

  /// No description provided for @projectEmptyList.
  ///
  /// In ja, this message translates to:
  /// **'登録済みプロジェクトはありません。「新規プロジェクト作成」からゼロから作品を書き始めるか、旧SQLite・作品ZIPを取り込んでください。'**
  String get projectEmptyList;

  /// No description provided for @projectRejectedHeader.
  ///
  /// In ja, this message translates to:
  /// **'参照不能・破損・衝突'**
  String get projectRejectedHeader;

  /// No description provided for @projectItemTitle.
  ///
  /// In ja, this message translates to:
  /// **'{name}のプロジェクト'**
  String projectItemTitle(Object name);

  /// No description provided for @projectDuplicateSuffix.
  ///
  /// In ja, this message translates to:
  /// **'（同名 {index}）'**
  String projectDuplicateSuffix(Object index);

  /// No description provided for @projectItemSubtitle.
  ///
  /// In ja, this message translates to:
  /// **'作品 {name}\n{status}'**
  String projectItemSubtitle(Object name, Object status);

  /// No description provided for @projectStatusSelected.
  ///
  /// In ja, this message translates to:
  /// **'選択中・登録済み'**
  String get projectStatusSelected;

  /// No description provided for @projectStatusRegistered.
  ///
  /// In ja, this message translates to:
  /// **'登録済み'**
  String get projectStatusRegistered;

  /// No description provided for @projectDetailsTooltip.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクトの詳細'**
  String get projectDetailsTooltip;

  /// No description provided for @projectDetailsBody.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクトID {id}\n作品ID {workId}\n保存先 {path}'**
  String projectDetailsBody(Object id, Object path, Object workId);

  /// No description provided for @projectExportZipTooltip.
  ///
  /// In ja, this message translates to:
  /// **'作品ZIPを書き出す'**
  String get projectExportZipTooltip;

  /// No description provided for @projectNoticeZipExported.
  ///
  /// In ja, this message translates to:
  /// **'作品ZIPを書き出しました。'**
  String get projectNoticeZipExported;

  /// No description provided for @projectMigrationPreviewTitle.
  ///
  /// In ja, this message translates to:
  /// **'旧ライブラリの移行プレビュー'**
  String get projectMigrationPreviewTitle;

  /// No description provided for @projectLegacyNovelAppDesc.
  ///
  /// In ja, this message translates to:
  /// **'旧小説アプリのSQLite（識別子 0、版 10）'**
  String get projectLegacyNovelAppDesc;

  /// No description provided for @projectDirectMigrationCounts.
  ///
  /// In ja, this message translates to:
  /// **'作品 {works} 件、文書 {documents} 件をすべて移行します。'**
  String projectDirectMigrationCounts(Object documents, Object works);

  /// No description provided for @projectDirectMigrationPreserve.
  ///
  /// In ja, this message translates to:
  /// **'分類、旧ID、旧版番号、日時、追加列を原値で保存します。'**
  String get projectDirectMigrationPreserve;

  /// No description provided for @projectDirectMigrationMetadata.
  ///
  /// In ja, this message translates to:
  /// **'共有メタデータ {count} 件は元の取込一式で保全します。'**
  String projectDirectMigrationMetadata(Object count);

  /// No description provided for @projectDirectMigrationDedup.
  ///
  /// In ja, this message translates to:
  /// **'同じバックアップは再登録しません。異なるバックアップは別の取込として扱います。'**
  String get projectDirectMigrationDedup;

  /// No description provided for @projectNoWorksToMigrate.
  ///
  /// In ja, this message translates to:
  /// **'移行対象の作品がありません。'**
  String get projectNoWorksToMigrate;

  /// No description provided for @projectLegacyDeskSqlite.
  ///
  /// In ja, this message translates to:
  /// **'創作机旧SQLite'**
  String get projectLegacyDeskSqlite;

  /// No description provided for @projectSqliteFormatHeader.
  ///
  /// In ja, this message translates to:
  /// **'{label}（識別子 {appId}、版 {version}）'**
  String projectSqliteFormatHeader(Object appId, Object label, Object version);

  /// No description provided for @projectCannotMigrateInvalid.
  ///
  /// In ja, this message translates to:
  /// **'形式、版またはデータの整合性を確認できないため、移行できません。'**
  String get projectCannotMigrateInvalid;

  /// No description provided for @projectLegacyCounts.
  ///
  /// In ja, this message translates to:
  /// **'作品 {works} 件、文書 {documents} 件、履歴 {revisions} 件、下書き {drafts} 件。'**
  String projectLegacyCounts(
    Object documents,
    Object drafts,
    Object revisions,
    Object works,
  );

  /// No description provided for @projectCrossRefCounts.
  ///
  /// In ja, this message translates to:
  /// **'作品間参照 {cross} 件、未解決 {unresolved} 件。'**
  String projectCrossRefCounts(Object cross, Object unresolved);

  /// No description provided for @projectWorkMigrationEntry.
  ///
  /// In ja, this message translates to:
  /// **'作品 {name}（{id}）\n{status}'**
  String projectWorkMigrationEntry(Object id, Object name, Object status);

  /// No description provided for @projectWorkRegisterSeparate.
  ///
  /// In ja, this message translates to:
  /// **'個別のプロジェクトとして登録'**
  String get projectWorkRegisterSeparate;

  /// No description provided for @projectWorkDestinationUnset.
  ///
  /// In ja, this message translates to:
  /// **'移行先未確定'**
  String get projectWorkDestinationUnset;

  /// No description provided for @projectIssueCheck.
  ///
  /// In ja, this message translates to:
  /// **'検査 {code}'**
  String projectIssueCheck(Object code);

  /// No description provided for @projectIssueMigration.
  ///
  /// In ja, this message translates to:
  /// **'移行 {code}'**
  String projectIssueMigration(Object code);

  /// No description provided for @projectTempSpaceEstimate.
  ///
  /// In ja, this message translates to:
  /// **'一時領域の目安 {mib} MiB。作品ZIPの上限は64 MiBです。'**
  String projectTempSpaceEstimate(Object mib);

  /// No description provided for @projectMigrationNonDestructiveNote.
  ///
  /// In ja, this message translates to:
  /// **'元のSQLiteを変更せず、評価版の保存領域へ作品フォルダーと作品別SQLiteを作成します。'**
  String get projectMigrationNonDestructiveNote;

  /// No description provided for @projectMigrateAllButton.
  ///
  /// In ja, this message translates to:
  /// **'全作品を移行する'**
  String get projectMigrateAllButton;

  /// No description provided for @projectErrInvalidActiveRange.
  ///
  /// In ja, this message translates to:
  /// **'作品ZIPエクスポート／データ整合性検証を停止しました（診断コード: invalid_active_range）。本文と有効な装飾・参照範囲の位置が一致しない箇所があるため、破損防止のため処理を中断しました。元の作品データは変更されていません。該当文書の装飾・参照状態を確認してください。'**
  String get projectErrInvalidActiveRange;

  /// No description provided for @projectCreateNewButton.
  ///
  /// In ja, this message translates to:
  /// **'新規プロジェクト作成'**
  String get projectCreateNewButton;

  /// No description provided for @projectCreateTitle.
  ///
  /// In ja, this message translates to:
  /// **'新規プロジェクト作成'**
  String get projectCreateTitle;

  /// No description provided for @projectCreateDescription.
  ///
  /// In ja, this message translates to:
  /// **'新しい作品プロジェクトを作成します。プロジェクト名と作品名は共通の表示名として保存されます。'**
  String get projectCreateDescription;

  /// No description provided for @projectNameFieldLabel.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクト名（作品名）'**
  String get projectNameFieldLabel;

  /// No description provided for @projectNameFieldHint.
  ///
  /// In ja, this message translates to:
  /// **'例：新しい物語'**
  String get projectNameFieldHint;

  /// No description provided for @projectCreateAction.
  ///
  /// In ja, this message translates to:
  /// **'作成'**
  String get projectCreateAction;

  /// No description provided for @projectNoticeCreated.
  ///
  /// In ja, this message translates to:
  /// **'新しいプロジェクト「{name}」を作成しました。'**
  String projectNoticeCreated(Object name);

  /// No description provided for @projectErrNameEmpty.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクト名（作品名）を入力してください。'**
  String get projectErrNameEmpty;

  /// No description provided for @projectErrNameTooLong.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクト名（作品名）は120文字以内で入力してください。'**
  String get projectErrNameTooLong;

  /// No description provided for @projectErrNameControlChars.
  ///
  /// In ja, this message translates to:
  /// **'制御文字（改行やタブ等）は名前に使用できません。'**
  String get projectErrNameControlChars;

  /// No description provided for @projectMenuTooltip.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクト管理メニュー'**
  String get projectMenuTooltip;

  /// No description provided for @projectActionRename.
  ///
  /// In ja, this message translates to:
  /// **'名称変更'**
  String get projectActionRename;

  /// No description provided for @projectActionUnregister.
  ///
  /// In ja, this message translates to:
  /// **'登録解除'**
  String get projectActionUnregister;

  /// No description provided for @projectActionDelete.
  ///
  /// In ja, this message translates to:
  /// **'削除（復元可能）'**
  String get projectActionDelete;

  /// No description provided for @projectRenameTitle.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクト名（作品名）の変更'**
  String get projectRenameTitle;

  /// No description provided for @projectRenameDescription.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクトと作品の表示名を変更します。本文・履歴・参照・識別子・保存フォルダは変更されません。'**
  String get projectRenameDescription;

  /// No description provided for @projectRenameAction.
  ///
  /// In ja, this message translates to:
  /// **'変更'**
  String get projectRenameAction;

  /// No description provided for @projectNoticeRenamed.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクト名を「{name}」へ変更しました。'**
  String projectNoticeRenamed(Object name);

  /// No description provided for @projectUnregisterTitle.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクトの登録解除'**
  String get projectUnregisterTitle;

  /// No description provided for @projectUnregisterBody.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を一覧から登録解除します。作品データは削除されません。後から「登録解除済み」一覧より再登録できます。'**
  String projectUnregisterBody(Object name);

  /// No description provided for @projectUnregisterAction.
  ///
  /// In ja, this message translates to:
  /// **'登録解除する'**
  String get projectUnregisterAction;

  /// No description provided for @projectNoticeUnregistered.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を一覧から登録解除しました（作品データは保持されています）。'**
  String projectNoticeUnregistered(Object name);

  /// No description provided for @projectUnregisteredListButton.
  ///
  /// In ja, this message translates to:
  /// **'登録解除済み（{count}）'**
  String projectUnregisteredListButton(Object count);

  /// No description provided for @projectUnregisteredListTitle.
  ///
  /// In ja, this message translates to:
  /// **'登録解除済みプロジェクト'**
  String get projectUnregisteredListTitle;

  /// No description provided for @projectUnregisteredListEmpty.
  ///
  /// In ja, this message translates to:
  /// **'登録解除済みのプロジェクトはありません。'**
  String get projectUnregisteredListEmpty;

  /// No description provided for @projectReregisterAction.
  ///
  /// In ja, this message translates to:
  /// **'再登録'**
  String get projectReregisterAction;

  /// No description provided for @projectNoticeReregistered.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を再登録しました。'**
  String projectNoticeReregistered(Object name);

  /// No description provided for @projectDeleteTitle.
  ///
  /// In ja, this message translates to:
  /// **'プロジェクトを削除（復元可能）'**
  String get projectDeleteTitle;

  /// No description provided for @projectDeleteBody.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を削除済み一覧へ移動します。一覧から非表示になりますが、作品DB・本文・履歴は保全領域に残され、いつでも復元できます（登録解除とは異なり削除済み扱いになります）。'**
  String projectDeleteBody(Object name);

  /// No description provided for @projectDeleteDraftWarning.
  ///
  /// In ja, this message translates to:
  /// **'注意：このプロジェクトには未確定の下書きが {count} 件あります。削除後も下書きは保持されますが、必要に応じて先に保存してください。'**
  String projectDeleteDraftWarning(Object count);

  /// No description provided for @projectDeleteAction.
  ///
  /// In ja, this message translates to:
  /// **'削除する'**
  String get projectDeleteAction;

  /// No description provided for @projectNoticeDeleted.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を削除しました（削除済み一覧から復元できます）。'**
  String projectNoticeDeleted(Object name);

  /// No description provided for @projectTrashListButton.
  ///
  /// In ja, this message translates to:
  /// **'削除済み（{count}）'**
  String projectTrashListButton(Object count);

  /// No description provided for @projectTrashListTitle.
  ///
  /// In ja, this message translates to:
  /// **'削除済みプロジェクト（復元可能）'**
  String get projectTrashListTitle;

  /// No description provided for @projectTrashListNote.
  ///
  /// In ja, this message translates to:
  /// **'誤操作による作品消失を防ぐため、削除済みプロジェクトは自動で完全消去されません。必要なプロジェクトは「復元」から元の状態へ戻せます。'**
  String get projectTrashListNote;

  /// No description provided for @projectTrashListEmpty.
  ///
  /// In ja, this message translates to:
  /// **'削除済みのプロジェクトはありません。'**
  String get projectTrashListEmpty;

  /// No description provided for @projectRestoreAction.
  ///
  /// In ja, this message translates to:
  /// **'復元'**
  String get projectRestoreAction;

  /// No description provided for @projectNoticeRestored.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」を復元しました。'**
  String projectNoticeRestored(Object name);

  /// No description provided for @csSummaryDraftingNotApplicable.
  ///
  /// In ja, this message translates to:
  /// **'作業中（適用不可）'**
  String get csSummaryDraftingNotApplicable;

  /// No description provided for @csSummaryDigestMismatch.
  ///
  /// In ja, this message translates to:
  /// **'ダイジェスト不一致（操作停止）'**
  String get csSummaryDigestMismatch;

  /// No description provided for @csSummaryHasConflict.
  ///
  /// In ja, this message translates to:
  /// **'競合あり（確認が必要）'**
  String get csSummaryHasConflict;

  /// No description provided for @csSummaryNoProposals.
  ///
  /// In ja, this message translates to:
  /// **'提案なし'**
  String get csSummaryNoProposals;

  /// No description provided for @csSummaryPending.
  ///
  /// In ja, this message translates to:
  /// **'未判断'**
  String get csSummaryPending;

  /// No description provided for @csSummaryInProgress.
  ///
  /// In ja, this message translates to:
  /// **'処理中（確定 {confirmed}/{total}）'**
  String csSummaryInProgress(Object confirmed, Object total);

  /// No description provided for @refImpactPreexistingRangeLost.
  ///
  /// In ja, this message translates to:
  /// **'適用前から既に「範囲消失」状態です。'**
  String get refImpactPreexistingRangeLost;

  /// No description provided for @refImpactPreexistingNeedsReview.
  ///
  /// In ja, this message translates to:
  /// **'適用前から既に「要確認」状態です。'**
  String get refImpactPreexistingNeedsReview;

  /// No description provided for @refImpactFullyCovered.
  ///
  /// In ja, this message translates to:
  /// **'選択された変更範囲に完全に含まれるため、参照範囲が失われます（自動再接続は行いません）。'**
  String get refImpactFullyCovered;

  /// No description provided for @refImpactOverlapped.
  ///
  /// In ja, this message translates to:
  /// **'選択された変更箇所と重なるため「要確認」となります（自動再接続は行いません）。'**
  String get refImpactOverlapped;

  /// No description provided for @refImpactBoundaryInvalid.
  ///
  /// In ja, this message translates to:
  /// **'追従後の書記素境界または引用文字列が一致しないため「要確認」となります。'**
  String get refImpactBoundaryInvalid;

  /// No description provided for @refImpactMaintainedNoShift.
  ///
  /// In ja, this message translates to:
  /// **'位置変更なしで維持されます。'**
  String get refImpactMaintainedNoShift;

  /// No description provided for @refImpactMaintainedShifted.
  ///
  /// In ja, this message translates to:
  /// **'位置を {shift}（UTF-16コード単位）追従して維持されます。'**
  String refImpactMaintainedShifted(Object shift);

  /// No description provided for @reviewNoticeDrafting.
  ///
  /// In ja, this message translates to:
  /// **'この変更セットは作業中（drafting）のため適用できません。'**
  String get reviewNoticeDrafting;

  /// No description provided for @reviewNoticeDigestInvalid.
  ///
  /// In ja, this message translates to:
  /// **'提出済み変更セットのダイジェストまたは本文blobが改ざん・破損しています。'**
  String get reviewNoticeDigestInvalid;

  /// No description provided for @reviewNoticeHistoryInconsistent.
  ///
  /// In ja, this message translates to:
  /// **'作者判断履歴に不整合が検出されました: {detail}'**
  String reviewNoticeHistoryInconsistent(Object detail);

  /// No description provided for @reviewNoticeProposedBlobMismatch.
  ///
  /// In ja, this message translates to:
  /// **'提案本文blobのSHA-256が一致しません。'**
  String get reviewNoticeProposedBlobMismatch;

  /// No description provided for @reviewNoticeBaseBlobMismatch.
  ///
  /// In ja, this message translates to:
  /// **'基準本文blobのSHA-256が一致しません。'**
  String get reviewNoticeBaseBlobMismatch;

  /// No description provided for @reviewNoticeTicketAdvanced.
  ///
  /// In ja, this message translates to:
  /// **'変更セット提出後にプロジェクト世代が更新されています（基準 ticket={baseTicket} / 現在 ticket={liveTicket}）。対象文書自体の一致を必ず確認してください。'**
  String reviewNoticeTicketAdvanced(Object baseTicket, Object liveTicket);

  /// No description provided for @reviewNoticeParentFolderInvalid.
  ///
  /// In ja, this message translates to:
  /// **'配置先フォルダが無効です: {detail}'**
  String reviewNoticeParentFolderInvalid(Object detail);

  /// No description provided for @reviewNoticeCreateAlreadyRegistered.
  ///
  /// In ja, this message translates to:
  /// **'この新規文書作成案はすでに正式登録されています。'**
  String get reviewNoticeCreateAlreadyRegistered;

  /// No description provided for @reviewNoticeDraftBaseBlocked.
  ///
  /// In ja, this message translates to:
  /// **'下書き基準の提案は自動適用できません。作者が原稿を確定してから再提案してください。'**
  String get reviewNoticeDraftBaseBlocked;

  /// No description provided for @reviewNoticeDbDraftExists.
  ///
  /// In ja, this message translates to:
  /// **'対象文書に未確定の下書き（{count}件）がDBに存在します。保存または下書き解消後に実行してください。'**
  String reviewNoticeDbDraftExists(Object count);

  /// No description provided for @reviewNoticeNullMismatch.
  ///
  /// In ja, this message translates to:
  /// **'対象文書の本文NULL状態が提案基準と一致しません。'**
  String get reviewNoticeNullMismatch;

  /// No description provided for @reviewNoticeBodyChanged.
  ///
  /// In ja, this message translates to:
  /// **'対象文書の現在本文が提案基準から変更されています（自動上書きは行いません）。'**
  String get reviewNoticeBodyChanged;

  /// No description provided for @reviewNoticeRevisionMismatch.
  ///
  /// In ja, this message translates to:
  /// **'対象文書の現在リビジョン（rev {currentRev}）が提案基準（rev {baseRev}）と異なります。'**
  String reviewNoticeRevisionMismatch(Object baseRev, Object currentRev);

  /// No description provided for @reviewNoticeRefWarnings.
  ///
  /// In ja, this message translates to:
  /// **'リンク・アンカー {count} 件が「要確認」または「範囲消失」になります（自動再接続は行いません）。'**
  String reviewNoticeRefWarnings(Object count);

  /// No description provided for @reviewNoticeNotationImpact.
  ///
  /// In ja, this message translates to:
  /// **'ルビ・傍点記法への影響が検出されました（構文警告 {invalidCount} 件、有効記法消失 {lostCount} 件）。'**
  String reviewNoticeNotationImpact(Object invalidCount, Object lostCount);

  /// No description provided for @reviewNoticeCapacityExceed.
  ///
  /// In ja, this message translates to:
  /// **'データベース容量（{mib} MiB）が作品交換ZIP上限（64 MiB）に達するか超過する見込みです。操作自体は継続できますが、ZIP書き出しができなくなる可能性があります。'**
  String reviewNoticeCapacityExceed(Object mib);

  /// No description provided for @reviewNoticeCapacityWarn.
  ///
  /// In ja, this message translates to:
  /// **'データベース容量（{mib} MiB）が作品交換ZIP上限（64 MiB）に近づいています。'**
  String reviewNoticeCapacityWarn(Object mib);

  /// No description provided for @reviewNoticeWorkMissing.
  ///
  /// In ja, this message translates to:
  /// **'対象作品が存在しません。'**
  String get reviewNoticeWorkMissing;

  /// No description provided for @reviewNoticeWorkTrashed.
  ///
  /// In ja, this message translates to:
  /// **'対象作品がごみ箱へ移動されているため操作できません。'**
  String get reviewNoticeWorkTrashed;

  /// No description provided for @reviewNoticeFolderMissing.
  ///
  /// In ja, this message translates to:
  /// **'対象フォルダが存在しません。'**
  String get reviewNoticeFolderMissing;

  /// No description provided for @reviewNoticeDocMissing.
  ///
  /// In ja, this message translates to:
  /// **'対象文書が存在しません。'**
  String get reviewNoticeDocMissing;

  /// No description provided for @reviewNoticeNodeWorkKindMismatch.
  ///
  /// In ja, this message translates to:
  /// **'対象ノードの所属作品または種別が一致しません。'**
  String get reviewNoticeNodeWorkKindMismatch;

  /// No description provided for @reviewNoticeFolderTrashed.
  ///
  /// In ja, this message translates to:
  /// **'対象フォルダがごみ箱へ移動されています。'**
  String get reviewNoticeFolderTrashed;

  /// No description provided for @reviewNoticeDocTrashed.
  ///
  /// In ja, this message translates to:
  /// **'対象文書がごみ箱へ移動されています。'**
  String get reviewNoticeDocTrashed;

  /// No description provided for @reviewNoticeFolderCycle.
  ///
  /// In ja, this message translates to:
  /// **'フォルダの親子関係に循環が検出されました。'**
  String get reviewNoticeFolderCycle;

  /// No description provided for @reviewNoticeAncestorInvalid.
  ///
  /// In ja, this message translates to:
  /// **'祖先フォルダの整合性が不正です。'**
  String get reviewNoticeAncestorInvalid;

  /// No description provided for @reviewNoticeAncestorTrashed.
  ///
  /// In ja, this message translates to:
  /// **'親または祖先フォルダがごみ箱へ移動されているため操作できません。'**
  String get reviewNoticeAncestorTrashed;

  /// No description provided for @reviewNoticeReuseDeletedMismatch.
  ///
  /// In ja, this message translates to:
  /// **'以前作成された文書の復元状態（deleted=1）が一致しません。'**
  String get reviewNoticeReuseDeletedMismatch;

  /// No description provided for @reviewNoticeReuseWorkKindMismatch.
  ///
  /// In ja, this message translates to:
  /// **'以前作成された文書の所属作品または種別が提案と一致しません。'**
  String get reviewNoticeReuseWorkKindMismatch;

  /// No description provided for @reviewNoticeReuseParentChanged.
  ///
  /// In ja, this message translates to:
  /// **'以前作成された文書の配置先フォルダが提案時の配置先から変更されているため再適用できません。'**
  String get reviewNoticeReuseParentChanged;

  /// No description provided for @reviewNoticeReuseTitleChanged.
  ///
  /// In ja, this message translates to:
  /// **'以前作成された文書のタイトルが変更されているため再適用できません。'**
  String get reviewNoticeReuseTitleChanged;

  /// No description provided for @reviewNoticeReuseBodyChanged.
  ///
  /// In ja, this message translates to:
  /// **'以前作成された文書の本文が編集されているため、安全のため再適用を停止しました。'**
  String get reviewNoticeReuseBodyChanged;

  /// No description provided for @reviewNoticeReuseDraftExists.
  ///
  /// In ja, this message translates to:
  /// **'以前作成された文書に未確定の下書きがあるため再適用できません。'**
  String get reviewNoticeReuseDraftExists;

  /// No description provided for @reviewNoticePositionOutOfRange.
  ///
  /// In ja, this message translates to:
  /// **'指定された配置位置（{position}）が現在のフォルダ内件数（0〜{maxCount}）の範囲外です。無言で末尾配置せず停止しました。'**
  String reviewNoticePositionOutOfRange(Object maxCount, Object position);

  /// No description provided for @reviewNoticeGuiComposing.
  ///
  /// In ja, this message translates to:
  /// **'IMEで日本語変換中です。変換を確定してから実行してください。'**
  String get reviewNoticeGuiComposing;

  /// No description provided for @reviewNoticeGuiSaving.
  ///
  /// In ja, this message translates to:
  /// **'保存処理が実行中です。完了してから再試行してください。'**
  String get reviewNoticeGuiSaving;

  /// No description provided for @reviewNoticeGuiSaveFailed.
  ///
  /// In ja, this message translates to:
  /// **'対象文書で保存エラーが発生しています。エラーを解消してから実行してください。'**
  String get reviewNoticeGuiSaveFailed;

  /// No description provided for @reviewNoticeGuiRecoveredDraft.
  ///
  /// In ja, this message translates to:
  /// **'対象文書に未確定の復旧下書きがあります。保存または破棄してから実行してください。'**
  String get reviewNoticeGuiRecoveredDraft;

  /// No description provided for @reviewNoticeGuiDirty.
  ///
  /// In ja, this message translates to:
  /// **'対象文書に未保存の編集内容があります。現在の原稿を保持するか、保存後に再確認してください。'**
  String get reviewNoticeGuiDirty;

  /// No description provided for @reviewNoticeGuiRevMismatch.
  ///
  /// In ja, this message translates to:
  /// **'エディタの基準リビジョン（rev {editorRev}）がDB最新（rev {dbRev}）と一致しません。'**
  String reviewNoticeGuiRevMismatch(Object dbRev, Object editorRev);

  /// No description provided for @reviewNoticeGuiBodyMismatch.
  ///
  /// In ja, this message translates to:
  /// **'エディタ上の本文とDB確定本文が一致しません。'**
  String get reviewNoticeGuiBodyMismatch;

  /// No description provided for @reviewNoticeGuiRefsMismatch.
  ///
  /// In ja, this message translates to:
  /// **'エディタ上の参照・アンカー情報がDB確定状態と一致しません。'**
  String get reviewNoticeGuiRefsMismatch;

  /// No description provided for @reviewNoticeDiffTokensExceeded.
  ///
  /// In ja, this message translates to:
  /// **'変更行数が部分採用の安全上限（{limit} トークン）を超えたため、部分採用を停止しました。全文適用または手動編集をご利用ください。'**
  String reviewNoticeDiffTokensExceeded(Object limit);

  /// No description provided for @reviewNoticeDiffStepsExceeded.
  ///
  /// In ja, this message translates to:
  /// **'差分探索が安全上限（{limit} ステップ）を超えたため、部分採用を停止しました。全文適用または手動編集をご利用ください。'**
  String reviewNoticeDiffStepsExceeded(Object limit);

  /// No description provided for @replaceBlockedEmptySearch.
  ///
  /// In ja, this message translates to:
  /// **'検索文字列を入力してください。'**
  String get replaceBlockedEmptySearch;

  /// No description provided for @replaceBlockedSameText.
  ///
  /// In ja, this message translates to:
  /// **'検索文字列と置換後の文字列が同じです。'**
  String get replaceBlockedSameText;

  /// No description provided for @replaceBlockedInvalidUnicode.
  ///
  /// In ja, this message translates to:
  /// **'検索・置換文字列のUnicode境界が不正です。'**
  String get replaceBlockedInvalidUnicode;

  /// No description provided for @replaceBlockedMidGrapheme.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」に文字の途中で一致する箇所があります。'**
  String replaceBlockedMidGrapheme(Object name);

  /// No description provided for @replaceBlockedHasDraft.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」に下書きがあります。保存または競合の解消後にやり直してください。'**
  String replaceBlockedHasDraft(Object name);

  /// No description provided for @replaceBlockedLinkOverlap.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」のリンク・アンカーに重なる一致があります。範囲を確認してください。'**
  String replaceBlockedLinkOverlap(Object name);

  /// No description provided for @replaceBlockedLinkBoundary.
  ///
  /// In ja, this message translates to:
  /// **'「{name}」のリンク・アンカーの境界を維持できません。'**
  String replaceBlockedLinkBoundary(Object name);

  /// No description provided for @replaceBlockedDocChanged.
  ///
  /// In ja, this message translates to:
  /// **'プレビュー後に文書または版が変わりました。もう一度プレビューしてください。'**
  String get replaceBlockedDocChanged;

  /// No description provided for @replaceBlockedHistoryChanged.
  ///
  /// In ja, this message translates to:
  /// **'文書または現在の版が変わりました。履歴を開き直してください。'**
  String get replaceBlockedHistoryChanged;

  /// No description provided for @defaultExportDbFilename.
  ///
  /// In ja, this message translates to:
  /// **'創作机.db'**
  String get defaultExportDbFilename;

  /// No description provided for @defaultRescueTxtFilename.
  ///
  /// In ja, this message translates to:
  /// **'未保存原稿.txt'**
  String get defaultRescueTxtFilename;

  /// No description provided for @historyDiagEventScopeMismatch.
  ///
  /// In ja, this message translates to:
  /// **'イベント {eventId} の所属変更セットまたは提案IDが一致しません。'**
  String historyDiagEventScopeMismatch(Object eventId);

  /// No description provided for @historyDiagEventTargetMissing.
  ///
  /// In ja, this message translates to:
  /// **'イベント {eventId} が存在しないまたは後続のイベント {targetEventId} を参照しています。'**
  String historyDiagEventTargetMissing(Object eventId, Object targetEventId);

  /// No description provided for @historyDiagConflictOutcomeInvalid.
  ///
  /// In ja, this message translates to:
  /// **'conflict_blocked イベント {eventId} の outcome が不正です。'**
  String historyDiagConflictOutcomeInvalid(Object eventId);

  /// No description provided for @historyDiagInvalidTransition.
  ///
  /// In ja, this message translates to:
  /// **'イベント {eventId} ({operation}) が不正な状態 {state} から実行されています。'**
  String historyDiagInvalidTransition(
    Object eventId,
    Object operation,
    Object state,
  );

  /// No description provided for @historyDiagUndoMismatch.
  ///
  /// In ja, this message translates to:
  /// **'イベント {eventId} (undo) の状態または対象イベントが整合しません。'**
  String historyDiagUndoMismatch(Object eventId);

  /// No description provided for @historyDiagRedoMismatch.
  ///
  /// In ja, this message translates to:
  /// **'イベント {eventId} (redo) の状態または対象イベントが整合しません。'**
  String historyDiagRedoMismatch(Object eventId);

  /// No description provided for @historyDiagConfirmTargetMismatch.
  ///
  /// In ja, this message translates to:
  /// **'イベント {eventId} (confirm) の対象イベントが最新と一致しません。'**
  String historyDiagConfirmTargetMismatch(Object eventId);

  /// No description provided for @historyDiagUnconfirmTargetMismatch.
  ///
  /// In ja, this message translates to:
  /// **'イベント {eventId} (unconfirm) の対象イベントが最新と一致しません。'**
  String historyDiagUnconfirmTargetMismatch(Object eventId);

  /// No description provided for @historyDiagUnknownOperation.
  ///
  /// In ja, this message translates to:
  /// **'未知の操作種別です: {operation}'**
  String historyDiagUnknownOperation(Object operation);

  /// No description provided for @historyDiagNonPendingWithoutEvents.
  ///
  /// In ja, this message translates to:
  /// **'イベント0件の提案 {proposalId} に非pendingの状態行が存在します。'**
  String historyDiagNonPendingWithoutEvents(Object proposalId);

  /// No description provided for @historyDiagProjectionMismatch.
  ///
  /// In ja, this message translates to:
  /// **'提案 {proposalId} の状態投影テーブルがイベント履歴の再構築結果と一致しません。'**
  String historyDiagProjectionMismatch(Object proposalId);

  /// No description provided for @partialApplyErrNoChanges.
  ///
  /// In ja, this message translates to:
  /// **'変更案と基準本文に差分がありません。'**
  String get partialApplyErrNoChanges;

  /// No description provided for @partialApplyErrEmptySelection.
  ///
  /// In ja, this message translates to:
  /// **'適用する変更箇所を1件以上選択してください。'**
  String get partialApplyErrEmptySelection;

  /// No description provided for @partialApplyErrUnknownHunkId.
  ///
  /// In ja, this message translates to:
  /// **'不明な変更箇所IDが指定されました: {hunkId}'**
  String partialApplyErrUnknownHunkId(Object hunkId);

  /// No description provided for @partialApplyErrUnsupported.
  ///
  /// In ja, this message translates to:
  /// **'この変更案は部分採用できません。全文適用または手動編集をご利用ください。'**
  String get partialApplyErrUnsupported;

  /// No description provided for @partialApplyErrInvalidHunkRange.
  ///
  /// In ja, this message translates to:
  /// **'選択された変更範囲が重複または不正な順序です。'**
  String get partialApplyErrInvalidHunkRange;

  /// No description provided for @partialApplyErrGraphemeBoundary.
  ///
  /// In ja, this message translates to:
  /// **'選択された変更箇所の境界が書記素クラスタの途中にあるため自動適用を停止しました。'**
  String get partialApplyErrGraphemeBoundary;

  /// No description provided for @partialApplyErrCrlfFusion.
  ///
  /// In ja, this message translates to:
  /// **'部分採用の境界で単独のCRとLFが結合して改行種別が変化するため自動適用を停止しました。'**
  String get partialApplyErrCrlfFusion;

  /// No description provided for @partialApplyErrFullApplyMismatch.
  ///
  /// In ja, this message translates to:
  /// **'全選択の合成結果が提案本文と一致しませんでした。安全のため停止しました。'**
  String get partialApplyErrFullApplyMismatch;

  /// No description provided for @partialApplyErrResultGraphemeFusion.
  ///
  /// In ja, this message translates to:
  /// **'部分採用の連結境界で結合文字または書記素が融合するため自動適用を停止しました。'**
  String get partialApplyErrResultGraphemeFusion;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ja', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hant':
            return AppLocalizationsZhHant();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
