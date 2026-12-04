import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mvp/exclusive_file.dart';
import 'package:mvp/library.dart';
import 'package:mvp/sqlite_open.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'direct_legacy_import.dart';
import 'src/sqlite_audit.dart';

typedef WorkspaceProject = ({Directory root, UnifiedProject record});

enum WorkspaceInput { legacy, zip }

final _sourceHash = RegExp(r'^[a-f0-9]{64}$');
final _operationPath = RegExp(r'^m-[a-f0-9]{16}$');
final _identity = RegExp(r'^[a-f0-9-]{36}$');
const _projectIdNamespace = '65a7cf80-0566-47f8-a72c-a33e5e57e38a';

File _file(Directory root, String name) => File.fromUri(root.uri.resolve(name));
Directory _directory(Directory root, String name) =>
    Directory.fromUri(root.uri.resolve('$name/'));

Future<WorkspaceInput> inspectWorkspaceInput(File file) async {
  if (await FileSystemEntity.type(file.path, followLinks: false) !=
      FileSystemEntityType.file) {
    throw const FormatException('通常のSQLiteまたは作品ZIPを選んでください。');
  }
  final reader = await file.open();
  try {
    final bytes = await reader.read(16);
    if (latin1.decode(bytes) == 'SQLite format 3\x00')
      return WorkspaceInput.legacy;
    if (bytes.length >= 4 &&
        bytes[0] == 80 &&
        bytes[1] == 75 &&
        bytes[2] == 3 &&
        bytes[3] == 4)
      return WorkspaceInput.zip;
    throw const FormatException('SQLiteまたは作品ZIPの形式を確認できません。');
  } finally {
    await reader.close();
  }
}

class LegacyPreview {
  const LegacyPreview(this.source, this.operation, this._plan, this.bytes)
    : direct = null;
  const LegacyPreview.direct(this.source, this.bytes, this.direct)
    : operation = '',
      _plan = null;

  final File source;
  final String operation;
  final MigrationPlan? _plan;
  final DirectLegacySummary? direct;
  final int bytes;
  MigrationPlan get plan => _plan!;

  // Detached inspection, verified publication, editable copies and one ZIP.
  int get estimatedTemporaryBytes =>
      bytes * (direct == null ? 5 : 16) + exchangeMaxBytes * 2;
}

enum ProjectNameError { empty, tooLong, controlChars }

class ProjectNameValidationException implements Exception {
  const ProjectNameValidationException(this.kind);
  final ProjectNameError kind;

  @override
  String toString() => switch (kind) {
    ProjectNameError.empty => 'プロジェクト名（作品名）を入力してください。',
    ProjectNameError.tooLong => 'プロジェクト名（作品名）は120文字以内で入力してください。',
    ProjectNameError.controlChars => '制御文字（改行やタブ等）は名前に使用できません。',
  };
}

/// Validates a project/work display name. Display names are stored in SQLite
/// only (never used as filesystem paths), so Unicode/symbols are preserved
/// safely while empty, control-character, and overly long names are rejected.
String validateProjectName(String raw) {
  for (var i = 0; i < raw.length; i++) {
    final unit = raw.codeUnitAt(i);
    if (unit < 0x20 || unit == 0x7F) {
      throw const ProjectNameValidationException(ProjectNameError.controlChars);
    }
  }
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const ProjectNameValidationException(ProjectNameError.empty);
  }
  if (trimmed.length > 120) {
    throw const ProjectNameValidationException(ProjectNameError.tooLong);
  }
  return trimmed;
}

typedef TrashedWorkspaceProject = ({WorkspaceProject project, String trashedAt});

class WorkspaceCatalog {
  WorkspaceCatalog(
    this.projects,
    this.rejected,
    this.active,
    this.pending, {
    Map<String, WorkspaceProject> unregistered = const {},
    Map<String, TrashedWorkspaceProject> trashed = const {},
  }) : unregistered = Map.unmodifiable(unregistered),
       trashed = Map.unmodifiable(trashed);
  final Map<String, WorkspaceProject> projects;
  final Map<String, String> rejected;
  final String? active;
  final int pending;
  final Map<String, WorkspaceProject> unregistered;
  final Map<String, TrashedWorkspaceProject> trashed;
}

