import 'dart:io';

import 'package:file_selector/file_selector.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:mvp/android_saf.dart';
import 'package:mvp/app_l10n.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/theme_preferences.dart';
import 'package:path_provider/path_provider.dart';

import 'project_ui_workspace.dart';
import 'src/sqlite_audit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    const name = String.fromEnvironment('PROJECT_VALIDATION_WORKSPACE');
    if (!RegExp(r'^[a-z0-9][a-z0-9_-]{0,11}$').hasMatch(name)) {
      throw StateError('PROJECT_VALIDATION_WORKSPACE must be specified.');
    }
    final support = await getApplicationSupportDirectory();
    support.createSync(recursive: true);
    final base = Directory.fromUri(support.uri.resolve('pui-v1/'));
    base.createSync();
    if (FileSystemEntity.typeSync(base.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError('Cannot open app validation workspace.');
    }
    final workspace = ProjectUiWorkspace.open(
      Directory.fromUri(base.uri.resolve('$name/')),
    );
    runApp(
      ProjectValidationApp(
        workspace,
        PlatformWorkspaceFiles(
          localePreferences: LocalePreferences(workspace.root),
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
        home: Scaffold(body: Center(child: Text('$error'))),
      ),
    );
  }
}

abstract interface class WorkspaceFiles {
  Future<T?> read<T>(Future<T> Function(File) consume, {bool zip = false});
  Future<bool> write(
    String filename,
    Future<EditorProjectExchange> Function() build,
  );
}

class PlatformWorkspaceFiles implements WorkspaceFiles {
  const PlatformWorkspaceFiles({this.localePreferences});
  final LocalePreferences? localePreferences;

  AppLocalizations _pickerL10n() => lookupAppLocalizations(
    resolveAppLocale(
      localePreferences?.read() ?? AppLanguage.system,
      WidgetsBinding.instance.platformDispatcher.locales,
    ),
  );

  @override
  Future<T?> read<T>(
    Future<T> Function(File) consume, {
    bool zip = false,
  }) async {
    if (Platform.isAndroid) return AndroidSaf.read(consume, zip: zip);
    final l10n = _pickerL10n();
    final selected = await openFile(
      acceptedTypeGroups: zip
          ? [
              XTypeGroup(label: l10n.projectFileTypeZip, extensions: ['zip']),
            ]
          : [
              XTypeGroup(
                label: l10n.projectFileTypeLegacySqlite,
                extensions: ['db', 'sqlite', 'sqlite3', 'bak'],
              ),
            ],
    );
    return selected == null ? null : consume(File(selected.path));
  }

  @override
  Future<bool> write(
    String filename,
    Future<EditorProjectExchange> Function() build,
  ) async {
    if (Platform.isAndroid) {
      return AndroidSaf.write(filename, (scratch) async {
        final archive = await build();
        await scratch.writeAsBytes(archive.bytes, flush: true);
      }, zip: true);
    }
    final l10n = _pickerL10n();
    final target = await getSaveLocation(
      suggestedName: filename,
      acceptedTypeGroups: [
        XTypeGroup(label: l10n.projectFileTypeZip, extensions: ['zip']),
      ],
    );
    if (target == null) return false;
    await writeWindowsProjectExchange(await build(), File(target.path));
    return true;
  }
}

class ProjectValidationApp extends StatefulWidget {
  const ProjectValidationApp(
    this.workspace,
    this.files, {
    this.title,
    this.evaluation = false,
    super.key,
  });
  final ProjectUiWorkspace workspace;
  final WorkspaceFiles files;
  final String? title;
  final bool evaluation;

  @override
  State<ProjectValidationApp> createState() => _ProjectValidationAppState();
}

class _ProjectValidationAppState extends State<ProjectValidationApp> {
  WorkspaceCatalog? catalog;
  Library? library;
  bool busy = false;
  String? notice;
  bool noticeIsError = false;
  late final preferences = ThemePreferences(widget.workspace.root);
  late final localePreferences = LocalePreferences(widget.workspace.root);
  late ThemeMode themeMode = preferences.read();
  late AppLanguage language = localePreferences.read();

