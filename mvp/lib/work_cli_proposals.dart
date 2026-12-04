import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'work_api.dart';
import 'work_proposal_store.dart';

const proposalReadOnlyCommands = <String>{
  'list_change_sets',
  'inspect_change_set',
  'read_proposal',
  'diff_proposal',
  'list_ai_audit',
};

const proposalWriteCommands = <String>{
  'migrate_proposal_schema',
  'create_change_set',
  'add_edit_proposal',
  'add_create_document_proposal',
  'revise_proposal',
  'submit_change_set',
};

List<Map<String, Object?>> buildProposalHelpCommands() => [
  {
    'name': 'migrate_proposal_schema',
    'read_only': false,
    'summary': 'AI変更案・監査テーブルを明示的に移行導入する（legacy v3->v4, editor_project v2->v3）',
    'required': ['--target', '--request-id', '--session', '--agent'],
    'optional': ['--compact', '--verbose'],
  },
  {
    'name': 'create_change_set',
    'read_only': false,
    'summary': '複数文書をまとめるAI変更セットを drafting 状態で作成する',
    'required': ['--target', '--work', '--request-id', '--session', '--agent', '--summary'],
    'optional': ['--request-ref', '--parent-change-set', '--compact', '--verbose'],
  },
  {
    'name': 'add_edit_proposal',
    'read_only': false,
    'summary': '既存文書への本文修正案を BodyIdentity 原子的検証付きで登録する',
    'required': ['--target', '--change-set', '--request-id', '--session', '--agent'],
    'optional': [
      '--rationale',
      '--base-identity-file',
      '--body-file',
      '--body-stdin',
      '--payload-file',
      '--payload-stdin',
      '--compact',
      '--verbose',
    ],
  },
  {
    'name': 'add_create_document_proposal',
    'read_only': false,
    'summary': '新規文書作成案を登録する（正式ツリーは変更しない）',
    'required': ['--target', '--change-set', '--request-id', '--session', '--agent'],
    'optional': [
      '--title',
      '--rationale',
      '--parent-folder',
      '--position',
      '--proposed-doc-id',
      '--body-file',
      '--body-stdin',
      '--payload-file',
      '--payload-stdin',
      '--compact',
      '--verbose',
    ],
  },
  {
    'name': 'revise_proposal',
    'read_only': false,
    'summary': '未提出（drafting）変更案を expected-version 検証付きで履歴追記改訂する',
    'required': [
      '--target',
      '--proposal',
      '--expected-version',
      '--request-id',
      '--session',
      '--agent',
    ],
    'optional': [
      '--rationale',
      '--title',
      '--base-identity-file',
      '--body-file',
      '--body-stdin',
      '--payload-file',
      '--payload-stdin',
      '--compact',
      '--verbose',
    ],
  },
  {
    'name': 'submit_change_set',
    'read_only': false,
    'summary': '変更セットを作者確認待ち（submitted）として不変提出する（作者確定とは別）',
    'required': ['--target', '--change-set', '--request-id', '--session', '--agent'],
    'optional': ['--expected-generation', '--compact', '--verbose'],
  },
  {
    'name': 'list_change_sets',
    'read_only': true,
    'summary': '変更セット一覧を取得する',
    'required': ['--target'],
    'optional': ['--work', '--status', '--offset', '--limit', '--compact', '--verbose'],
  },
  {
    'name': 'inspect_change_set',
    'read_only': true,
    'summary': '変更セットの状態・提案一覧・提出ダイジェスト検証・5分類を取得する',
    'required': ['--target', '--change-set'],
    'optional': ['--compact', '--verbose'],
  },
  {
    'name': 'read_proposal',
    'read_only': true,
    'summary': '変更前後の提案本文・装飾影響・バージョン履歴を取得する',
    'required': ['--target', '--proposal'],
    'optional': ['--version', '--no-bodies', '--compact', '--verbose'],
  },
  {
    'name': 'diff_proposal',
    'read_only': true,
    'summary': '変更前スナップショットと提案本文の行単位差分を取得する',
    'required': ['--target', '--proposal'],
    'optional': ['--version', '--max-hunks', '--compact', '--verbose'],
  },
  {
    'name': 'list_ai_audit',
    'read_only': true,
    'summary': '追記型AI操作監査履歴を取得する',
    'required': ['--target'],
    'optional': ['--session', '--change-set', '--work', '--offset', '--limit', '--compact', '--verbose'],
  },
];

List<int> _readAllStdinBytes() {
  final builder = BytesBuilder(copy: false);
  while (true) {
    final byte = stdin.readByteSync();
    if (byte < 0) break;
    builder.addByte(byte);
    if (builder.length > maxProposalBodyUtf8Bytes + 65536) {
      throw const WorkApiException(
        WorkApiErrorCode.limitExceeded,
        '標準入力サイズが上限を超えています。',
      );
    }
  }
  return builder.takeBytes();
}