enum WorkspaceMigrationPoint { beforeEditorRegistration, beforeVisibility }

/// An application-private, single-session workspace for the validation target.
class ProjectUiWorkspace {
  ProjectUiWorkspace._(this.root, this._lease);

  final Directory root;
  final RandomAccessFile _lease;

  static ProjectUiWorkspace open(Directory directory) {
    directory.createSync(recursive: true);
    if (FileSystemEntity.typeSync(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw const FileSystemException('検証領域を開けません。');
    }
    final lease = _file(directory, '.session.lock');
    final type = FileSystemEntity.typeSync(lease.path, followLinks: false);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound) {
      throw const FileSystemException('検証領域のロックを開けません。');
    }
    final handle = lease.openSync(mode: FileMode.append);
    try {
      handle.lockSync(FileLock.exclusive);
      final resolvedRoot = Directory(directory.resolveSymbolicLinksSync()).uri;
      for (final entry in directory.listSync(followLinks: false)) {
        final name = entry.uri.pathSegments
            .where((part) => part.isNotEmpty)
            .last;
        if (entry is Directory &&
            name.startsWith(directLegacyScratchPrefix) &&
            Directory(entry.resolveSymbolicLinksSync()).parent.uri ==
                resolvedRoot &&
            FileSystemEntity.typeSync(
                  _file(entry, directLegacyScratchMarker).path,
                  followLinks: false,
                ) ==
                FileSystemEntityType.file &&
            _file(entry, directLegacyScratchMarker).lengthSync() == 0) {
          entry.deleteSync(recursive: true);
        }
      }
      return ProjectUiWorkspace._(directory, handle);
    } catch (_) {
      handle.closeSync();
      rethrow;
    }
  }

  void close() => _lease.closeSync();

  Directory _operationRoot(String prefix, String hash) {
    if (!_sourceHash.hasMatch(hash))
      throw const FormatException('移行元の指紋が不正です。');
    return _directory(root, '$prefix${hash.substring(0, 16)}');
  }

