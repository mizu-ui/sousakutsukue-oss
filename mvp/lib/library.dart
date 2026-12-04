import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'ai_proposal_schema.dart';
import 'author_review_schema.dart';
import 'exclusive_file.dart';
import 'legacy.dart';
import 'sqlite_open.dart';
import 'store.dart';

part 'legacy_catalog.dart';

const defaultLibraryName = '執筆.db';

class LibraryStartupFailure implements Exception {
  LibraryStartupFailure(this.directory, this.name, this.cause);
  final Directory directory;
  final String name;
  final Object cause;

  @override
  String toString() => '$name を開けませんでした。\n$cause';
}

class Library {
  Library._(this.directory, this._index, this._checkpoint)
    : onProjectActivated = null;

  static Future<Library> start(
    Directory directory, {
    String? recoverName,
    File? recoverBackup,
    bool createRecovery = false,
    void Function(LibraryWritePoint)? checkpoint,
  }) async {
    if ([
          recoverName != null,
          recoverBackup != null,
          createRecovery,
        ].where((selected) => selected).length >
        1) {
      throw ArgumentError('復旧方法を一つ選んでください。');
    }
    directory.createSync(recursive: true);
    final index = _openCatalog(directory);
    final library = Library._(directory, index, checkpoint);
    Store? next;
    var attempted = 'catalog.sqlite';
    try {
      final previous = library._activeName;
      attempted = recoverName ?? previous ?? defaultLibraryName;
      final String selected;
      final bool create;
      if (recoverBackup != null) {
        selected = await library._restoreCopy(recoverBackup);
        create = false;
      } else if (createRecovery) {
        (selected, create) = ('執筆-復旧-${newId()}.db', true);
      } else {
        library.validateName(attempted);
        final defaultMissing =
            previous == null &&
            recoverName == null &&
            FileSystemEntity.typeSync(
                  library.at(attempted).path,
                  followLinks: false,
                ) ==
                FileSystemEntityType.notFound;
        if (previous == null &&
            recoverName == null &&
            library.names.any((name) => name != defaultLibraryName)) {
          if (!defaultMissing) Store.inspectLibrary(library.at(attempted));
          throw const FormatException('選択が記録されていません。使用するライブラリを選んでください。');
        }
        create = defaultMissing;
        selected = create
            ? defaultLibraryName
            : await library._workingName(attempted);
      }
      next = Store.open(
        library.at(selected).path,
        create: create,
        checkpoint: checkpoint,
      );
      library._register(selected, previous);
      library.store = next;
      library.filename = selected;
      if (selected != previous) checkpoint?.call(LibraryWritePoint.afterActive);
      return library;
    } catch (error) {
      next?.close();
      index.close();
      throw LibraryStartupFailure(directory, attempted, error);
    }
  }

  static Future<Library> recoverCatalog(
    Directory directory,
    String name, {
    void Function(LibraryWritePoint)? checkpoint,
  }) => _rebuildLegacyCatalog(directory, name, checkpoint);

  /// An explicit integration-only entry point. Normal main() uses start().
  Library.editorProject(
    this.directory,
    this._projectScope,
    String project, {
    this.onProjectActivated,
  }) : _index = null,
       _checkpoint = null {
    final initial = _projectScope?.find(project);
    if (initial == null) throw StateError('プロジェクトが登録されていません。');
    store = initial;
    filename = project;
  }

  ProjectStoreScope? _projectScope;
  final void Function(String)? onProjectActivated;
  bool get isProject => _projectScope != null;
  void activateProject(Store destination) {
    if (identical(store, destination)) return;
    if (_projectScope?.find(destination.project) != destination) {
      throw StateError('プロジェクトが登録されていません。');
    }
    onProjectActivated?.call(destination.project!);
    store = destination;
    filename = destination.project!;
  }

  final Directory directory;
  final Database? _index;
  final void Function(LibraryWritePoint)? _checkpoint;
  bool _closed = false;
  late Store store;
  late String filename;

  File at(String name) =>
      File.fromUri(directory.uri.resolve(Uri.encodeComponent(name)));

  void validateName(String name) {
    if (!name.endsWith('.db') ||
        name.contains(RegExp(r'[/\\:*?"<>|\x00-\x1f]')) ||
        name == '.db' ||
        (Platform.isWindows &&
            RegExp(
              r'^(CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])(?:\.|$)',
              caseSensitive: false,
            ).hasMatch(name))) {
      throw const FormatException('無効なライブラリ名です。');
    }
  }

  List<String> get names => namesIn(directory);

  static List<String> namesIn(Directory directory) =>
      directory
          .listSync(followLinks: false)
          .whereType<File>()
          .map((entry) => entry.uri.pathSegments.last)
          .where((name) => name.endsWith('.db'))
          .toList()
        ..sort();

  String? get _activeName =>
      _index!
              .select('SELECT name FROM active WHERE slot=1')
              .firstOrNull?['name']
          as String?;

  void _requireLegacySession() {
    if (isProject || _closed) throw StateError('このセッションでは利用できません。');
  }

  Future<String> _workingName(String name) async {
    final source = at(name);
    final version = Store.inspectLibrary(source);
    if (version == schemaVersion ||
        version == legacyProposalSchemaVersion ||
        version == legacyAuthorReviewSchemaVersion) {
      return name;
    }

    final converted = '変換-${newId()}.db';
    await Store.restore(source, at(converted), checkpoint: _checkpoint);
    return converted;
  }

  Future<String> _restoreCopy(File input) async {
    requireStandalone(input);
    final name = '復元-${newId()}.db';
    await Store.restore(input, at(name), checkpoint: _checkpoint);
    return name;
  }

  void _register(String name, String? expected) {
    atomic(_index!, () {
      if (_activeName != expected) {
        throw StateError('別のセッションが選択を変更しました。再起動して確認してください。');
      }
      if (name == expected) return;
      _checkpoint?.call(LibraryWritePoint.beforeActive);
      _index.execute(
        'INSERT INTO active VALUES(1,?) ON CONFLICT(slot) DO UPDATE SET name=excluded.name',
        [name],
      );
    });
  }

  void _switchTo(String name, String? expected) {
    _requireLegacySession();
    final next = Store.open(at(name).path);
    try {
      _register(name, expected);
    } catch (_) {
      next.close();
      rethrow;
    }
    final previous = store;
    store = next;
    filename = name;
    previous.close();
    _checkpoint?.call(LibraryWritePoint.afterActive);
  }

  Future<void> open(String name) async {
    _requireLegacySession();
    validateName(name);
    if (filename == name) return;
    final expected = _activeName;
    if (expected != filename) throw StateError('別のセッションが選択を変更しました。');
    final selected = await _workingName(name);
    _switchTo(selected, expected);
  }

  Future<String> restore(File input) async {
    _requireLegacySession();
    final expected = _activeName;
    if (expected != filename) throw StateError('別のセッションが選択を変更しました。');
    final name = await _restoreCopy(input);
    _switchTo(name, expected);
    return name;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    final scope = _projectScope;
    if (scope == null) {
      store.close();
      _index?.close();
    } else {
      for (final member in scope.stores.toList()) {
        scope.unregister(member.project!);
        member.close();
      }
    }
  }
}
