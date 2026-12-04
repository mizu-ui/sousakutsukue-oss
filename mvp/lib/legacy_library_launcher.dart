import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import 'android_saf.dart';
import 'app_l10n.dart';
import 'library.dart';

class LegacyLibraryLauncher extends StatefulWidget {
  const LegacyLibraryLauncher(this.directory, this.buildEditor, {super.key});

  final Directory directory;
  final Widget Function(Library) buildEditor;

  @override
  State<LegacyLibraryLauncher> createState() => _LegacyLibraryLauncherState();
}

class _LegacyLibraryLauncherState extends State<LegacyLibraryLauncher> {
  Library? _library;
  Object? _failure;
  List<String> _names = const [];
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open({
    String? name,
    File? backup,
    bool create = false,
    bool catalog = false,
  }) async {
    try {
      final library = catalog
          ? await Library.recoverCatalog(widget.directory, name!)
          : await Library.start(
              widget.directory,
              recoverName: name,
              recoverBackup: backup,
              createRecovery: create,
            );
      if (!mounted) {
        library.close();
        return;
      }
      setState(() => _library = library);
    } catch (error) {
      if (!mounted) return;
      var candidates = <String>[];
      if (error is LibraryStartupFailure &&
          (error is LibraryCatalogFailure || !error.name.endsWith('.sqlite'))) {
        try {
          candidates = Library.namesIn(widget.directory);
        } on FileSystemException {
          // The original startup error remains visible.
        }
      }
      setState(() {
        _failure = error;
        _names = candidates;
        _busy = false;
      });
    }
  }

  Future<void> _choose(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _failure = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectCandidate(
    BuildContext context,
    String name,
    bool catalog,
  ) async {
    if (catalog) {
      final l10n = l10nOf(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.libraryReregisterTitle),
          content: Text(l10n.libraryReregisterBody(name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.libraryInspectAndReregister),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _open(name: name, catalog: catalog);
  }

  @override
  Widget build(BuildContext context) {
    final library = _library;
    if (library != null) return widget.buildEditor(library);
    final failure = _failure;
    final catalog =
        failure is LibraryCatalogFailure && failure.name == 'catalog.sqlite';
    final canRecover =
        failure is LibraryStartupFailure &&
        (catalog || !failure.name.endsWith('.sqlite'));
    return MaterialApp(
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      localeListResolutionCallback: (locales, _) =>
          resolveSystemLocale(locales),
      home: Scaffold(
        body: Builder(
          builder: (context) {
            final l10n = l10nOf(context);
            return SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (failure != null) ...[
                    Text(l10n.libraryOpenFailedTitle),
                    SelectableText(widget.directory.path),
                    SelectableText(failure.toString()),
                    if (canRecover) ...[
                      Text(l10n.libraryOpenFailedHint),
                      for (final name in _names)
                        ListTile(
                          enabled: !_busy,
                          title: Text(name),
                          onTap: _busy
                              ? null
                              : () => _choose(
                                  () => _selectCandidate(context, name, catalog),
                                ),
                        ),
                      if (!catalog) ...[
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _choose(() async {
                                  if (Platform.isAndroid) {
                                    await AndroidSaf.read((file) async {
                                      if (mounted) await _open(backup: file);
                                      return true;
                                    });
                                  } else {
                                    final backup = await openFile();
                                    if (backup != null && mounted) {
                                      await _open(backup: File(backup.path));
                                    }
                                  }
                                }),
                          child: Text(l10n.libraryRestoreFromBackup),
                        ),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _choose(() async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: Text(
                                        l10n.libraryCreateRecoveryTitle,
                                      ),
                                      content: Text(
                                        l10n.libraryCreateRecoveryBody,
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: Text(l10n.commonCancel),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: Text(
                                            l10n.libraryCreateWithNewName,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true && mounted)
                                    await _open(create: true);
                                }),
                          child: Text(l10n.libraryCreateRecoveryButton),
                        ),
                      ],
                    ],
                    TextButton(
                      onPressed: _busy ? null : () => _choose(() => _open()),
                      child: Text(l10n.commonRetry),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