  Future<Map<String, String>?> _savedMapping(
    Directory pending,
    String hash,
  ) async {
    final directoryType = await FileSystemEntity.type(
      pending.path,
      followLinks: false,
    );
    if (directoryType == FileSystemEntityType.notFound) return null;
    if (directoryType != FileSystemEntityType.directory) {
      throw const FormatException('再試行用のディレクトリが不正です。');
    }
    final file = _file(pending, 'plan.json');
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file ||
        await file.length() > exchangeMaxBytes) {
      throw const FormatException('再試行用の移行計画を読み取れません。');
    }
    final parsed = jsonDecode(await file.readAsString());
    if (parsed is! Map<String, dynamic> ||
        parsed['source'] != hash ||
        parsed['projects'] is! Map<String, dynamic>) {
      throw const FormatException('再試行用の移行計画が不正です。');
    }
    final projects = parsed['projects'] as Map<String, dynamic>;
    if (projects.values.any((id) => id is! String)) {
      throw const FormatException('再試行用の移行計画が不正です。');
    }
    return projects.cast<String, String>();
  }

  Future<LegacyPreview> preview(File source) async {
    if (await inspectWorkspaceInput(source) != WorkspaceInput.legacy) {
      throw const FormatException('旧SQLiteを選んでください。');
    }
    final reader = await source.open();
    final List<int> header;
    try {
      header = await reader.read(100);
    } finally {
      await reader.close();
    }
    if (header.length == 100) {
      final values = ByteData.sublistView(Uint8List.fromList(header));
      if (values.getUint32(68) == 0 && values.getUint32(60) == 10) {
        try {
          return await DirectLegacyImport.withSnapshot(
            source,
            root,
            (direct, _) async => LegacyPreview.direct(
              source,
              await source.length(),
              direct.summary,
            ),
          );
        } on FormatException catch (error) {
          throw FormatException(
            'SQLiteを検出しました（識別子 0、版 10）。旧小説アプリ形式として取り込めません。\n${error.message}',
          );
        } on ExchangeException catch (error) {
          throw FormatException(
            'SQLiteを検出しました（識別子 0、版 10）。単独で開けるバックアップか、'
            '使用中のファイルや補助ファイルがないか、空き容量をご確認ください。\n（${error.code}）',
          );
        }
      }
    }
    const uuid = Uuid();
    // The hash is assigned by the existing detached SQLite verifier.
    var plan = await planSyntheticMigration(
      source,
      library: _projectIdNamespace,
    );
    final hash = plan.sourceSha256;
    if (!plan.passed || hash == null) {
      return LegacyPreview(source, '', plan, await source.length());
    }
    final operation = uuid.v5(_projectIdNamespace, 'migration/$hash');
    final library = uuid.v5(_projectIdNamespace, 'library/$hash');
    final pending = _operationRoot('.m-', hash);
    final published = _operationRoot('m-', hash);
    final fixed =
        await _savedMapping(published, hash) ??
        await _savedMapping(pending, hash);
    plan = await planSyntheticMigration(
      source,
      library: library,
      projectIds: fixed ?? plan.projects,
    );
    if (plan.sourceSha256 != hash) {
      throw const FormatException('確認中に移行元が変化しました。選び直してください。');
    }
    return LegacyPreview(source, operation, plan, await source.length());
  }

  Future<WorkspaceCatalog> scan() async {
    final discovered = <String, WorkspaceProject>{};
    final workIds = <(String, String), String>{};
    final rejected = <String, String>{};
    var pending = 0;
    await for (final entry in root.list(followLinks: false)) {
      final label = entry.uri.pathSegments
          .where((part) => part.isNotEmpty)
          .last;
      if (label.startsWith('.m-')) pending++;
      if (label != 'imports' && !label.startsWith('m-')) continue;
      if (entry is! Directory ||
          (label != 'imports' && !_operationPath.hasMatch(label))) {
        rejected[label] = 'invalid_workspace_directory';
        continue;
      }
      try {
        final data = label == 'imports' ? entry : _directory(entry, 'data');
        if (await FileSystemEntity.type(data.path, followLinks: false) !=
            FileSystemEntityType.directory) {
          rejected[label] = 'invalid_workspace_directory';
          continue;
        }
        final catalog = await rebuildUnifiedProjectCatalog(data);
        for (final issue in catalog.rejected.entries) {
          rejected['$label / ${issue.key}'] = issue.value;
        }
        for (final record in catalog.projects) {
          final id = record.project;
          if (record.kind != UnifiedProjectKind.editor) {
            rejected[id] = 'editor_registration_incomplete';
            continue;
          }
          final key = (record.library, record.work);
          final prior = workIds.putIfAbsent(key, () => id);
          if (prior != id)
            rejected[prior] = rejected[id] = 'workspace_work_collision';
          if (discovered.containsKey(id))
            rejected[id] = 'workspace_project_collision';
          discovered[id] = (root: data, record: record);
        }
      } on ExchangeException catch (error) {
        rejected[label] = error.code;
      }
    }
    discovered.removeWhere((id, _) => rejected.containsKey(id));

    _WorkspaceRegistryState registry;
    try {
      registry = await _readRegistry();
    } on FormatException {
      rejected['workspace-registry.json'] = 'invalid_workspace_registry';
      registry = const _WorkspaceRegistryState({}, {});
    } on FileSystemException {
      rejected['workspace-registry.json'] = 'invalid_workspace_registry';
      registry = const _WorkspaceRegistryState({}, {});
    }

    final projects = <String, WorkspaceProject>{};
    final unregistered = <String, WorkspaceProject>{};
    final trashed = <String, TrashedWorkspaceProject>{};
    for (final entry in discovered.entries) {
      final id = entry.key;
      final trashedAt = registry.trashed[id];
      if (trashedAt != null) {
        trashed[id] = (project: entry.value, trashedAt: trashedAt);
      } else if (registry.unregistered.contains(id)) {
        unregistered[id] = entry.value;
      } else {
        projects[id] = entry.value;
      }
    }

    String? active;
    final preference = _file(root, 'active-project');
    final type = await FileSystemEntity.type(
      preference.path,
      followLinks: false,
    );
    if (type != FileSystemEntityType.notFound) {
      if (type == FileSystemEntityType.file &&
          await preference.length() == 36) {
        final id = await preference.readAsString();
        if (projects.containsKey(id)) active = id;
      }
      if (active == null) rejected['現在の選択'] = 'active_editor_unavailable';
    }
    return WorkspaceCatalog(
      projects,
      rejected,
      active,
      pending,
      unregistered: unregistered,
      trashed: trashed,
    );
  }

  Future<void> migrate(
    LegacyPreview preview, {
    Future<void> Function(PublicationCheckpoint)? publicationCheckpoint,
    Future<void> Function(WorkspaceMigrationPoint)? checkpoint,
    void Function()? directConversionCheckpoint,
  }) async {
    final direct = preview.direct;
    if (direct != null) {
      await DirectLegacyImport.withSnapshot(preview.source, root, (
        input,
        bridge,
      ) async {
        if (input.source.hash != direct.hash) {
          throw const FormatException('確認後に移行元が変化しました。選び直してください。');
        }
        final works = input.workIds;
        if (works.isEmpty) {
          throw const FormatException('作品のないDBは移行できません。');
        }
        final published = _operationRoot('m-', direct.hash);
        final pending = _operationRoot('.m-', direct.hash);
        final publicationMap = await _savedMapping(published, direct.hash);
        if (publicationMap != null &&
            publicationMap.length == works.length &&
            works.every(publicationMap.containsKey) &&
            await _alreadyPublished(published, publicationMap, await scan())) {
          return;
        }
        input.convert(bridge, beforeCommit: directConversionCheckpoint);
        final plan = await planSyntheticMigration(
          bridge,
          library: input.library,
          projectIds: await _savedMapping(pending, direct.hash),
        );
        if (!plan.passed) {
          final codes = {
            ...plan.issues.map((issue) => issue.code),
            ...plan.sourceIssues
                .where((issue) => issue.blocking)
                .map((issue) => issue.code),
          };
          throw FormatException('変換したSQLiteの検査に失敗しました。\n（${codes.join('、')}）');
        }
        await _migrate(
          bridge,
          input.operation,
          plan,
          direct.hash,
          publicationCheckpoint: publicationCheckpoint,
          checkpoint: checkpoint,
          verifyBeforeVisibility: (data) => input.verify(data, plan.projects),
        );
      });
      return;
    }
    await _migrate(
      preview.source,
      preview.operation,
      preview.plan,
      preview.plan.sourceSha256,
      publicationCheckpoint: publicationCheckpoint,
      checkpoint: checkpoint,
    );
  }

  Future<bool> _alreadyPublished(
    Directory published,
    Map<String, String> projects,
    WorkspaceCatalog catalog,
  ) async {
    final type = await FileSystemEntity.type(
      published.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.notFound) return false;
    final path = _directory(published, 'data').uri;
    if (type == FileSystemEntityType.directory &&
        projects.values.every((id) => catalog.projects[id]?.root.uri == path)) {
      return true;
    }
    throw const FormatException('公開済みの移行先を確認できません。上書きは行いません。');
  }

  Future<void> _migrate(
    File source,
    String operation,
    MigrationPlan plan,
    String? hash, {
    Future<void> Function(PublicationCheckpoint)? publicationCheckpoint,
    Future<void> Function(WorkspaceMigrationPoint)? checkpoint,
    Future<void> Function(Directory)? verifyBeforeVisibility,
  }) async {
    final bridgeHash = plan.sourceSha256;
    if (!plan.passed ||
        hash == null ||
        bridgeHash == null ||
        plan.projects.isEmpty) {
      throw const FormatException('検査に失敗したDBや作品のないDBは移行できません。');
    }
    final pending = _operationRoot('.m-', hash);
    final published = _operationRoot('m-', hash);
    final catalog = await scan();
    if (await _alreadyPublished(published, plan.projects, catalog)) return;
    if (catalog.rejected.keys.any((key) => key != '現在の選択') ||
        plan.projects.values.any(catalog.projects.containsKey) ||
        catalog.projects.values.any(
          (item) =>
              item.record.library == plan.library &&
              plan.projects.containsKey(item.record.work),
        )) {
      throw const FormatException('既存プロジェクトの破損またはID衝突を確認してください。');
    }
    final pendingType = await FileSystemEntity.type(
      pending.path,
      followLinks: false,
    );
    if (pendingType == FileSystemEntityType.notFound) await pending.create();
    if (await FileSystemEntity.type(pending.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw const FileSystemException('再試行用領域が通常のディレクトリではありません。');
    }
    final saved = await _savedMapping(pending, hash);
    if (saved == null) {
      final scratch = await root.createTemp('.plan-');
      try {
        final next = _file(scratch, 'plan.json');
        await next.writeAsString(
          jsonEncode({'source': hash, 'projects': plan.projects}),
          flush: true,
        );
        publishFileExclusive(next, _file(pending, 'plan.json'));
      } finally {
        await scratch.delete(recursive: true);
      }
    } else if (saved.length != plan.projects.length ||
        saved.entries.any((entry) => plan.projects[entry.key] != entry.value)) {
      throw const FormatException('再試行のプロジェクト割当が一致しません。');
    }
    final data = _directory(pending, 'data');
    if (await FileSystemEntity.type(data.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      await data.create();
    }
    final result = await publishSyntheticMigration(
      source,
      data,
      operation: operation,
      library: plan.library,
      projectIds: plan.projects,
      expectedSourceSha256: bridgeHash,
      onCheckpoint: publicationCheckpoint,
    );
    if (!result.passed) {
      throw FormatException(
        '旧DBを保持しました。移行を確定できません。\n'
        '${result.issues.expand((issue) => [issue.code, ...issue.details.map((detail) => detail.code)]).join('、')}',
      );
    }
    for (final id in plan.projects.values) {
      await checkpoint?.call(WorkspaceMigrationPoint.beforeEditorRegistration);
      final archive = await buildMigratedProjectExchange(
        data,
        operation: operation,
        project: id,
      );
      await provisionSyntheticEditorProject(data, archive, resume: true);
    }
    final verified = await rebuildUnifiedProjectCatalog(data);
    if (verified.rejected.isNotEmpty ||
        verified.projects.length != plan.projects.length ||
        verified.projects.any(
          (record) =>
              record.kind != UnifiedProjectKind.editor ||
              plan.projects[record.work] != record.project,
        )) {
      throw const FormatException('全作品の登録と照合を確認できません。');
    }
    await verifyBeforeVisibility?.call(data);
    await checkpoint?.call(WorkspaceMigrationPoint.beforeVisibility);
    if (await FileSystemEntity.type(published.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw const FileSystemException('同じ移行先が既にあります。');
    }
    await pending.rename(published.path);
  }

  void _select(String id) {
    if (!_identity.hasMatch(id)) throw const FormatException('プロジェクトIDが不正です。');
    final file = _file(root, 'active-project');
    final type = FileSystemEntity.typeSync(file.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw const FileSystemException('現在の選択を安全に保存できません。');
    }
    final stage = root.createTempSync('.selection-');
    try {
      (_file(
        stage,
        'active',
      )..writeAsStringSync(id, flush: true)).renameSync(file.path);
    } finally {
      stage.deleteSync(recursive: true);
    }
  }

  Future<Library> openProject(String id) async {
    final catalog = await scan();
    if (!catalog.projects.containsKey(id)) {
      throw const FormatException('このプロジェクトを再検証できません。');
    }
    final scope = ProjectStoreScope();
    try {
      for (final item in catalog.projects.values) {
        scope.register(
          openSyntheticEditorProject(item.root, item.record.project),
        );
      }
      _select(id);
      return Library.editorProject(
        root,
        scope,
        id,
        onProjectActivated: _select,
      );
    } catch (_) {
      for (final store in scope.stores.toList()) {
        scope.unregister(store.project!);
        store.close();
      }
      rethrow;
    }
  }

  Future<bool> importZip(File input) async {
    if (await inspectWorkspaceInput(input) != WorkspaceInput.zip) {
      throw const FormatException('作品ZIPを選んでください。');
    }
    final catalog = await scan();
    if (catalog.rejected.keys.any((key) => key != '現在の選択')) {
      throw const FormatException('破損・衝突のある登録先へは取り込めません。');
    }
    final imports = _directory(root, 'imports');
    if (await FileSystemEntity.type(imports.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      await imports.create();
    }
    try {
      final result = await importEditorProjectExchangeStream(
        imports,
        input.openRead(),
        checkIdentity: (incoming) {
          final id = incoming.project.project;
          final allKnown = <String, WorkspaceProject>{
            ...catalog.projects,
            ...catalog.unregistered,
            for (final t in catalog.trashed.entries) t.key: t.value.project,
          };
          final existing = allKnown[id];
          if (existing != null) {
            if (!catalog.projects.containsKey(id)) {
              throw const ExchangeException('exchange_uuid_collision');
            }
            if (existing.root.uri != imports.uri) {
              final current = inventorySyntheticEditorProject(existing.root, id);
              if (current.sha256 != incoming.sha256) {
                throw const ExchangeException('exchange_uuid_collision');
              }
              throw const _ExistingImport();
            }
          }
          if (allKnown.values.any(
            (item) =>
                item.record.project != id &&
                item.record.work == incoming.project.work &&
                item.record.library == incoming.project.library,
          )) {
            throw const ExchangeException('unified_work_collision');
          }
        },
      );
      return result.status == ExchangeImportStatus.imported;
    } on _ExistingImport {
      return false;
    }
  }

  Future<EditorProjectExchange> exportZip(String id) async {
    final project = (await scan()).projects[id];
    if (project == null) throw const FormatException('書き出す作品を確認できません。');
    return buildEditedProjectExchange(project.root, id);
  }

  Future<Library> openLegacyCopy(File source) async {
    final scratch = await root.createTemp('.legacy-view-');
    try {
      final backup = _file(scratch, 'input.db');
      await copyStandaloneAuditInput(source, backup);
      await Store.restore(backup, _file(scratch, '旧DBの確認用.db'));
      await backup.delete();
      return await Library.start(scratch, recoverName: '旧DBの確認用.db');
    } catch (_) {
      await scratch.delete(recursive: true);
      rethrow;
    }
  }

  void _assertWithinWorkspace(Directory candidate) {
    final rootCanonical = Directory(
      root.resolveSymbolicLinksSync(),
    ).uri.toString().toLowerCase();
    final targetType = FileSystemEntity.typeSync(
      candidate.path,
      followLinks: false,
    );
    if (targetType != FileSystemEntityType.directory) {
      throw const FileSystemException('管理領域内の正規ディレクトリを確認できません。');
    }
    final targetCanonical = Directory(
      candidate.resolveSymbolicLinksSync(),
    ).uri.toString().toLowerCase();
    if (targetCanonical != rootCanonical &&
        !targetCanonical.startsWith(rootCanonical)) {
      throw const FileSystemException('管理領域外のパスへの操作を拒否しました。');
    }
  }

  Future<_WorkspaceRegistryState> _readRegistry() async {
    final file = _file(root, 'workspace-registry.json');
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      return const _WorkspaceRegistryState({}, {});
    }
    if (type != FileSystemEntityType.file ||
        await file.length() > exchangeMaxBytes) {
      throw const FormatException('プロジェクト管理台帳を読み取れません。');
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic> || decoded['format'] != 1) {
      throw const FormatException('プロジェクト管理台帳の形式が不正です。');
    }
    final rawUnreg = decoded['unregistered'];
    final rawTrashed = decoded['trashed'];
    if (rawUnreg is! List || rawTrashed is! Map<String, dynamic>) {
      throw const FormatException('プロジェクト管理台帳の項目が不正です。');
    }
    final unregistered = <String>{};
    for (final item in rawUnreg) {
      if (item is! String || !_identity.hasMatch(item)) {
        throw const FormatException('登録解除IDの形式が不正です。');
      }
      unregistered.add(item);
    }
    final trashed = <String, String>{};
    for (final entry in rawTrashed.entries) {
      if (!_identity.hasMatch(entry.key) ||
          entry.value is! Map<String, dynamic>) {
        throw const FormatException('削除済みIDの形式が不正です。');
      }
      final at = (entry.value as Map<String, dynamic>)['trashedAt'];
      if (at is! String || at.isEmpty) {
        throw const FormatException('削除日時の形式が不正です。');
      }
      trashed[entry.key] = at;
    }
    return _WorkspaceRegistryState(unregistered, trashed);
  }

  Future<void> _writeRegistry(_WorkspaceRegistryState state) async {
    final target = _file(root, 'workspace-registry.json');
    final type = await FileSystemEntity.type(target.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw const FileSystemException('プロジェクト管理台帳を安全に保存できません。');
    }
    final stage = await root.createTemp('.registry-');
    try {
      final payload = jsonEncode({
        'format': 1,
        'unregistered': (state.unregistered.toList()..sort()),
        'trashed': {
          for (final id in (state.trashed.keys.toList()..sort()))
            id: {'trashedAt': state.trashed[id]},
        },
      });
      final staged = _file(stage, 'workspace-registry.json');
      await staged.writeAsString(payload, flush: true);
      await staged.rename(target.path);
    } finally {
      if (await stage.exists()) await stage.delete(recursive: true);
    }
  }

  void _clearActiveIfMatches(String id) {
    final file = _file(root, 'active-project');
    final type = FileSystemEntity.typeSync(file.path, followLinks: false);
    if (type == FileSystemEntityType.file &&
        file.lengthSync() == 36 &&
        file.readAsStringSync() == id) {
      file.deleteSync();
    }
  }

  /// Creates a brand-new standalone STPR editor project with a unique UUID
  /// inside the managed `imports/` workspace. Display name is never used as a
  /// filesystem path, and any failure rolls back cleanly via scratch cleanup.
  Future<String> createProject(
    String rawName, {
    Future<void> Function()? beforeProvisionCheckpoint,
  }) async {
    final name = validateProjectName(rawName);
    final catalog = await scan();
    if (catalog.rejected.keys.any((key) => key != '現在の選択')) {
      throw const FormatException('破損・衝突のある登録先へは新規作成できません。');
    }
    final imports = _directory(root, 'imports');
    if (await FileSystemEntity.type(imports.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      await imports.create();
    }
    _assertWithinWorkspace(imports);

    const uuid = Uuid();
    final projectId = uuid.v4();
    final libraryId = uuid.v4();
    final operationId = uuid.v4();

    final scratch = await root.createTemp('.new-project-');
    try {
      final seedDb = _file(scratch, 'seed.db');
      final String workId;
      final seedStore = Store.open(seedDb.path, create: true);
      try {
        workId = seedStore.createWork(name, useTemplate: true);
        seedStore.db.execute(
          'PRAGMA wal_checkpoint(TRUNCATE); PRAGMA journal_mode=DELETE;',
        );
      } finally {
        seedStore.close();
      }
      final plan = await planSyntheticMigration(
        seedDb,
        library: libraryId,
        projectIds: {workId: projectId},
      );
      if (!plan.passed || plan.sourceSha256 == null) {
        throw const FormatException('新規プロジェクトの初期化検証に失敗しました。');
      }
      final stagePub = _directory(scratch, 'pub');
      await stagePub.create();
      final pubResult = await publishSyntheticMigration(
        seedDb,
        stagePub,
        operation: operationId,
        library: libraryId,
        projectIds: {workId: projectId},
        expectedSourceSha256: plan.sourceSha256!,
      );
      if (!pubResult.passed) {
        throw const FormatException('新規プロジェクトの初期スナップショット生成に失敗しました。');
      }
      final archive = await buildMigratedProjectExchange(
        stagePub,
        operation: operationId,
        project: projectId,
      );
      await beforeProvisionCheckpoint?.call();
      await provisionSyntheticEditorProject(imports, archive);
      await rebuildUnifiedProjectCatalog(imports);
      return projectId;
    } finally {
      if (await scratch.exists()) {
        await scratch.delete(recursive: true);
      }
    }
  }

  /// Renames both the project display name and its single contained work
  /// without moving directories, renaming DB files, or mutating manuscripts.
  Future<void> renameProject(String id, String rawName) async {
    if (!_identity.hasMatch(id)) {
      throw const FormatException('プロジェクトIDが不正です。');
    }
    final name = validateProjectName(rawName);
    final catalog = await scan();
    final item = catalog.projects[id];
    if (item == null) {
      throw const FormatException('対象のプロジェクトが見つかりません。');
    }
    _assertWithinWorkspace(item.root);
    final store = openSyntheticEditorProject(item.root, id);
    try {
      store.renameWork(item.record.work, name);
    } finally {
      store.close();
    }
    await rebuildUnifiedProjectCatalog(item.root);
  }

  /// Reads the uncommitted draft count of a project strictly read-only.
  int projectDraftCount(WorkspaceProject item) {
    _assertWithinWorkspace(item.root);
    final file = editorProjectDatabase(item.root, item.record.project);
    final db = openSqliteDatabase(file.path, mode: OpenMode.readOnly);
    try {
      db.execute('PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=4000');
      return db.select('SELECT COUNT(*) AS c FROM drafts').single['c'] as int;
    } finally {
      db.close();
    }
  }

  /// Removes a project from the active list while keeping its DB and files
  /// completely intact for later re-registration.
  Future<void> unregisterProject(String id) async {
    if (!_identity.hasMatch(id)) {
      throw const FormatException('プロジェクトIDが不正です。');
    }
    final catalog = await scan();
    final item = catalog.projects[id];
    if (item == null) {
      throw const FormatException('登録解除するプロジェクトが見つかりません。');
    }
    _assertWithinWorkspace(item.root);
    final state = await _readRegistry();
    final nextUnreg = {...state.unregistered, id};
    await _writeRegistry(_WorkspaceRegistryState(nextUnreg, state.trashed));
    _clearActiveIfMatches(id);
  }

  /// Re-registers a previously unregistered project back into the active list.
  Future<void> reregisterProject(String id) async {
    if (!_identity.hasMatch(id)) {
      throw const FormatException('プロジェクトIDが不正です。');
    }
    final catalog = await scan();
    final item = catalog.unregistered[id];
    if (item == null) {
      throw const FormatException('再登録するプロジェクトが見つかりません。');
    }
    _assertWithinWorkspace(item.root);
    final state = await _readRegistry();
    final nextUnreg = {...state.unregistered}..remove(id);
    await _writeRegistry(_WorkspaceRegistryState(nextUnreg, state.trashed));
  }

  /// Soft-deletes a project into the workspace's recoverable deleted list.
  /// Never performs recursive deletion or mutates legacy migration sources.
  Future<void> trashProject(
    String id, {
    Future<void> Function()? beforeCommitCheckpoint,
  }) async {
    if (!_identity.hasMatch(id)) {
      throw const FormatException('プロジェクトIDが不正です。');
    }
    final catalog = await scan();
    final item = catalog.projects[id];
    if (item == null) {
      throw const FormatException('削除するプロジェクトが見つかりません。');
    }
    _assertWithinWorkspace(item.root);
    final state = await _readRegistry();
    await beforeCommitCheckpoint?.call();
    final nextUnreg = {...state.unregistered}..remove(id);
    final nextTrashed = {...state.trashed, id: timestamp()};
    await _writeRegistry(_WorkspaceRegistryState(nextUnreg, nextTrashed));
    _clearActiveIfMatches(id);
  }

  /// Restores a soft-deleted project with all IDs, bodies, revisions, drafts,
  /// references, and AI history intact without overwriting any other project.
  Future<void> restoreProject(String id) async {
    if (!_identity.hasMatch(id)) {
      throw const FormatException('プロジェクトIDが不正です。');
    }
    final catalog = await scan();
    final item = catalog.trashed[id];
    if (item == null) {
      throw const FormatException('復元するプロジェクトが見つかりません。');
    }
    _assertWithinWorkspace(item.project.root);
    final state = await _readRegistry();
    final nextUnreg = {...state.unregistered}..remove(id);
    final nextTrashed = {...state.trashed}..remove(id);
    await _writeRegistry(_WorkspaceRegistryState(nextUnreg, nextTrashed));
  }
}

class _WorkspaceRegistryState {
  const _WorkspaceRegistryState(this.unregistered, this.trashed);
  final Set<String> unregistered;
  final Map<String, String> trashed;
}

class _ExistingImport implements Exception {
  const _ExistingImport();
}