Map<String, Object?> _loadJsonObjectFileOrStdin({
  String? filePath,
  required bool fromStdin,
  required List<int> Function()? readStdin,
}) {
  final List<int> bytes;
  if (filePath != null) {
    final f = File(filePath);
    if (!f.existsSync()) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'ペイロードファイルが見つかりません: $filePath',
      );
    }
    bytes = f.readAsBytesSync();
  } else if (fromStdin) {
    bytes = (readStdin ?? _readAllStdinBytes)();
  } else {
    return const {};
  }
  if (bytes.length > maxProposalBodyUtf8Bytes + 65536) {
    throw const WorkApiException(
      WorkApiErrorCode.limitExceeded,
      'JSONペイロードサイズが上限を超えています。',
    );
  }
  try {
    final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: false));
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('not an object');
    }
    return decoded;
  } catch (_) {
    throw const WorkApiException(
      WorkApiErrorCode.invalidArguments,
      'JSONペイロードの形式が不正です。',
    );
  }
}

String _loadBodyText({
  String? bodyFile,
  required bool bodyStdin,
  Map<String, Object?> payload = const {},
  required List<int> Function()? readStdin,
}) {
  if (bodyFile != null && bodyStdin) {
    throw const WorkApiException(
      WorkApiErrorCode.invalidArguments,
      '--body-file と --body-stdin は同時に指定できません。',
    );
  }
  if (bodyFile != null) {
    final f = File(bodyFile);
    if (!f.existsSync()) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '本文ファイルが見つかりません: $bodyFile',
      );
    }
    return SqliteProposalStore.decodeStrictUtf8Body(f.readAsBytesSync());
  }
  if (bodyStdin) {
    return SqliteProposalStore.decodeStrictUtf8Body(
      (readStdin ?? _readAllStdinBytes)(),
    );
  }
  final fromPayload = payload['proposed_body'];
  if (fromPayload is String) {
    final bytes = utf8.encode(fromPayload);
    if (bytes.length > maxProposalBodyUtf8Bytes) {
      throw WorkApiException(
        WorkApiErrorCode.limitExceeded,
        '提案本文サイズが上限（$maxProposalBodyUtf8Bytes bytes）を超えています。',
      );
    }
    SqliteProposalStore.validateNoLoneSurrogates(fromPayload);
    return fromPayload;
  }
  throw const WorkApiException(
    WorkApiErrorCode.invalidArguments,
    '提案本文を --body-file、--body-stdin、またはペイロードの proposed_body で指定してください。',
  );
}

BodyIdentity _loadBaseIdentity({
  String? identityFile,
  Map<String, Object?> payload = const {},
}) {
  if (identityFile != null) {
    final f = File(identityFile);
    if (!f.existsSync()) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'base_identity ファイルが見つかりません: $identityFile',
      );
    }
    try {
      final raw = jsonDecode(
        utf8.decode(f.readAsBytesSync(), allowMalformed: false),
      );
      if (raw is! Map<String, Object?>) throw const FormatException();
      // Support passing either raw BodyIdentity JSON or full read_document result JSON.
      if (raw['result'] is Map<String, Object?> &&
          (raw['result'] as Map<String, Object?>)['identity']
              is Map<String, Object?>) {
        return BodyIdentity.fromJson(
          (raw['result'] as Map<String, Object?>)['identity']
              as Map<String, Object?>,
        );
      }
      if (raw['identity'] is Map<String, Object?>) {
        return BodyIdentity.fromJson(raw['identity'] as Map<String, Object?>);
      }
      return BodyIdentity.fromJson(raw);
    } on WorkApiException {
      rethrow;
    } catch (_) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'base_identity ファイルのJSON形式が不正です。',
      );
    }
  }
  if (payload['base_identity'] is Map<String, Object?>) {
    return BodyIdentity.fromJson(
      payload['base_identity'] as Map<String, Object?>,
    );
  }
  throw const WorkApiException(
    WorkApiErrorCode.invalidArguments,
    'base_identity を --base-identity-file またはペイロードの base_identity で指定してください。',
  );
}

String _reqOpt(Map<String, String> opts, String key) {
  final v = opts[key];
  if (v == null || v.isEmpty) {
    throw WorkApiException(
      WorkApiErrorCode.invalidArguments,
      '必須オプション --$key を指定してください。',
    );
  }
  return v;
}

int _reqInt(Map<String, String> opts, String key) {
  final raw = _reqOpt(opts, key);
  final v = int.tryParse(raw);
  if (v == null) {
    throw WorkApiException(
      WorkApiErrorCode.invalidArguments,
      'オプション --$key には整数を指定してください: $raw',
    );
  }
  return v;
}

