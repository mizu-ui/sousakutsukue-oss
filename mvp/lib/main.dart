import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:file_selector/file_selector.dart';
// The bundled Material library is available in the pinned offline Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'android_saf.dart';
import 'app_l10n.dart';
import 'author_review_panel.dart';
import 'author_review_service.dart';
import 'backlinks_button.dart';
import 'bookmark_dialog.dart';
import 'bookmarks.dart';
import 'cached_digits.dart';
import 'desk_dialogs.dart';
import 'document_titles.dart';
import 'editor.dart';
import 'legacy.dart';
import 'legacy_library_launcher.dart';
import 'library.dart';
import 'manuscript_decoration.dart';
import 'manuscript_field.dart';
import 'manuscript_reference.dart';
import 'manuscript_reference_pane.dart';
import 'manuscript_search.dart';
import 'recent_edits.dart';
import 'reference_tools.dart';
import 'replacement_dialog.dart';
import 'store.dart';
import 'store_search.dart';
import 'theme_preferences.dart';
import 'title_palette.dart';
import 'work_find.dart';
import 'workspace_preferences.dart';
import 'writing_position.dart';

export 'desk_dialogs.dart';

part 'desk_navigation.dart';

typedef RecordRow = Map<String, Object?>;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final override = Platform.environment['NOVEL_WORKSPACE_TEST_DIR'];
    final support = override == null
        ? await getApplicationSupportDirectory()
        : Directory(override).absolute;
    final folder = override == null
        ? Directory.fromUri(support.uri.resolve('library/'))
        : support;
    runApp(
      LegacyLibraryLauncher(
        folder,
        (library) => NovelApp(
          library,
          preferences: ThemePreferences(support),
          localePreferences: LocalePreferences(support),
        ),
      ),
    );
  } catch (error) {
    runApp(
      MaterialApp(
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        localeListResolutionCallback: (locales, _) =>
            resolveSystemLocale(locales),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: Text(l10nOf(context).libraryOpenFailedWithError('$error')),
            ),
          ),
        ),
      ),
    );
  }
}

class NovelApp extends StatefulWidget {
  const NovelApp(
    this.library, {
    this.preferences,
    this.localePreferences,
    this.onThemeChanged,
    this.onLanguageChanged,
    this.openProjectList,
    this.title,
    super.key,
  });
  final Library library;
  final ThemePreferences? preferences;
  final LocalePreferences? localePreferences;
  final ValueChanged<ThemeMode>? onThemeChanged;
  final ValueChanged<AppLanguage>? onLanguageChanged;
  final VoidCallback? openProjectList;
  final String? title;

  static final ThemeData lightTheme = _NovelAppState.light;
  static final ThemeData darkTheme = _NovelAppState.dark;

  @override
  State<NovelApp> createState() => _NovelAppState();
}

class _NovelAppState extends State<NovelApp> {
  late final preferences =
      widget.preferences ?? ThemePreferences(widget.library.directory);
  late final localePreferences =
      widget.localePreferences ?? LocalePreferences(widget.library.directory);
  late ThemeMode mode = preferences.read();
  late AppLanguage language = localePreferences.read();

  static final light = _theme(Brightness.light);
  static final dark = _theme(Brightness.dark);

  static ThemeData _theme(Brightness brightness) {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff44685d),
        brightness: brightness,
        surface: brightness == Brightness.light
            ? const Color(0xfffaf9f5)
            : null,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(fontWeight: FontWeight.w600),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    );
  }

  void changeTheme(ThemeMode next) {
    if (next == mode) return;
    preferences.write(next);
    setState(() => mode = next);
    widget.onThemeChanged?.call(next);
  }

  void changeLanguage(AppLanguage next) {
    if (next == language) return;
    localePreferences.write(next);
    setState(() => language = next);
    widget.onLanguageChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => widget.title ?? l10nOf(context).appTitle,
    debugShowCheckedModeBanner: false,
    supportedLocales: appSupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    locale: language.explicitLocale,
    localeListResolutionCallback: (locales, _) =>
        resolveAppLocale(language, locales),
    theme: light,
    darkTheme: dark,
    themeMode: mode,
    home: Desk(
      widget.library,
      mode: mode,
      changeTheme: changeTheme,
      language: language,
      changeLanguage: changeLanguage,
      openProjectList: widget.openProjectList,
      title: widget.title,
    ),
  );
}

class Desk extends StatefulWidget {
  const Desk(
    this.library, {
    required this.mode,
    required this.changeTheme,
    this.language = AppLanguage.system,
    this.changeLanguage,
    this.openProjectList,
    this.title,
    super.key,
  });
  final Library library;
  final ThemeMode mode;
  final ValueChanged<ThemeMode> changeTheme;
  final AppLanguage language;
  final ValueChanged<AppLanguage>? changeLanguage;
  final VoidCallback? openProjectList;
  final String? title;
  @override
  State<Desk> createState() => _DeskState();
}

class _EditorTab {
  _EditorTab(
    this.source,
    this.id,
    this.changed, {
    this.recovery,
    this.bodyChanged,
    int? savedCursor,
    this.scroll = 0,
  }) : cursor = savedCursor;
  final Store source;
  final String id;
  final String? recovery;
  final ManuscriptChanged? bodyChanged;
  final VoidCallback changed;
  final viewport = PageStorageBucket();
  int? cursor;
  double scroll;
  Manuscript? loaded;

  Manuscript get manuscript {
    if (loaded case final current?) return current;
    final opened = Manuscript(source, id, recovery: recovery);
    if (cursor case final saved?) {
      opened.controller.selection = TextSelection.collapsed(
        offset: workspaceCaret(opened.controller.text, saved),
      );
    }
    opened.onBodyChanged = bodyChanged;
    opened.controller.addListener(_rememberCursor);
    return loaded = opened;
  }

  void _rememberCursor() {
    final selection = loaded?.controller.selection;
    if (selection == null ||
        !selection.isValid ||
        cursor == selection.extentOffset)
      return;
    cursor = selection.extentOffset;
    changed();
  }

  void dispose() {
    loaded?.controller.removeListener(_rememberCursor);
    loaded?.dispose();
  }
}

class _ReferenceTab {
  _ReferenceTab({double scroll = 0})
    : viewport = ReferenceViewportState(initialOffset: scroll);
  final ReferenceViewportState viewport;
  // Preserve the exact last displayed body even when a saved recovery draft
  // has a conflicting base revision and is excluded by pendingDraft().
  String? closedEditorBody;
  int version = 0;
  SearchHit? searchHit;
  bool temporaryHighlight = false;
}

class _DeskState extends State<Desk> {
  static const _treeWidth = 300.0;
  static const _paneMinimum = 300.0;
  static const _splitDivider = 12.0;