  @override
  void initState() {
    super.initState();
    _perform(() async {
      final initial = await widget.workspace.scan();
      if (!mounted) return;
      catalog = initial;
      final id = initial.active;
      if (id != null) await _open(id);
    });
  }

  AppLocalizations _currentL10n() => lookupAppLocalizations(
    resolveAppLocale(
      language,
      WidgetsBinding.instance.platformDispatcher.locales,
    ),
  );

  void _changeLanguage(AppLanguage next) {
    if (next == language) return;
    localePreferences.write(next);
    setState(() => language = next);
  }

  Future<void> _showLanguageDialog(BuildContext context) async {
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
              selected: language == value,
              leading: Icon(
                language == value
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
      _changeLanguage(next);
    } on FileSystemException {
      setState(() {
        notice = l10n.languageSaveFailed;
        noticeIsError = true;
      });
    }
  }

  Future<void> _perform(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = null;
      noticeIsError = false;
    });
    try {
      await work();
    } catch (error) {
      if (mounted) {
        setState(() {
          notice = _message(error, _currentL10n());
          noticeIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _message(Object error, AppLocalizations l10n) => switch (error) {
    ProjectNameValidationException(kind: ProjectNameError.empty) =>
      l10n.projectErrNameEmpty,
    ProjectNameValidationException(kind: ProjectNameError.tooLong) =>
      l10n.projectErrNameTooLong,
    ProjectNameValidationException(kind: ProjectNameError.controlChars) =>
      l10n.projectErrNameControlChars,
    ExchangeException(
      code: 'exchange_uuid_collision' || 'unified_work_collision',
    ) =>
      l10n.projectErrConflictSameId,
    ExchangeException(code: 'exchange_output_exists') =>
      l10n.projectErrOutputExists,
    ExchangeException(code: 'invalid_active_range') =>
      l10n.projectErrInvalidActiveRange,
    ExchangeException(code: final code) => l10n.projectErrProcessFile(code),
    FileSystemException(message: final message) =>
      l10n.projectErrFileAccess(message),
    FormatException(message: final message) => message,
    _ => error.toString(),
  };

  void _show(Library next) {
    if (!mounted) {
      next.close();
      return;
    }
    setState(() => library = next);
  }

  Future<void> _open(String id) async =>
      _show(await widget.workspace.openProject(id));

  void _returnToList() {
    final previous = library;
    setState(() => library = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _perform(() async {
        if (previous != null && !previous.isProject) {
          await previous.directory.delete(recursive: true);
        }
        await _refresh();
      });
    });
  }

  Future<void> _refresh() async {
    final found = await widget.workspace.scan();
    if (mounted) setState(() => catalog = found);
  }

  Future<void> _input(BuildContext context, WorkspaceInput expected) async {
    final l10n = l10nOf(context);
    try {
      await widget.files.read((file) async {
        final kind = await inspectWorkspaceInput(file);
        if (kind != expected) {
          throw FormatException(
            expected == WorkspaceInput.zip
                ? l10n.projectErrSelectZip
                : l10n.projectErrSelectLegacySqlite,
          );
        }
        if (!context.mounted) return false;
        if (kind == WorkspaceInput.zip) {
          final imported = await widget.workspace.importZip(file);
          notice = imported
              ? l10n.projectNoticeZipImported
              : l10n.projectNoticeZipAlreadyRegistered;
        } else {
          final preview = await widget.workspace.preview(file);
          if (!context.mounted) return false;
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (_) => _MigrationDialog(preview),
          );
          if (confirmed != true) return false;
          await widget.workspace.migrate(preview);
          notice = l10n.projectNoticeAllWorksMigrated;
        }
        return true;
      }, zip: expected == WorkspaceInput.zip);
    } finally {
      await _refresh();
    }
  }

  Future<void> _createProject(BuildContext context) async {
    final l10n = l10nOf(context);
    final entered = await showDialog<String>(
      context: context,
      builder: (_) => _ProjectNameDialog(
        title: l10n.projectCreateTitle,
        description: l10n.projectCreateDescription,
        actionLabel: l10n.projectCreateAction,
      ),
    );
    if (entered == null || !mounted) return;
    await _perform(() async {
      await widget.workspace.createProject(entered);
      await _refresh();
      notice = l10n.projectNoticeCreated(entered);
    });
  }

  Future<void> _renameProject(
    BuildContext context,
    WorkspaceProject item,
  ) async {
    final l10n = l10nOf(context);
    final entered = await showDialog<String>(
      context: context,
      builder: (_) => _ProjectNameDialog(
        title: l10n.projectRenameTitle,
        description: l10n.projectRenameDescription,
        actionLabel: l10n.projectRenameAction,
        initialValue: item.record.name,
      ),
    );
    if (entered == null || !mounted) return;
    await _perform(() async {
      await widget.workspace.renameProject(item.record.project, entered);
      await _refresh();
      notice = l10n.projectNoticeRenamed(entered);
    });
  }

  Future<void> _unregisterProject(
    BuildContext context,
    WorkspaceProject item,
  ) async {
    final l10n = l10nOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.projectUnregisterTitle),
        content: Text(l10n.projectUnregisterBody(item.record.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.projectUnregisterAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _perform(() async {
      await widget.workspace.unregisterProject(item.record.project);
      await _refresh();
      notice = l10n.projectNoticeUnregistered(item.record.name);
    });
  }

  Future<void> _deleteProject(
    BuildContext context,
    WorkspaceProject item,
  ) async {
    final l10n = l10nOf(context);
    var draftCount = 0;
    try {
      draftCount = widget.workspace.projectDraftCount(item);
    } catch (_) {
      draftCount = 0;
    }
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.projectDeleteTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.projectDeleteBody(item.record.name)),
            if (draftCount > 0) ...[
              const SizedBox(height: 12),
              Text(
                l10n.projectDeleteDraftWarning(draftCount),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.projectDeleteAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _perform(() async {
      await widget.workspace.trashProject(item.record.project);
      await _refresh();
      notice = l10n.projectNoticeDeleted(item.record.name);
    });
  }

  Future<void> _showUnregisteredDialog(
    BuildContext context,
    Map<String, WorkspaceProject> items,
  ) async {
    final l10n = l10nOf(context);
    final selectedId = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.projectUnregisteredListTitle),
        content: SizedBox(
          width: 420,
          child: items.isEmpty
              ? Text(l10n.projectUnregisteredListEmpty)
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final item in items.values)
                        ListTile(
                          title: Text(item.record.name),
                          subtitle: Text(
                            item.record.project,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: () =>
                                Navigator.pop(context, item.record.project),
                            child: Text(l10n.projectReregisterAction),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonClose),
          ),
        ],
      ),
    );
    if (selectedId == null || !mounted) return;
    final target = items[selectedId];
    await _perform(() async {
      await widget.workspace.reregisterProject(selectedId);
      await _refresh();
      notice = l10n.projectNoticeReregistered(target?.record.name ?? selectedId);
    });
  }

  Future<void> _showTrashDialog(
    BuildContext context,
    Map<String, TrashedWorkspaceProject> items,
  ) async {
    final l10n = l10nOf(context);
    final selectedId = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.projectTrashListTitle),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.projectTrashListNote),
              const SizedBox(height: 12),
              if (items.isEmpty)
                Text(l10n.projectTrashListEmpty)
              else
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final entry in items.values)
                          ListTile(
                            title: Text(entry.project.record.name),
                            subtitle: Text(
                              entry.project.record.project,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: FilledButton.tonal(
                              onPressed: () => Navigator.pop(
                                context,
                                entry.project.record.project,
                              ),
                              child: Text(l10n.projectRestoreAction),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonClose),
          ),
        ],
      ),
    );
    if (selectedId == null || !mounted) return;
    final target = items[selectedId];
    await _perform(() async {
      await widget.workspace.restoreProject(selectedId);
      await _refresh();
      notice = l10n.projectNoticeRestored(
        target?.project.record.name ?? selectedId,
      );
    });
  }

  Future<void> _oldCopy(BuildContext context) async {
    final l10n = l10nOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.projectInspectLegacyTitle),
        content: Text(l10n.projectInspectLegacyBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.projectSelectLegacySqliteButton),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await widget.files.read((file) async {
        if (await inspectWorkspaceInput(file) != WorkspaceInput.legacy) {
          throw FormatException(l10n.projectErrMustBeLegacySqlite);
        }
        _show(await widget.workspace.openLegacyCopy(file));
        return true;
      });
    }
  }

  String _resolvedTitle(AppLocalizations l10n) =>
      widget.title ??
      (widget.evaluation
          ? l10n.appEvaluationTitle
          : l10n.appProjectValidationTitle);

  @override
  Widget build(BuildContext context) {
    final selected = library;
    if (selected != null) {
      return NovelApp(
        selected,
        preferences: preferences,
        localePreferences: localePreferences,
        onThemeChanged: (next) {
          if (mounted) setState(() => themeMode = next);
        },
        onLanguageChanged: (next) {
          if (mounted) setState(() => language = next);
        },
        openProjectList: _returnToList,
        title: widget.title,
      );
    }
    return MaterialApp(
      onGenerateTitle: (context) => _resolvedTitle(l10nOf(context)),
      debugShowCheckedModeBanner: false,
      theme: NovelApp.lightTheme,
      darkTheme: NovelApp.darkTheme,
      themeMode: themeMode,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      locale: language.explicitLocale,
      localeListResolutionCallback: (locales, _) =>
          resolveAppLocale(language, locales),
      home: Builder(builder: (context) => _list(context)),
    );
  }

  Widget _list(BuildContext context) {
    final l10n = l10nOf(context);
    final found = catalog;
    final names = <String, List<String>>{};
    for (final item in found?.projects.values ?? const <WorkspaceProject>[]) {
      names.putIfAbsent(item.record.name, () => []).add(item.record.project);
    }
    for (final ids in names.values) {
      ids.sort();
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.projectListTitle),
        actions: [
          IconButton(
            key: const ValueKey('project-language-button'),
            tooltip: l10n.languageSettingsTitle,
            icon: const Icon(Icons.language),
            onPressed: busy ? null : () => _showLanguageDialog(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(_resolvedTitle(l10n)),
          Text(l10n.projectEvalSampleHint),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('project-create-button'),
                onPressed: busy ? null : () => _createProject(context),
                icon: const Icon(Icons.add),
                label: Text(l10n.projectCreateNewButton),
              ),
              FilledButton.tonal(
                onPressed: busy
                    ? null
                    : () => _perform(
                        () => _input(context, WorkspaceInput.legacy),
                      ),
                child: Text(l10n.projectMigrateFromLegacy),
              ),
              FilledButton.tonal(
                onPressed: busy
                    ? null
                    : () => _perform(() => _input(context, WorkspaceInput.zip)),
                child: Text(l10n.projectImportZip),
              ),
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => _perform(() => _oldCopy(context)),
                child: Text(l10n.projectInspectPreservedLegacy),
              ),
              TextButton(
                onPressed: busy ? null : () => _perform(_refresh),
                child: Text(l10n.projectReinspectList),
              ),
              if (found != null && found.unregistered.isNotEmpty)
                OutlinedButton.icon(
                  key: const ValueKey('project-unregistered-button'),
                  onPressed: busy
                      ? null
                      : () => _showUnregisteredDialog(
                          context,
                          found.unregistered,
                        ),
                  icon: const Icon(Icons.link_off_outlined),
                  label: Text(
                    l10n.projectUnregisteredListButton(
                      found.unregistered.length,
                    ),
                  ),
                ),
              if (found != null && found.trashed.isNotEmpty)
                OutlinedButton.icon(
                  key: const ValueKey('project-trash-button'),
                  onPressed: busy
                      ? null
                      : () => _showTrashDialog(context, found.trashed),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l10n.projectTrashListButton(found.trashed.length)),
                ),
            ],
          ),
          if (busy)
            Text(l10n.commonProcessing, key: const ValueKey('workspace-busy')),
          if (notice != null)
            Card(
              key: ValueKey(
                noticeIsError ? 'workspace-notice-error' : 'workspace-notice',
              ),
              color: noticeIsError
                  ? Theme.of(context).colorScheme.errorContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              margin: const EdgeInsets.symmetric(vertical: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      noticeIsError ? Icons.error_outline : Icons.info_outline,
                      color: noticeIsError
                          ? Theme.of(context).colorScheme.onErrorContainer
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SelectionArea(
                        child: Text(
                          notice!,
                          semanticsLabel: notice,
                          style: TextStyle(
                            color: noticeIsError
                                ? Theme.of(context).colorScheme.onErrorContainer
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (found != null && found.pending != 0)
            Text(l10n.projectPendingMigrations(found.pending)),
          if (found != null && found.projects.isEmpty)
            Text(l10n.projectEmptyList),
          if (found != null)
            for (final item in found.projects.values)
              _row(context, item, found.active, names[item.record.name]!),
          if (found != null && found.rejected.isNotEmpty) ...[
            const Divider(),
            Text(l10n.projectRejectedHeader),
            for (final issue in found.rejected.entries)
              Text('${issue.key}  ${issue.value}'),
          ],
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    WorkspaceProject item,
    String? active,
    List<String> sameName,
  ) {
    final l10n = l10nOf(context);
    final record = item.record;
    final id = record.project;
    return Card(
      child: ListTile(
        key: ValueKey(id),
        selected: active == id,
        title: Text(
          '${l10n.projectItemTitle(record.name)}'
          '${sameName.length == 1 ? '' : l10n.projectDuplicateSuffix(sameName.indexOf(id) + 1)}',
        ),
        subtitle: Text(
          l10n.projectItemSubtitle(
            record.name,
            active == id
                ? l10n.projectStatusSelected
                : l10n.projectStatusRegistered,
          ),
          maxLines: 2,
        ),
        onTap: busy ? null : () => _perform(() => _open(id)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l10n.projectDetailsTooltip,
              icon: const Icon(Icons.info_outline),
              onPressed: busy
                  ? null
                  : () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(record.name),
                        content: SelectableText(
                          l10n.projectDetailsBody(
                            id,
                            item.root.path,
                            record.work,
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(l10n.commonClose),
                          ),
                        ],
                      ),
                    ),
            ),
            IconButton(
              tooltip: l10n.projectExportZipTooltip,
              icon: const Icon(Icons.file_download_outlined),
              onPressed: busy
                  ? null
                  : () => _perform(() async {
                      final written = await widget.files.write(
                        'project-$id.zip',
                        () => widget.workspace.exportZip(id),
                      );
                      if (written) notice = l10n.projectNoticeZipExported;
                    }),
            ),
            PopupMenuButton<_ProjectRowAction>(
              key: ValueKey('project-menu-$id'),
              tooltip: l10n.projectMenuTooltip,
              enabled: !busy,
              onSelected: (action) {
                switch (action) {
                  case _ProjectRowAction.rename:
                    _renameProject(context, item);
                  case _ProjectRowAction.unregister:
                    _unregisterProject(context, item);
                  case _ProjectRowAction.delete:
                    _deleteProject(context, item);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: _ProjectRowAction.rename,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(l10n.projectActionRename),
                  ),
                ),
                PopupMenuItem(
                  value: _ProjectRowAction.unregister,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.link_off_outlined),
                    title: Text(l10n.projectActionUnregister),
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: _ProjectRowAction.delete,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.delete_outline,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    title: Text(
                      l10n.projectActionDelete,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _ProjectRowAction { rename, unregister, delete }

class _ProjectNameDialog extends StatefulWidget {
  const _ProjectNameDialog({
    required this.title,
    required this.description,
    required this.actionLabel,
    this.initialValue = '',
  });

  final String title;
  final String description;
  final String actionLabel;
  final String initialValue;

  @override
  State<_ProjectNameDialog> createState() => _ProjectNameDialogState();
}

class _ProjectNameDialogState extends State<_ProjectNameDialog> {
  late final _controller = TextEditingController(text: widget.initialValue);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = l10nOf(context);
    try {
      final valid = validateProjectName(_controller.text);
      Navigator.pop(context, valid);
    } on ProjectNameValidationException catch (e) {
      setState(() {
        _error = switch (e.kind) {
          ProjectNameError.empty => l10n.projectErrNameEmpty,
          ProjectNameError.tooLong => l10n.projectErrNameTooLong,
          ProjectNameError.controlChars => l10n.projectErrNameControlChars,
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.description),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('project-name-input'),
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.projectNameFieldLabel,
                hintText: l10n.projectNameFieldHint,
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('project-name-submit'),
          onPressed: _submit,
          child: Text(widget.actionLabel),
        ),
      ],
    );
  }
}

class _MigrationDialog extends StatelessWidget {
  const _MigrationDialog(this.preview);
  final LegacyPreview preview;

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    final direct = preview.direct;
    final plan = direct == null ? preview.plan : null;
    final inventory = plan?.inventory;
    final allowed = direct != null
        ? direct.works > 0
        : plan!.passed && plan.projects.isNotEmpty;
    final mib = (preview.estimatedTemporaryBytes / (1024 * 1024)).ceil();
    return AlertDialog(
      title: Text(l10n.projectMigrationPreviewTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (direct != null) ...[
              Text(l10n.projectLegacyNovelAppDesc),
              Text(
                l10n.projectDirectMigrationCounts(
                  direct.documents,
                  direct.works,
                ),
              ),
              Text(l10n.projectDirectMigrationPreserve),
              Text(l10n.projectDirectMigrationMetadata(direct.metadata)),
              Text(l10n.projectDirectMigrationDedup),
              for (final warning in direct.warnings) Text(warning),
              if (direct.works == 0) Text(l10n.projectNoWorksToMigrate),
            ],
            if (plan != null && inventory != null) ...[
              Text(
                l10n.projectSqliteFormatHeader(
                  inventory.applicationId ?? l10n.commonUnknown,
                  inventory.applicationId == 0x4e4f564c
                      ? l10n.projectLegacyDeskSqlite
                      : 'SQLite',
                  inventory.schemaVersion ?? l10n.commonUnknown,
                ),
              ),
              if (!plan.passed) Text(l10n.projectCannotMigrateInvalid),
              Text(
                l10n.projectLegacyCounts(
                  inventory.counts["documents"] ?? 0,
                  inventory.counts["drafts"] ?? 0,
                  inventory.counts["revisions"] ?? 0,
                  inventory.counts["works"] ?? 0,
                ),
              ),
              Text(
                l10n.projectCrossRefCounts(
                  plan.crossProjectReferences,
                  plan.unresolvedReferences,
                ),
              ),
              for (final work in plan.workNames.entries)
                Text(
                  l10n.projectWorkMigrationEntry(
                    work.key,
                    work.value,
                    plan.projects.containsKey(work.key)
                        ? l10n.projectWorkRegisterSeparate
                        : l10n.projectWorkDestinationUnset,
                  ),
                ),
              for (final issue in inventory.issues)
                Text(l10n.projectIssueCheck(issue.code)),
              for (final issue in plan.issues)
                Text(l10n.projectIssueMigration(issue.code)),
            ],
            Text(l10n.projectTempSpaceEstimate(mib)),
            if (allowed) Text(l10n.projectMigrationNonDestructiveNote),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: allowed ? () => Navigator.pop(context, true) : null,
          child: Text(l10n.projectMigrateAllButton),
        ),
      ],
    );
  }
}