int? _optInt(Map<String, String> opts, String key) {
  final raw = opts[key];
  if (raw == null) return null;
  final v = int.tryParse(raw);
  if (v == null) {
    throw WorkApiException(
      WorkApiErrorCode.invalidArguments,
      'オプション --$key には整数を指定してください: $raw',
    );
  }
  return v;
}

/// Validates and executes Stage 23 proposal & audit commands.
Map<String, Object?> executeProposalCommand({
  required String command,
  required String targetPath,
  required Map<String, String> options,
  required Set<String> flags,
  List<int> Function()? readStdin,
}) {
  final isWrite = proposalWriteCommands.contains(command);
  if (flags.contains('body-stdin') && flags.contains('payload-stdin')) {
    throw const WorkApiException(
      WorkApiErrorCode.invalidArguments,
      '--body-stdin と --payload-stdin は同時に指定できません。',
    );
  }

  // Validate required arguments BEFORE opening SQLite.
  switch (command) {
    case 'migrate_proposal_schema':
      _reqOpt(options, 'request-id');
      _reqOpt(options, 'session');
      _reqOpt(options, 'agent');
    case 'create_change_set':
      _reqOpt(options, 'work');
      _reqOpt(options, 'request-id');
      _reqOpt(options, 'session');
      _reqOpt(options, 'agent');
      _reqOpt(options, 'summary');
    case 'add_edit_proposal':
      _reqOpt(options, 'change-set');
      _reqOpt(options, 'request-id');
      _reqOpt(options, 'session');
      _reqOpt(options, 'agent');
    case 'add_create_document_proposal':
      _reqOpt(options, 'change-set');
      _reqOpt(options, 'request-id');
      _reqOpt(options, 'session');
      _reqOpt(options, 'agent');
      _optInt(options, 'position');
    case 'revise_proposal':
      _reqOpt(options, 'proposal');
      _reqInt(options, 'expected-version');
      _reqOpt(options, 'request-id');
      _reqOpt(options, 'session');
      _reqOpt(options, 'agent');
    case 'submit_change_set':
      _reqOpt(options, 'change-set');
      _reqOpt(options, 'request-id');
      _reqOpt(options, 'session');
      _reqOpt(options, 'agent');
      _optInt(options, 'expected-generation');
    case 'list_change_sets':
      _optInt(options, 'offset');
      _optInt(options, 'limit');
    case 'inspect_change_set':
      _reqOpt(options, 'change-set');
    case 'read_proposal':
      _reqOpt(options, 'proposal');
      _optInt(options, 'version');
    case 'diff_proposal':
      _reqOpt(options, 'proposal');
      _optInt(options, 'version');
      _optInt(options, 'max-hunks');
    case 'list_ai_audit':
      _optInt(options, 'offset');
      _optInt(options, 'limit');
  }

  final payload = _loadJsonObjectFileOrStdin(
    filePath: options['payload-file'],
    fromStdin: flags.contains('payload-stdin'),
    readStdin: readStdin,
  );

  final store = isWrite
      ? SqliteProposalStore.openReadWrite(targetPath)
      : SqliteProposalStore.openReadOnly(targetPath);
  try {
    switch (command) {
      case 'migrate_proposal_schema':
        final res = store.migrateProposalSchema(
          requestId: _reqOpt(options, 'request-id'),
          sessionId: _reqOpt(options, 'session'),
          agentName: _reqOpt(options, 'agent'),
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: false,
          result: res,
        );

      case 'create_change_set':
        final workId = _reqOpt(options, 'work');
        final res = store.createChangeSet(
          requestId: _reqOpt(options, 'request-id'),
          workId: workId,
          sessionId: _reqOpt(options, 'session'),
          agentName: _reqOpt(options, 'agent'),
          summary: _reqOpt(options, 'summary'),
          requestRef: options['request-ref'],
          parentChangeSetId: options['parent-change-set'],
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: false,
          target: {'work_id': workId},
          result: res,
        );

      case 'add_edit_proposal':
        final csId = _reqOpt(options, 'change-set');
        final rationale =
            options['rationale'] ?? (payload['rationale'] as String? ?? '');
        final baseId = _loadBaseIdentity(
          identityFile: options['base-identity-file'],
          payload: payload,
        );
        final body = _loadBodyText(
          bodyFile: options['body-file'],
          bodyStdin: flags.contains('body-stdin'),
          payload: payload,
          readStdin: readStdin,
        );
        final res = store.addEditProposal(
          requestId: _reqOpt(options, 'request-id'),
          changeSetId: csId,
          sessionId: _reqOpt(options, 'session'),
          agentName: _reqOpt(options, 'agent'),
          baseIdentity: baseId,
          proposedBody: body,
          rationale: rationale,
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: false,
          target: {
            'change_set_id': csId,
            'work_id': baseId.workId,
            'document_id': baseId.documentId,
          },
          result: res,
        );

      case 'add_create_document_proposal':
        final csId = _reqOpt(options, 'change-set');
        final title = options['title'] ?? (payload['title'] as String? ?? '');
        final rationale =
            options['rationale'] ?? (payload['rationale'] as String? ?? '');
        final body = _loadBodyText(
          bodyFile: options['body-file'],
          bodyStdin: flags.contains('body-stdin'),
          payload: payload,
          readStdin: readStdin,
        );
        final res = store.addCreateDocumentProposal(
          requestId: _reqOpt(options, 'request-id'),
          changeSetId: csId,
          sessionId: _reqOpt(options, 'session'),
          agentName: _reqOpt(options, 'agent'),
          proposedTitle: title,
          proposedBody: body,
          rationale: rationale,
          parentFolderId:
              options['parent-folder'] ?? (payload['parent_folder_id'] as String?),
          proposedPosition:
              _optInt(options, 'position') ?? (payload['proposed_position'] as int?),
          proposedDocumentId:
              options['proposed-doc-id'] ??
              (payload['proposed_document_id'] as String?),
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: false,
          target: {'change_set_id': csId},
          result: res,
        );

      case 'revise_proposal':
        final propId = _reqOpt(options, 'proposal');
        final expectedVer = _reqInt(options, 'expected-version');
        final rationale =
            options['rationale'] ?? (payload['rationale'] as String? ?? '');
        final body = _loadBodyText(
          bodyFile: options['body-file'],
          bodyStdin: flags.contains('body-stdin'),
          payload: payload,
          readStdin: readStdin,
        );
        BodyIdentity? refreshedBase;
        if (options['base-identity-file'] != null ||
            payload['base_identity'] != null) {
          refreshedBase = _loadBaseIdentity(
            identityFile: options['base-identity-file'],
            payload: payload,
          );
        }
        final res = store.reviseProposal(
          requestId: _reqOpt(options, 'request-id'),
          proposalId: propId,
          expectedVersion: expectedVer,
          sessionId: _reqOpt(options, 'session'),
          agentName: _reqOpt(options, 'agent'),
          proposedBody: body,
          rationale: rationale,
          refreshedBaseIdentity: refreshedBase,
          proposedTitle: options['title'] ?? (payload['title'] as String?),
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: false,
          target: {'proposal_id': propId},
          result: res,
        );

      case 'submit_change_set':
        final csId = _reqOpt(options, 'change-set');
        final res = store.submitChangeSet(
          requestId: _reqOpt(options, 'request-id'),
          changeSetId: csId,
          sessionId: _reqOpt(options, 'session'),
          agentName: _reqOpt(options, 'agent'),
          expectedGeneration: _optInt(options, 'expected-generation'),
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: false,
          target: {'change_set_id': csId},
          result: res,
        );

      case 'list_change_sets':
        final res = store.listChangeSets(
          workId: options['work'],
          status: options['status'],
          offset: _optInt(options, 'offset') ?? 0,
          limit: _optInt(options, 'limit') ?? defaultChangeSetListLimit,
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: !isWrite,
          target: {if (options['work'] != null) 'work_id': options['work']},
          result: {'change_sets': res.items},
          page: res.page,
        );

      case 'inspect_change_set':
        final csId = _reqOpt(options, 'change-set');
        final res = store.inspectChangeSet(csId);
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: true,
          target: {'change_set_id': csId},
          result: res,
        );

      case 'read_proposal':
        final propId = _reqOpt(options, 'proposal');
        final res = store.readProposal(
          propId,
          version: _optInt(options, 'version'),
          includeBodies: !flags.contains('no-bodies'),
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: true,
          target: {'proposal_id': propId},
          result: res,
        );

      case 'diff_proposal':
        final propId = _reqOpt(options, 'proposal');
        final res = store.diffProposal(
          propId,
          version: _optInt(options, 'version'),
          maxHunks: _optInt(options, 'max-hunks') ?? defaultDiffMaxHunks,
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: true,
          target: {'proposal_id': propId},
          result: res,
        );

      case 'list_ai_audit':
        final res = store.listAiAudit(
          sessionId: options['session'],
          changeSetId: options['change-set'],
          workId: options['work'],
          offset: _optInt(options, 'offset') ?? 0,
          limit: _optInt(options, 'limit') ?? defaultAuditListLimit,
        );
        return encodeWorkApiSuccess(
          command: command,
          sourceTarget: store.targetPath,
          storageFormat: store.storageFormat,
          readOnly: true,
          result: {'events': res.items},
          page: res.page,
        );

      default:
        throw WorkApiException(
          WorkApiErrorCode.invalidArguments,
          '未対応のコマンドです: $command',
        );
    }
  } finally {
    store.close();
  }
}