  bool _canSplit(double width) =>
      !Platform.isAndroid && width >= 2 * _paneMinimum + _splitDivider;
  Store get store => widget.library.store;
  String? work;
  String? selected;
  final _tabs = <String, _EditorTab>{};
  String? _activeTab;
  Manuscript? get editor => _tabs[_activeTab]?.manuscript;
  final _fieldKeys = <String, GlobalKey<ManuscriptFieldState>>{};
  final _deskFocus = FocusNode();
  final _referenceTabs = <String, _ReferenceTab>{};
  String? _activeReference;
  bool _referenceVisible = false;
  var _workFindKey = GlobalKey<WorkFindPanelState>();
  bool _workFindVisible = false;
  (String, double)? _workFindLeft;
  double _editorFraction = .57;
  bool busy = false;
  bool phoneTree = true;
  late final AppLifecycleListener lifecycle;
  final expanded = <String>{};
  Timer? _workspaceSave;
  (String, String)? _lastWorkspaceWrite;
  BookmarkShelf? _bookmarks;
  final _recentByWork = <(String, String), RecentEdits>{};
  int _backlinksVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadRecent();
    lifecycle = AppLifecycleListener(
      onPause: () {
        _flushWorkspace();
        _keepTabs();
      },
      onExitRequested: () async {
        if (!_keepTabs(leaving: true)) return AppExitResponse.cancel;
        _flushWorkspace();
        return AppExitResponse.exit;
      },
    );
  }

  void _loadRecent() {
    final works = store.works().where((row) => row['deleted'] == 0);
    work =
        works
                .where((row) => row['id'] == store.setting('work'))
                .firstOrNull?['id']
            as String? ??
        works.firstOrNull?['id'] as String?;
    selected = null;
    expanded.clear();
    phoneTree = true;
    if (work != null) {
      if (_restoreWorkspace()) return;
      final row = visibleNodes()
          .where((item) => item['id'] == store.setting('document'))
          .firstOrNull;
      if (row != null && row['kind'] == 'document') {
        selected = row['id'] as String;
        _activeTab = selected;
        _tabs[selected!] = _newTab(store, selected!);
        phoneTree = false;
      }
    }
  }

  WorkspacePreferences? get _workspacePreferences => work == null
      ? null
      : WorkspacePreferences(
          widget.library.directory,
          widget.library.filename,
          work!,
        );

  bool _restoreWorkspace() {
    final saved = _workspacePreferences?.read();
    if (saved == null) return false;
    final nodes = {
      for (final row in visibleNodes()) row['id'] as String: row['kind'],
    };
    for (final tab in saved.editors) {
      if (nodes[tab.id] == 'document') {
        _tabs[tab.id] = _EditorTab(
          store,
          tab.id,
          _queueWorkspace,
          savedCursor: tab.cursor,
          bodyChanged: _trackNavigableEdits,
          scroll: tab.scroll,
        );
      }
    }
    for (final tab in saved.references) {
      if (nodes[tab.id] == 'document') {
        _referenceTabs[tab.id] = _ReferenceTab(scroll: tab.scroll);
      }
    }
    _activeTab = _tabs.containsKey(saved.activeEditor)
        ? saved.activeEditor
        : _tabs.keys.firstOrNull;
    _activeReference = _referenceTabs.containsKey(saved.activeReference)
        ? saved.activeReference
        : _referenceTabs.keys.firstOrNull;
    _referenceVisible = _activeReference != null && saved.referenceVisible;
    _editorFraction = saved.split;
    selected = _activeTab;
    phoneTree = saved.showTree || (_activeTab == null && !_referenceVisible);
    expanded.addAll(saved.expanded.where((id) => nodes[id] == 'folder'));
    return true;
  }

  void _updateDesk(VoidCallback change) {
    setState(change);
    _queueWorkspace();
  }

  void _queueWorkspace() {
    if (!mounted || work == null || _workspaceSave?.isActive == true) return;
    _workspaceSave = Timer(const Duration(milliseconds: 500), _flushWorkspace);
  }

  void _flushWorkspace() {
    _workspaceSave?.cancel();
    _workspaceSave = null;
    _flushBookmarks();
    _existingRecent?.checkpoint();
    final settings = _workspacePreferences;
    if (settings == null) return;
    final snapshot = WorkspaceState(
      editors: [
        for (final entry in _tabs.entries)
          (
            id: entry.key,
            cursor: entry.value.cursor,
            scroll: entry.value.scroll,
          ),
      ],
      references: [
        for (final entry in _referenceTabs.entries)
          (id: entry.key, cursor: null, scroll: entry.value.viewport.offset),
      ],
      activeEditor: _activeTab,
      activeReference: _activeReference,
      referenceVisible: _referenceVisible,
      split: _editorFraction,
      expanded: expanded,
      showTree: phoneTree,
    ).encode();
    final record = (settings.file.path, snapshot);
    if (record == _lastWorkspaceWrite) return;
    try {
      settings.write(snapshot);
      _lastWorkspaceWrite = record;
    } on FileSystemException {
      // The desk preference has no bearing on manuscript saving or recovery.
    } on FormatException {
      // Reject an oversized snapshot without invalidating the last good one.
    }
  }

  @override
  void dispose() {
    _workspaceSave?.cancel();
    lifecycle.dispose();
    _deskFocus.dispose();
    _flushBookmarks();
    _clearTabs();
    widget.library.close();
    super.dispose();
  }

  void say(String message) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }

  void saveCurrent() {
    if (!busy) editor?.save();
  }

  void _checkReplacementReady(
    Store target,
    String targetWork,
    String? document,
  ) {
    final l10n = l10nOf(context);
    if (!identical(store, target) || work != targetWork) {
      throw ReplacementBlocked(l10n.msgWorkChanged);
    }
    if (_tabs.values.any(
      (tab) => tab.loaded?.composing == true || tab.loaded?.saving == true,
    )) {
      throw ReplacementBlocked(l10n.msgFinishImeAndSave);
    }
    for (final entry in _tabs.entries) {
      if (document != null && entry.key != document) continue;
      final session = entry.value.loaded;
      if (session == null) continue;
      if (session.dirty) {
        throw ReplacementBlocked(l10n.msgSaveTargetDocFirst);
      }
      final saved = target.document(entry.key);
      if (session.base != saved['rev'] || session.baseline != saved['body']) {
        throw ReplacementBlocked(l10n.msgDocRevisionChanged);
      }
    }
  }

  void _refreshCommitted(
    String document,
    ManuscriptVersion version, {
    int Function(int)? mapOffset,
  }) {
    _tabs[document]?.loaded?.adoptCommittedVersion(
      version,
      mapOffset: mapOffset,
    );
    if (_referenceTabs[document] case final tab?) {
      tab.closedEditorBody = null;
      tab.searchHit = null;
      tab.version++;
    }
  }

  Future<void> replaceManuscripts() async {
    final targetWork = work;
    if (busy || targetWork == null) return;
    final target = store;
    final document = editor?.id;
    try {
      // Check before transferring focus to the dialog. The OS may otherwise
      // finalize composition when the editor loses focus.
      if (_tabs.values.any(
        (tab) => tab.loaded?.composing == true || tab.loaded?.saving == true,
      )) {
        throw ReplacementBlocked(l10nOf(context).msgFinishImeAndSave);
      }
      final plan = await showDialog<ReplacementPlan>(
        context: context,
        builder: (_) => ReplacementDialog(
          document: document,
          preview: (search, replacement, document) {
            _checkReplacementReady(target, targetWork, document);
            return target.previewReplacement(
              targetWork,
              search,
              replacement,
              document: document,
            );
          },
        ),
      );
      if (!mounted || plan == null) return;
      _checkReplacementReady(target, targetWork, plan.document);
      final versions = target.applyReplacement(plan);
      _updateDesk(() {
        for (final change in plan.changes) {
          _refreshCommitted(
            change.id,
            versions[change.id]!,
            mapOffset: change.mapOffset,
          );
        }
      });
      say(
        l10nOf(context).msgReplaceCompleted(
          plan.changes.length,
          plan.count,
        ),
      );
    } on ReplacementBlocked catch (error) {
      if (mounted) say(localizeReplacementBlocked(l10nOf(context), error));
    } catch (_) {
      if (mounted) say(l10nOf(context).msgReplaceSaveFailed);
    }
  }

  Future<void> openManuscriptHistory() async {
    final current = editor;
    final targetWork = work;
    if (current == null || targetWork == null) return;
    final target = store;
    final document = current.id;
    final base = target.document(document)['rev'] as int;
    try {
      final selected = await showManuscriptHistory(
        context,
        target,
        document,
        base,
      );
      if (!mounted || selected == null) return;
      _checkReplacementReady(target, targetWork, document);
      final version = target.restoreManuscriptVersion(
        targetWork,
        document,
        base,
        selected,
      );
      _updateDesk(() => _refreshCommitted(document, version));
      say(l10nOf(context).msgRevisionRestored(selected));
    } on ReplacementBlocked catch (error) {
      if (mounted) say(localizeReplacementBlocked(l10nOf(context), error));
    } catch (_) {
      if (mounted) say(l10nOf(context).msgHistoryLoadOrRestoreFailed);
    }
  }

  Future<void> appearance() async {
    final l10n = l10nOf(context);
    final options = {
      ThemeMode.system: l10n.appearanceSystem,
      ThemeMode.light: l10n.appearanceLight,
      ThemeMode.dark: l10n.appearanceDark,
    };
    final next = await showDialog<ThemeMode>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.appearanceSettingsTitle),
        children: [
          for (final option in options.entries)
            ListTile(
              selected: widget.mode == option.key,
              leading: Icon(
                widget.mode == option.key
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(option.value),
              onTap: () => Navigator.pop(context, option.key),
            ),
        ],
      ),
    );
    if (next == null || !mounted) return;
    try {
      widget.changeTheme(next);
    } on FileSystemException {
      say(l10nOf(context).appearanceSaveFailed);
    }
  }

  Future<void> languageSettings() async {
    final changeLanguage = widget.changeLanguage;
    if (changeLanguage == null) return;
    final l10n = l10nOf(context);
    final options = [
      (AppLanguage.system, l10n.languageSystem, 'settings-language-system'),
      (AppLanguage.ja, l10n.languageJapanese, 'settings-language-ja'),
      (AppLanguage.en, l10n.languageEnglish, 'settings-language-en'),
      (
        AppLanguage.zhHant,
        l10n.languageTraditionalChinese,
        'settings-language-zh_Hant',
      ),
    ];
    final next = await showDialog<AppLanguage>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.languageSettingsTitle),
        children: [
          for (final (value, label, keyName) in options)
            ListTile(
              key: ValueKey(keyName),
              selected: widget.language == value,
              leading: Icon(
                widget.language == value
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(label),
              onTap: () => Navigator.pop(context, value),
            ),
        ],
      ),
    );
    if (next == null || !mounted) return;
    try {
      changeLanguage(next);
    } on FileSystemException {
      say(l10nOf(context).languageSaveFailed);
    }
  }

  Future<void> perform(Future<void> Function() action) async {
    if (busy) return;
    _updateDesk(() => busy = true);
    try {
      await action();
    } catch (error) {
      say(error.toString());
    } finally {
      if (mounted) _updateDesk(() => busy = false);
    }
  }

  List<RecordRow> visibleNodes() =>
      work == null ? [] : store.visibleManuscriptNodes(work!);

  void _openDocumentFind() {
    final id = _activeTab;
    if (id == null || busy || editor?.composing == true) return;
    if (_fieldKeys[id]?.currentState case final field?) {
      field.openFind();
    } else {
      _updateDesk(() {
        phoneTree = false;
        _referenceVisible = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _activeTab == id)
          _fieldKeys[id]?.currentState?.openFind();
      });
    }
  }

  String? _openSearchBody(String id) => _tabs[id]?.loaded?.controller.text;

  ManuscriptSearch _createWorkSearch() =>
      store.manuscriptSearch(work!, session: _openSearchBody);

  void _toggleWorkFind(bool show) {
    if (show && (editor?.composing == true || busy || work == null)) return;
    if (show && !_workFindVisible) {
      _workFindLeft = switch (_tabs[_activeTab]) {
        final tab? => (tab.id, tab.scroll),
        null => null,
      };
    }
    if (!show) _workFindKey.currentState?.cancel();
    _updateDesk(() => _workFindVisible = show);
  }

  bool _openSearchHit(SearchHit hit) {
    if (busy || editor?.composing == true || hit.work != work) return false;
    final id = hit.document.id;
    final body = store.searchableBody(hit.work, id, session: _openSearchBody);
    if (body == null ||
        !stillMatches(hit, (body: body, version: searchFingerprint(body)))) {
      say(l10nOf(context).msgBodyChangedAfterSearch);
      return false;
    }
    _openNavigationReference(id, _workFindLeft, hit: hit);
    return true;
  }

  _EditorTab _newTab(Store source, String id, {String? recovery}) {
    final tab = _EditorTab(
      source,
      id,
      _queueWorkspace,
      recovery: recovery,
      bodyChanged: _trackNavigableEdits,
    );
    tab.manuscript;
    return tab;
  }

  bool _keepTabs({Iterable<_EditorTab>? tabs, bool leaving = false}) {
    final sessions = (tabs ?? _tabs.values)
        .map((tab) => tab.loaded)
        .whereType<Manuscript>();
    if (leaving && sessions.any((item) => item.composing || item.saving)) {
      if (mounted) say(l10nOf(context).msgWaitImeOrSaveBeforeSwitch);
      return false;
    }
    var saved = true;
    for (final item in sessions) {
      if (!item.keep()) saved = false;
    }
    if (!saved && mounted) {
      say(l10nOf(context).msgDraftWriteErrorRescue);
    }
    return saved;
  }

  bool _keepActive() => _keepTabs(
    tabs: [if (_tabs[_activeTab] case final tab?) tab],
    leaving: true,
  );

  void _clearTabs() {
    _workspaceSave?.cancel();
    _workspaceSave = null;
    _bookmarks = null;
    _existingRecent?.releasePending();
    for (final tab in _tabs.values) {
      tab.dispose();
    }
    _tabs.clear();
    _fieldKeys.clear();
    _workFindKey.currentState?.cancel(repaint: false);
    _workFindKey = GlobalKey<WorkFindPanelState>();
    _workFindVisible = false;
    _workFindLeft = null;
    _activeTab = null;
    _referenceTabs.clear();
    _activeReference = null;
    _referenceVisible = false;
    _editorFraction = .57;
  }

  bool leaveEditor() {
    if (!_keepTabs(leaving: true)) return false;
    _flushWorkspace();
    _clearTabs();
    return true;
  }

  bool _remember(Store target, String? work, String? document) {
    try {
      target.setRecentDocument(work, document);
      return true;
    } catch (_) {
      if (mounted) say(l10nOf(context).msgOpenDocInfoWriteFailed);
      return false;
    }
  }

  void selectWork(String id) {
    if (work == id ||
        !_keepTabs(leaving: true) ||
        !_remember(store, id, null)) {
      return;
    }
    _flushWorkspace();
    _clearTabs();
    work = id;
    selected = null;
    phoneTree = true;
    expanded.clear();
    _restoreWorkspace();
    _queueWorkspace();
  }

  void _activateTab(String id, {bool showWriting = false}) {
    if (phoneTree || showWriting) _referenceVisible = false;
    _activeTab = id;
    selected = id;
    phoneTree = false;
  }

  void selectNode(RecordRow row, {String? recovery, bool showWriting = false}) {
    final id = row['id'] as String;
    if (row['kind'] != 'document') {
      _updateDesk(() => selected = id);
      return;
    }
    if (_activeTab == id && recovery == null) {
      _updateDesk(() {
        if (phoneTree || showWriting) _referenceVisible = false;
        phoneTree = false;
      });
      return;
    }
    final existing = _tabs[id];
    if (!_keepActive() ||
        (recovery != null &&
            existing != null &&
            id != _activeTab &&
            !_keepTabs(tabs: [existing], leaving: true))) {
      return;
    }
    try {
      final next = recovery == null
          ? existing ?? _newTab(store, id)
          : _newTab(store, id, recovery: recovery);
      next.manuscript;
      if (!_remember(store, work, id)) {
        if (next != existing) next.dispose();
        return;
      }
      if (existing != null && next != existing) existing.dispose();
      _updateDesk(() {
        _tabs[id] = next;
        _referenceTabs[id]?.closedEditorBody = null;
        _activateTab(id, showWriting: showWriting);
        if (recovery != null) {
          expanded.addAll(store.references.locate(id)?.ancestors ?? []);
        }
      });
    } catch (error) {
      say(error.toString());
    }
  }

  void _closeTab(String id) {
    final tab = _tabs[id]!;
    if (!_keepTabs(tabs: [tab], leaving: true)) return;
    final ids = _tabs.keys.toList();
    final index = ids.indexOf(id);
    ids.removeAt(index);
    final next = ids.isEmpty ? null : ids[index.clamp(0, ids.length - 1)];
    if (id == _activeTab && !_remember(store, work, next)) return;
    _updateDesk(() {
      if (_referenceTabs[id] case final reference?) {
        reference.closedEditorBody = tab.loaded?.controller.text;
      }
      _tabs.remove(id);
      _fieldKeys.remove(id);
      if (id == _activeTab) {
        _activeTab = next;
        selected = next;
      }
    });
    tab.dispose();
  }

  void _openReference(
    String id, {
    SearchHit? hit,
    bool temporaryHighlight = false,
  }) {
    final row = store.node(id);
    if (row == null ||
        row['work'] != work ||
        row['deleted'] != 0 ||
        row['kind'] != 'document') {
      return;
    }
    _updateDesk(() {
      final tab = _referenceTabs.putIfAbsent(id, _ReferenceTab.new);
      if (hit != null) {
        tab.closedEditorBody = null;
        tab.searchHit = hit;
        tab.temporaryHighlight = temporaryHighlight;
        tab.version++;
      }
      _activeReference = id;
      _referenceVisible = true;
      phoneTree = false;
    });
  }

  void _closeReference(String id) {
    final ids = _referenceTabs.keys.toList();
    final index = ids.indexOf(id);
    _referenceTabs.remove(id);
    if (_activeReference != id) return;
    ids.removeAt(index);
    _activeReference = ids.isEmpty ? null : ids[index.clamp(0, ids.length - 1)];
    if (_activeReference == null) _referenceVisible = false;
  }

  String _referenceBody(String id, _ReferenceTab tab) {
    if (tab.closedEditorBody case final body?) return body;
    final saved = store.document(id);
    final draft = store.pendingDraft(id, saved['rev'] as int);
    return (draft?['body'] ?? saved['body']) as String? ?? '';
  }

  void _toggleReference() {
    if (editor?.composing == true) {
      say(l10nOf(context).msgFinishImeBeforeSwitch);
      return;
    }
    if (_referenceVisible) {
      _updateDesk(() => _referenceVisible = false);
    } else if ((_activeReference ?? _activeTab) case final id?) {
      _openReference(id);
    }
  }

  void addInternalLink() {
    final current = editor;
    if (!busy && current != null) {
      ReferenceTools.addLink(context, current, say);
    }
  }

  void openInternalLink(ManuscriptReference requested) {
    if (busy) return;
    final l10n = l10nOf(context);
    final link = editor?.reference(requested.id);
    final target = link?.target;
    if (link == null ||
        target == null ||
        link.range.status != DecorationStatus.active ||
        editor?.composing == true) {
      say(l10n.msgCheckLinkSourceRange);
      return;
    }
    final destination = store.resolveTargetStore(target);
    if (destination == null) {
      say(
        target.project == null
            ? l10n.msgTargetProjectUnknown
            : l10n.msgTargetProjectUnregistered,
      );
      return;
    }
    jumpTo(target.document, anchor: target.anchor, destination: destination);
  }

  void openBacklink(Backlink backlink) {
    if (busy) return;
    final source = store.resolveTargetStore((
      document: backlink.document,
      anchor: null,
      project: backlink.project,
    ));
    if (source == null) {
      say(l10nOf(context).msgSourceProjectUnregistered);
      return;
    }
    jumpTo(backlink.document, incoming: backlink.link, destination: source);
  }

  bool jumpTo(
    String document, {
    String? anchor,
    ManuscriptReference? incoming,
    Store? destination,
    WritingPosition? writingPosition,
  }) {
    final l10n = l10nOf(context);
    final targetStore = destination ?? store;
    final location = targetStore.references.locate(document);
    if (location == null) {
      say(l10n.msgDocMissingOrTrashed);
      return false;
    }
    final nextWork = location.node['work'] as String;
    final changingWorkspace =
        !identical(store, targetStore) || work != nextWork;
    if (changingWorkspace
        ? !_keepTabs(leaving: true)
        : _activeTab != document && !_keepActive()) {
      return false;
    }
    final existing = changingWorkspace ? null : _tabs[document];
    _EditorTab? next;
    try {
      next = existing ?? _newTab(targetStore, document);
      final requestedId = anchor ?? incoming?.id;
      final item = requestedId == null
          ? null
          : next.manuscript.reference(requestedId);
      if (requestedId != null &&
          (item == null ||
              next.manuscript.composing ||
              (incoming == null
                  ? item.target != null
                  : item.target != incoming.target) ||
              item.range.status != DecorationStatus.active)) {
        say(
          item == null
              ? l10n.msgBrokenLinkDeleted
              : l10n.msgReferencePositionUncertain,
        );
        return false;
      }
      AnchoredRange? positionRange;
      if (writingPosition != null) {
        final manuscript = next.manuscript;
        final body = manuscript.controller.text;
        if (manuscript.composing || !writingPosition.matches(body)) {
          say(l10n.msgCheckPosition);
          return false;
        }
        positionRange = (
          start: writingPosition.start,
          end: writingPosition.end,
          anchor: body.substring(writingPosition.start, writingPosition.end),
          status: DecorationStatus.active,
        );
      }
      if (!_remember(targetStore, nextWork, document)) return false;
      if (changingWorkspace) _flushWorkspace();
      widget.library.activateProject(targetStore);
      if (changingWorkspace) {
        _clearTabs();
        expanded.clear();
      }
      work = nextWork;
      if (changingWorkspace) _restoreWorkspace();
      expanded.addAll(location.ancestors);
      _tabs[document] = next;
      _activateTab(
        document,
        showWriting: writingPosition != null && !_navigationCanSplit,
      );
      if (writingPosition != null) {
        next.manuscript.controller.selection = TextSelection.collapsed(
          offset: writingPosition.offset,
        );
      }
      next.manuscript.reveal(positionRange ?? item?.range);
      _updateDesk(() {});
      return true;
    } catch (error) {
      say(error.toString());
      return false;
    } finally {
      if (next != null && existing == null && _tabs[document] != next) {
        next.dispose();
      }
    }
  }

  Future<String?> ask(String label, {String initial = ''}) =>
      showDialog<String>(
        context: context,
        builder: (_) => NameDialog(label, initial),
      );

  Future<void> newWork() async {
    final name = await ask(l10nOf(context).deskNewWork);
    if (name == null) return;
    selectWork(store.createWork(name));
  }

  Future<void> addNode(bool folder) async {
    final l10n = l10nOf(context);
    final name = await ask(folder ? l10n.deskNewFolder : l10n.deskNewDocument);
    if (name == null || work == null) return;
    final current = visibleNodes()
        .where((row) => row['id'] == selected)
        .firstOrNull;
    final parent = current == null
        ? null
        : (current['kind'] == 'folder' ? current['id'] : current['parent'])
              as String?;
    final id = store.createNode(work!, parent, name, folder);
    if (parent != null) expanded.add(parent);
    selectNode(store.nodes(work!).firstWhere((row) => row['id'] == id));
  }

  Future<void> workAction(String action) async {
    if (work == null) return;
    final row = store.works().firstWhere((item) => item['id'] == work);
    if (action == 'rename') {
      final name = await ask(
        l10nOf(context).deskRenameWork,
        initial: row['name'] as String,
      );
      if (name != null) store.renameWork(work!, name);
    } else if (leaveEditor()) {
      store.trashWork(work!, true);
      work = null;
      selected = null;
      store.setSetting('work', '');
      store.setSetting('document', '');
      _loadRecent();
    }
  }

  Future<void> nodeAction(RecordRow row, String action) async {
    final l10n = l10nOf(context);
    final id = row['id'] as String;
    switch (action) {
      case 'reference':
        if (editor?.composing == true) {
          say(l10n.msgFinishImeBeforeSwitch);
          return;
        }
        _openReference(id);
      case 'rename':
        final name = await ask(
          l10n.commonRename,
          initial: row['name'] as String,
        );
        if (name != null) store.renameNode(id, name);
      case 'up':
        store.reorder(id, -1);
      case 'down':
        store.reorder(id, 1);
      case 'move':
        final parent = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(l10n.deskMoveDestination),
            children: [
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, ''),
                child: Text(l10n.commonWorkRoot),
              ),
              for (final folder in visibleNodes().where(
                (item) => item['kind'] == 'folder' && item['id'] != id,
              ))
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, folder['id']),
                  child: Text(folder['name'] as String),
                ),
            ],
          ),
        );
        if (parent != null) store.move(id, parent.isEmpty ? null : parent);
      case 'trash':
        if (!_keepTabs(leaving: true)) return;
        store.trashNode(id, true);
        _backlinksVersion++;
        final remaining = visibleNodes().map((row) => row['id']).toSet();
        for (final lost
            in _tabs.keys.where((id) => !remaining.contains(id)).toList()) {
          final tab = _tabs.remove(lost)!;
          _fieldKeys.remove(lost);
          tab.dispose();
        }
        final lostReferences = _referenceTabs.keys
            .where((id) => !remaining.contains(id))
            .toList();
        for (final id in lostReferences) {
          _closeReference(id);
        }
        expanded.removeWhere((id) => !remaining.contains(id));
        if (!_tabs.containsKey(_activeTab)) _activeTab = _tabs.keys.firstOrNull;
        if (!remaining.contains(selected)) selected = _activeTab;
        _remember(store, work, _activeTab);
    }
  }

  Map<String, GuiDocumentSnapshot> _captureAuthorGuiSnapshots() => {
    for (final entry in _tabs.entries)
      if (entry.value.loaded case final m?)
        entry.key: m.captureGuiSnapshot(),
  };

  void _handleAuthorReviewCommitted(List<AuthorActionResult> results) {
    for (final result in results) {
      final docId = result.targetDocumentId;
      if (docId != null && result.adoptedVersion != null) {
        _tabs[docId]?.loaded?.adoptAuthorReviewVersion(result.adoptedVersion!);
        final refTab = _referenceTabs[docId];
        if (refTab != null) {
          refTab.closedEditorBody = null;
          refTab.version++;
        }
      }
      if (result.trashedDocumentId case final trashed?) {
        final tab = _tabs.remove(trashed);
        _fieldKeys.remove(trashed);
        tab?.dispose();
        if (_referenceTabs.containsKey(trashed)) {
          _closeReference(trashed);
        }
        if (_activeTab == trashed) _activeTab = _tabs.keys.firstOrNull;
        if (selected == trashed) selected = _activeTab;
      }
      final createdOrRestored =
          result.createdDocumentId ?? result.restoredDocumentId;
      if (createdOrRestored != null) {
        final nodeRow = store.node(createdOrRestored);
        final parentId = nodeRow?['parent'] as String?;
        if (parentId != null) expanded.add(parentId);
      }
    }
    _backlinksVersion++;
    if (mounted) setState(() {});
  }

  Future<void> _openAuthorReview() async {
    if (busy || work == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AuthorReviewScreen(
          store: store,
          workId: work,
          captureGuiSnapshots: _captureAuthorGuiSnapshots,
          onAuthorCommitted: _handleAuthorReviewCommitted,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> trash() async {
    final l10n = l10nOf(context);
    await showDialog<void>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.dialogRestoreFromTrash),
        children: [
          for (final deletedWork in store.works().where(
            (row) => row['deleted'] == 1,
          ))
            SimpleDialogOption(
              onPressed: () {
                store.trashWork(deletedWork['id'] as String, false);
                Navigator.pop(context);
              },
              child: Text(
                l10n.trashWorkPrefix(deletedWork['name'] as String),
              ),
            ),
          if (work != null)
            for (final node
                in store.nodes(work!).where((row) => row['deleted'] == 1))
              SimpleDialogOption(
                onPressed: () {
                  try {
                    store.trashNode(node['id'] as String, false);
                    _backlinksVersion++;
                    Navigator.pop(context);
                  } catch (_) {
                    say(l10n.msgRestoreParentFolderFirst);
                  }
                },
                child: Text('${node['name']}'),
              ),
        ],
      ),
    );
  }

  Future<void> template() async {
    final changed = await showDialog<List<String>>(
      context: context,
      builder: (_) => TemplateDialog(store.template),
    );
    if (changed != null) store.setTemplate(changed);
  }

  Future<void> recovery() async {
    final l10n = l10nOf(context);
    final result = await showDialog<RecordRow>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.menuResumeFromDraft),
        children: [
          for (final row in store.drafts())
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, row),
              child: Text('${row['name']}  ·  rev ${row['base']}'),
            ),
        ],
      ),
    );
    if (result == null) return;
    final node = store.node(result['doc'] as String)!;
    final target = node['work'] as String;
    if (!store.works().any(
      (row) => row['id'] == target && row['deleted'] == 0,
    )) {
      say(l10n.msgRestoreWorkFirst);
      return;
    }
    if (work != target) {
      selectWork(target);
      if (work != target) return;
    }
    if (!visibleNodes().any((row) => row['id'] == node['id'])) {
      say(l10n.msgRestoreDocOrParentFirst);
      return;
    }
    selectNode(node, recovery: result['id'] as String);
  }

  Future<void> importLegacy() async {
    final input = await openFile();
    if (input == null) return;
    final source = await LegacySource.read(File(input.path));
    if (!mounted) return;
    final l10n = l10nOf(context);
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.menuImportLegacySqlite),
        content: SingleChildScrollView(
          child: Text(
            l10n.dialogImportLegacySummary(
              source.items.length,
              source.warnings.join('\n'),
              source.works.length,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.buttonImportAsCopy),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.buttonImportNormal),
          ),
        ],
      ),
    );
    if (choice == null) return;
    final importer = LegacyImporter(store);
    final request = importer.pendingRequest(source, copy: choice) ?? newId();
    final works = importer.run(source, request, copy: choice);
    final active = store
        .works()
        .where((row) => row['deleted'] == 0 && works.contains(row['id']))
        .firstOrNull;
    if (active != null) selectWork(active['id'] as String);
    if (mounted) say(l10nOf(context).msgImportResult(works.length));
  }

  Future<void> switchLibrary({bool restore = false}) async {
    if (!_keepTabs(leaving: true)) return;
    if (restore) {
      Future<bool> restoreFrom(File source) async {
        if (!mounted || !leaveEditor()) return false;
        try {
          await widget.library.restore(source);
          return true;
        } finally {
          if (mounted) _loadRecent();
        }
      }

      if (Platform.isAndroid) {
        await AndroidSaf.read(restoreFrom);
      } else {
        final source = await openFile();
        if (source != null) await restoreFrom(File(source.path));
      }
    } else {
      final l10n = l10nOf(context);
      final filename = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(l10n.libraryOpenTitle),
          children: [
            for (final name in widget.library.names)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, name),
                child: Text(name),
              ),
          ],
        ),
      );
      if (filename == null || !mounted || !leaveEditor()) return;
      try {
        await widget.library.open(filename);
      } finally {
        if (mounted) _loadRecent();
      }
    }
  }

  Future<File?> output(String suggested) async {
    if (Platform.isAndroid) {
      final exports = Directory.fromUri(
        widget.library.directory.uri.resolve('exports/'),
      );
      await exports.create(recursive: true);
      return File.fromUri(
        exports.uri.resolve(Uri.encodeComponent('出力-${newId()}-$suggested')),
      );
    }
    final location = await getSaveLocation(suggestedName: suggested);
    return location == null ? null : File(location.path);
  }

  Future<void> export() async {
    if (!_keepTabs(leaving: true)) return;
    final defaultDbName = l10nOf(context).defaultExportDbFilename;
    if (Platform.isAndroid) {
      final sent = await AndroidSaf.write(defaultDbName, store.export);
      if (sent && mounted) say(l10nOf(context).msgSqliteExportedAndroid);
      return;
    }
    final file = await output(defaultDbName);
    if (file == null) return;
    final extension = file.path.toLowerCase();
    if (!extension.endsWith('.db') && !extension.endsWith('.db.bak')) {
      throw FormatException(
        mounted ? l10nOf(context).msgSqliteExtRequired : '.db / .db.bak',
      );
    }
    await store.export(file);
    if (mounted) say(l10nOf(context).msgSqliteExportedPath(file.path));
  }

  Future<void> rescue() async {
    final content = editor?.controller.text;
    if (content == null) return;
    final file = await output(l10nOf(context).defaultRescueTxtFilename);
    if (file == null) return;
    await file.create(exclusive: true);
    await file.writeAsString(content, flush: true);
    if (mounted) say(l10nOf(context).msgTextRescuedPath(file.path));
  }

  Widget tree({required bool showWriting}) {
    final l10n = l10nOf(context);
    final nodes = visibleNodes();
    final rows = <Widget>[];
    final hidden = <String>{};
    final depths = <String, int>{};
    for (final row in nodes) {
      final id = row['id'] as String;
      final parent = row['parent'] as String?;
      if (parent != null &&
          (hidden.contains(parent) || !expanded.contains(parent))) {
        hidden.add(id);
        continue;
      }
      final depth = depths[id] = parent == null ? 0 : (depths[parent] ?? 0) + 1;
      final folder = row['kind'] == 'folder';
      rows.add(
        ListTile(
          key: ValueKey(('tree-node', id)),
          dense: true,
          selected: selected == id,
          contentPadding: EdgeInsets.only(
            left: 10 + 14.0 * depth.clamp(0, 8),
            right: 2,
          ),
          leading: folder
              ? IconButton(
                  tooltip: l10n.deskExpandCollapseTooltip,
                  onPressed: () => _updateDesk(() {
                    if (!expanded.add(id)) expanded.remove(id);
                  }),
                  icon: Icon(
                    expanded.contains(id)
                        ? Icons.expand_more
                        : Icons.chevron_right,
                  ),
                )
              : const Icon(Icons.description_outlined, size: 18),
          title: Text(
            row['name'] as String,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: busy ? null : () => selectNode(row, showWriting: showWriting),
          trailing: PopupMenuButton<String>(
            enabled: !busy,
            onSelected: (action) => perform(() => nodeAction(row, action)),
            itemBuilder: (_) => [
              if (!folder)
                PopupMenuItem(
                  value: 'reference',
                  child: Text(l10n.deskOpenInReference),
                ),
              PopupMenuItem(value: 'rename', child: Text(l10n.commonRename)),
              PopupMenuItem(value: 'move', child: Text(l10n.commonMove)),
              PopupMenuItem(value: 'up', child: Text(l10n.commonMoveUp)),
              PopupMenuItem(value: 'down', child: Text(l10n.commonMoveDown)),
              PopupMenuItem(
                value: 'trash',
                child: Text(l10n.commonMoveToTrash),
              ),
            ],
          ),
        ),
      );
    }
    final works = store.works().where((row) => row['deleted'] == 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: work,
                  hint: Text(l10n.deskSelectWorkHint),
                  items: [
                    for (final row in works)
                      DropdownMenuItem(
                        value: row['id'] as String,
                        child: Text(
                          row['name'] as String,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (id) {
                          if (id != null) perform(() async => selectWork(id));
                        },
                ),
              ),
              if (!widget.library.isProject)
                IconButton(
                  tooltip: l10n.deskNewWork,
                  onPressed: busy ? null : () => perform(newWork),
                  icon: const Icon(Icons.add),
                ),
              if (work != null)
                PopupMenuButton<String>(
                  enabled: !busy,
                  tooltip: l10n.deskWorkActionsTooltip,
                  onSelected: (action) => perform(() => workAction(action)),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'rename',
                      child: Text(l10n.deskRenameWork),
                    ),
                    if (!widget.library.isProject)
                      PopupMenuItem(
                        value: 'trash',
                        child: Text(l10n.deskTrashWork),
                      ),
                  ],
                ),
            ],
          ),
        ),
        if (work != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: busy ? null : () => perform(() => addNode(false)),
                  icon: const Icon(Icons.note_add_outlined),
                  label: Text(l10n.commonDocument),
                ),
                TextButton.icon(
                  onPressed: busy ? null : () => perform(() => addNode(true)),
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: Text(l10n.commonFolder),
                ),
              ],
            ),
          ),
        const Divider(height: 1),
        Expanded(child: ListView(children: rows)),
      ],
    );
  }

  Widget writing() {
    final l10n = l10nOf(context);
    final current = editor;
    if (current == null)
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.edit_note,
              size: 48,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              work != null
                  ? l10n.deskEmptySelectDocument
                  : widget.library.isProject
                  ? l10n.deskEmptyNoWorksInProject
                  : l10n.deskEmptyCreateWorkToStart,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (work == null && !widget.library.isProject)
              TextButton(
                onPressed: busy ? null : () => perform(newWork),
                child: Text(l10n.deskNewWork),
              ),
          ],
        ),
      );
    final documentTitle = store.node(current.id)!['name'] as String;
    final editorBody = Expanded(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: PageStorage(
              key: ValueKey(current),
              bucket: _tabs[current.id]!.viewport,
              child: KeyedSubtree(
                key: const PageStorageKey('writing-body'),
                child: ManuscriptField(
                  key: _fieldKeys.putIfAbsent(current.id, GlobalKey.new),
                  manuscript: current,
                  initialScroll: _tabs[current.id]!.scroll,
                  rememberScroll: (pixels) {
                    _tabs[current.id]?.scroll = pixels;
                    _queueWorkspace();
                  },
                  readOnly: busy,
                  onOpenLink: openInternalLink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return ListenableBuilder(
      listenable: current,
      child: editorBody,
      builder: (context, child) {
        final l10n = l10nOf(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    documentTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: busy || current.saving ? null : saveCurrent,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(l10n.commonSave),
                      ),
                      IconButton(
                        tooltip: 'Undo',
                        onPressed: busy || !current.canUndo
                            ? null
                            : current.undoEdit,
                        icon: const Icon(Icons.undo),
                      ),
                      IconButton(
                        tooltip: 'Redo',
                        onPressed: busy || !current.canRedo
                            ? null
                            : current.redoEdit,
                        icon: const Icon(Icons.redo),
                      ),
                      ReferenceTools(
                        key: ValueKey(current),
                        manuscript: current,
                        onOpen: openInternalLink,
                        askName: ask,
                        say: say,
                        enabled: !busy && !current.composing,
                      ),
                      BacklinksButton(
                        key: ValueKey((current.store.project, current.id)),
                        store: store,
                        document: current.id,
                        anchors: [
                          for (final item in current.references)
                            if (item.target == null) item,
                        ],
                        refreshToken: (
                          current.base,
                          current.references,
                          _backlinksVersion,
                        ),
                        onJump: openBacklink,
                        enabled: !busy,
                      ),
                      CachedCountText(
                        count: current.characterCount,
                        suffix: l10n.deskCharacterCountSuffix,
                      ),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          current.localizedStatus(l10n),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: current.failed
                              ? TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            child!,
          ],
        );
      },
    );
  }

  Widget _paneHeader(String name, {String? keyId, Widget? action}) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            key: ValueKey(('pane-heading', keyId ?? name)),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        ?action,
      ],
    ),
  );

  Widget _referenceToggle({required bool canSplit}) {
    final l10n = l10nOf(context);
    return IconButton(
      key: const ValueKey('toggle-reference'),
      tooltip: canSplit
          ? (_referenceVisible ? l10n.deskSplitClose : l10n.deskSplitOpen)
          : (_referenceVisible
                ? l10n.deskReturnToEditor
                : l10n.deskShowReference),
      isSelected: _referenceVisible,
      icon: Icon(
        canSplit
            ? Icons.vertical_split_outlined
            : (_referenceVisible
                  ? Icons.arrow_back
                  : Icons.chrome_reader_mode_outlined),
      ),
      onPressed: busy || (_activeTab == null && _activeReference == null)
          ? null
          : _toggleReference,
    );
  }

  Widget _tabStrip(Iterable<Widget> tabs) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(children: tabs.toList()),
  );

  Widget _tabButton({
    required String name,
    required Key key,
    required bool active,
    required String closeLabel,
    required VoidCallback activate,
    required VoidCallback close,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: active,
      child: Container(
        margin: const EdgeInsets.only(left: 4),
        color: active ? colors.secondaryContainer : null,
        child: Row(
          children: [
            TextButton(
              key: key,
              onPressed: busy ? null : activate,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            IconButton(
              tooltip: '$closeLabel · $name',
              icon: const Icon(Icons.close, size: 16),
              onPressed: busy ? null : close,
            ),
          ],
        ),
      ),
    );
  }

  Widget _writingPane({required bool canSplit}) {
    final l10n = l10nOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _paneHeader(
          l10n.commonEdit,
          keyId: '編集',
          action: _referenceToggle(canSplit: canSplit),
        ),
        if (_tabs.isNotEmpty)
          _tabStrip(
            _tabs.keys.map((id) {
              final row = store.node(id)!;
              return _tabButton(
                name: row['name'] as String,
                key: ValueKey(('editor-tab', id)),
                active: id == _activeTab,
                closeLabel: l10n.deskCloseTab,
                activate: () => selectNode(row, showWriting: !canSplit),
                close: () => _closeTab(id),
              );
            }),
          ),
        const Divider(height: 1),
        Expanded(child: writing()),
      ],
    );
  }

  Widget _referencePane(String active, {required bool canSplit}) {
    final l10n = l10nOf(context);
    final tab = _referenceTabs[active]!;
    final titles = {
      for (final id in _referenceTabs.keys)
        if (store.node(id) case final row? when row['deleted'] == 0)
          id: row['name'] as String,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _paneHeader(
          l10n.commonReference,
          keyId: '参照',
          action: canSplit ? null : _referenceToggle(canSplit: false),
        ),
        _tabStrip(
          titles.entries.map(
            (entry) => _tabButton(
              name: entry.value,
              key: ValueKey(('reference-tab', entry.key)),
              active: entry.key == active,
              closeLabel: l10n.deskCloseReferenceTab,
              activate: () => _updateDesk(() => _activeReference = entry.key),
              close: () => _updateDesk(() => _closeReference(entry.key)),
            ),
          ),
        ),
        const Divider(height: 1),
        if (titles[active] case final title?)
          Expanded(
            child: ManuscriptReferencePane(
              key: ObjectKey(tab),
              title: title,
              viewport: tab.viewport,
              onScroll: _queueWorkspace,
              version: tab.version,
              searchHit: tab.searchHit,
              temporaryHighlight: tab.temporaryHighlight,
              readBody: () => _referenceBody(active, tab),
              source: _tabs[active]?.loaded?.controller,
            ),
          ),
      ],
    );
  }

  Widget _editorArea() => LayoutBuilder(
    builder: (context, constraints) {
      final available = constraints.maxWidth - _splitDivider;
      final canSplit = _canSplit(constraints.maxWidth);
      final active = _referenceVisible ? _activeReference : null;
      final split = active != null && canSplit;
      double editorWidth() => (available * _editorFraction).clamp(
        _paneMinimum,
        available - _paneMinimum,
      );
      return Row(
        children: [
          if (canSplit || active == null)
            Expanded(
              key: const ValueKey('writing-pane'),
              child: _writingPane(canSplit: canSplit),
            ),
          if (split)
            MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                key: const ValueKey('editor-divider'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (event) => _updateDesk(() {
                  _editorFraction =
                      (editorWidth() + event.delta.dx).clamp(
                        _paneMinimum,
                        available - _paneMinimum,
                      ) /
                      available;
                }),
                child: const VerticalDivider(width: _splitDivider),
              ),
            ),
          if (active != null)
            SizedBox(
              width: split ? available - editorWidth() : constraints.maxWidth,
              child: _referencePane(active, canSplit: canSplit),
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(
        LogicalKeyboardKey.keyP,
        control: true,
        includeRepeats: false,
      ): () {
        if (!busy) _openTitlePalette();
      },
      const SingleActivator(
        LogicalKeyboardKey.f7,
        control: true,
        shift: true,
        includeRepeats: false,
      ): () {
        if (!busy) _moveRecent(1);
      },
      const SingleActivator(
        LogicalKeyboardKey.f8,
        control: true,
        shift: true,
        includeRepeats: false,
      ): () {
        if (!busy) _moveRecent(-1);
      },
      const SingleActivator(LogicalKeyboardKey.keyF, control: true):
          _openDocumentFind,
      const SingleActivator(LogicalKeyboardKey.f3): () =>
          _fieldKeys[_activeTab]?.currentState?.stepFind(1),
      const SingleActivator(LogicalKeyboardKey.f3, shift: true): () =>
          _fieldKeys[_activeTab]?.currentState?.stepFind(-1),
      const SingleActivator(
        LogicalKeyboardKey.keyS,
        control: true,
        includeRepeats: false,
      ): saveCurrent,
      const SingleActivator(
        LogicalKeyboardKey.keyK,
        control: true,
        includeRepeats: false,
      ): addInternalLink,
    },
    child: Focus(focusNode: _deskFocus, autofocus: true, child: buildDesk()),
  );

  Widget buildDesk() => LayoutBuilder(
    builder: (context, constraints) {
      final l10n = l10nOf(context);
      final wide = constraints.maxWidth >= 740;
      final splitFits = _canSplit(
        constraints.maxWidth - (wide ? _treeWidth + 1 : 0),
      );
      return PopScope(
        canPop: !Platform.isAndroid,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || !Platform.isAndroid || busy) return;
          if (!wide && !phoneTree) {
            if (_keepActive()) _updateDesk(() => phoneTree = true);
          } else if (widget.openProjectList case final open?) {
            if (leaveEditor()) open();
          } else if (_keepTabs(leaving: true)) {
            _flushWorkspace();
            SystemNavigator.pop();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              widget.library.isProject && work != null
                  ? l10n.deskEditingTitle(
                      store
                              .works()
                              .where((row) => row['id'] == work)
                              .firstOrNull?['name']
                          as String? ??
                          l10n.commonWork,
                    )
                  : (widget.title ?? l10n.appTitle),
              overflow: TextOverflow.ellipsis,
            ),
            leading: !wide && !phoneTree
                ? IconButton(
                    tooltip: l10n.deskDocumentListTooltip,
                    onPressed: () {
                      if (_keepActive()) _updateDesk(() => phoneTree = true);
                    },
                    icon: const Icon(Icons.arrow_back),
                  )
                : null,
            actions: [
              if (widget.openProjectList != null)
                IconButton(
                  tooltip: l10n.deskProjectListTooltip,
                  onPressed: busy
                      ? null
                      : () {
                          if (leaveEditor()) widget.openProjectList!();
                        },
                  icon: const Icon(Icons.folder_open_outlined),
                ),
              if (wide)
                IconButton(
                  tooltip: l10n.deskTitleSearchTooltip,
                  onPressed: busy || work == null ? null : _openTitlePalette,
                  icon: const Icon(Icons.find_in_page_outlined),
                ),
              IconButton(
                tooltip: l10n.deskWorkSearchTooltip,
                onPressed: busy || work == null
                    ? null
                    : () => _toggleWorkFind(!_workFindVisible),
                icon: const Icon(Icons.manage_search),
              ),
              IconButton(
                tooltip: l10n.deskDocFindTooltip,
                onPressed: busy || editor == null ? null : _openDocumentFind,
                icon: const Icon(Icons.search),
              ),
              IconButton(
                tooltip: l10n.deskAiProposalsTooltip,
                onPressed: busy || work == null ? null : _openAuthorReview,
                icon: const Icon(Icons.fact_check_outlined),
              ),
              IconButton(
                tooltip: l10n.deskReplaceTooltip,
                onPressed: busy || work == null ? null : replaceManuscripts,
                icon: const Icon(Icons.find_replace),
              ),
              if (wide && widget.changeLanguage != null)
                IconButton(
                  key: const ValueKey('desk-language-button'),
                  tooltip: l10n.languageSettingsTitle,
                  onPressed: busy ? null : languageSettings,
                  icon: const Icon(Icons.language),
                ),
              IconButton(
                tooltip: l10n.appearanceSettingsTitle,
                onPressed: busy ? null : appearance,
                icon: const Icon(Icons.contrast),
              ),
              PopupMenuButton<Future<void> Function()>(
                tooltip: l10n.settingsMenuTooltip,
                enabled: !busy,
                onSelected: perform,
                itemBuilder: (_) => [
                  if (widget.changeLanguage != null)
                    PopupMenuItem(
                      value: languageSettings,
                      child: Text(l10n.languageSettingsTitle),
                    ),
                  if (!widget.library.isProject) ...[
                    PopupMenuItem(
                      value: importLegacy,
                      child: Text(l10n.menuImportLegacySqlite),
                    ),
                    PopupMenuItem(
                      value: export,
                      child: Text(l10n.menuExportSqlite),
                    ),
                    PopupMenuItem(
                      value: () => switchLibrary(restore: true),
                      child: Text(l10n.menuRestoreExportedSqlite),
                    ),
                    PopupMenuItem(
                      value: () => switchLibrary(),
                      child: Text(l10n.menuSwitchLibrary),
                    ),
                  ],
                  PopupMenuItem(
                    value: template,
                    child: Text(l10n.menuEditDefaultCategories),
                  ),
                  if (!wide && work != null)
                    PopupMenuItem(
                      value: _openTitlePalette,
                      child: Text(l10n.deskTitleSearchTooltip),
                    ),
                  if (editor != null)
                    PopupMenuItem(
                      value: _addBookmark,
                      child: Text(l10n.menuAddBookmark),
                    ),
                  if (work != null)
                    PopupMenuItem(
                      value: _showBookmarks,
                      child: Text(l10n.menuBookmarkList),
                    ),
                  if (work != null) ...[
                    PopupMenuItem(
                      value: _previousEdit,
                      child: Text(l10n.menuPreviousEditPos),
                    ),
                    PopupMenuItem(
                      value: _nextEdit,
                      child: Text(l10n.menuNextEditPos),
                    ),
                    PopupMenuItem(
                      value: _showRecent,
                      child: Text(l10n.menuRecentEditPos),
                    ),
                  ],
                  PopupMenuItem(value: trash, child: Text(l10n.commonTrash)),
                  PopupMenuItem(
                    value: recovery,
                    child: Text(l10n.menuResumeFromDraft),
                  ),
                  if (editor != null)
                    PopupMenuItem(
                      value: openManuscriptHistory,
                      child: Text(l10n.menuDocumentHistory),
                    ),
                  if (editor != null)
                    PopupMenuItem(
                      value: rescue,
                      child: Text(l10n.menuRescueTextToTxt),
                    ),
                  PopupMenuItem(
                    value: () async {
                      store.checkIntegrity();
                      if (mounted) say(l10nOf(context).msgSqliteIntegrityPassed);
                    },
                    child: Text(l10n.menuCheckSqliteIntegrity),
                  ),
                ],
              ),
            ],
          ),
          body: Stack(
            fit: StackFit.expand,
            children: [
              Row(
                children: [
                  if (wide) ...[
                    SizedBox(
                      width: _treeWidth,
                      child: tree(showWriting: !splitFits),
                    ),
                    const VerticalDivider(width: 1),
                  ],
                  Expanded(
                    key: const ValueKey('workspace-body'),
                    child: !wide && phoneTree
                        ? tree(showWriting: true)
                        : _editorArea(),
                  ),
                ],
              ),
              if (work != null)
                Align(
                  alignment: Alignment.topLeft,
                  child: Visibility(
                    visible: _workFindVisible,
                    maintainState: true,
                    child: SizedBox(
                      width: 410,
                      height: 440,
                      child: WorkFindPanel(
                        key: _workFindKey,
                        createSearch: _createWorkSearch,
                        onOpen: _openSearchHit,
                        onClose: () => _toggleWorkFind(false),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
