import 'dart:convert';

import 'work_api.dart';
import 'work_cli_proposals.dart';
import 'work_proposal_store.dart';
import 'work_reader.dart';

const String cliProgramName = '創作机CLI';

Map<String, Object?> buildHelpPayload() => {
  'program': cliProgramName,
  'api_version': workApiVersion,
  'read_only': true,
  'author_only_excluded_operations': [
    'apply_ai_proposal',
    'reject_ai_proposal',
    'undo_applied_proposal',
    'redo_applied_proposal',
    'confirm_proposal',
  ],
  'commands': [
    {
      'name': 'list_works',
      'summary': '指定ライブラリまたはプロジェクト内の有効な作品一覧を取得する',
      'required': ['--target <path>'],
      'optional': ['--compact', '--verbose'],
    },
    {
      'name': 'list_documents',
      'summary': '指定作品の可視フォルダ・文書一覧を階層順で取得する',
      'required': ['--target <path>', '--work <work_id>'],
      'optional': [
        '--offset <int=0>',
        '--limit <int=$defaultDocumentListLimit, max=$maxDocumentListLimit>',
        '--compact',
        '--verbose',
      ],
    },
    {
      'name': 'read_document',
      'summary': '指定文書の本文（部分取得または明示全文取得）と保存状態・識別情報を取得する',
      'required': ['--target <path>', '--work <work_id>', '--doc <doc_id>'],
      'optional': [
        '--source <latest|committed|draft>',
        '--offset <int=0>',
        '--length <int=$defaultReadSliceLength, max=$maxReadSliceLength>',
        '--full',
        '--max-chars <int=$defaultMaxFullChars>',
        '--compact',
        '--verbose',
      ],
    },
    {
      'name': 'inspect_document',
      'summary': '指定文書の保存状態・確定リビジョン・下書き有無・文字数・SHA-256・参照件数を取得する',
      'required': ['--target <path>', '--work <work_id>', '--doc <doc_id>'],
      'optional': ['--compact', '--verbose'],
    },
    {
      'name': 'search_text',
      'summary': '指定作品内を完全一致検索し、一致位置・前後文脈・本文識別情報・次ページカーソルを返す',
      'required': ['--target <path>', '--work <work_id>', '--query <text>'],
      'optional': [
        '--source <latest|committed>',
        '--cursor <token>',
        '--limit <int=$defaultSearchLimit, max=$maxSearchLimit>',
        '--compact',
        '--verbose',
      ],
    },
    {
      'name': 'list_revisions',
      'summary': '指定文書の確定履歴一覧を取得する',
      'required': ['--target <path>', '--work <work_id>', '--doc <doc_id>'],
      'optional': [
        '--offset <int=0>',
        '--limit <int=$defaultRevisionListLimit, max=$maxRevisionListLimit>',
        '--compact',
        '--verbose',
      ],
    },
    {
      'name': 'read_revision',
      'summary': '指定リビジョンの過去版本文を取得する（現在本文は変更しない）',
      'required': [
        '--target <path>',
        '--work <work_id>',
        '--doc <doc_id>',
        '--revision <int>',
      ],
      'optional': [
        '--offset <int=0>',
        '--length <int=$defaultReadSliceLength, max=$maxReadSliceLength>',
        '--full',
        '--max-chars <int=$defaultMaxFullChars>',
        '--compact',
        '--verbose',
      ],
    },
    {
      'name': 'help',
      'summary': 'コマンド仕様・エラーコード・終了コード一覧をJSONで返す',
      'required': [],
      'optional': ['--compact'],
    },
    ...buildProposalHelpCommands(),
  ],
  'error_codes': [
    for (final code in WorkApiErrorCode.values)
      {'code': code.wireName, 'exit_code': code.exitCode},
  ],
};

class _ParsedArgs {
  _ParsedArgs(this.command, this.options, this.flags);
  final String command;
  final Map<String, String> options;
  final Set<String> flags;
}

_ParsedArgs _parseArgs(List<String> args) {
  if (args.isEmpty) {
    return _ParsedArgs('help', const {}, const {});
  }
  final first = args.first;
  if (first == 'help' || first == '--help' || first == '-h') {
    final flags = <String>{};
    for (var i = 1; i < args.length; i++) {
      if (args[i] == '--compact') {
        flags.add('compact');
      } else if (args[i] == '--verbose') {
        flags.add('verbose');
      } else {
        throw WorkApiException(
          WorkApiErrorCode.invalidArguments,
          'helpコマンドに未対応の引数があります: ${args[i]}',
        );
      }
    }
    return _ParsedArgs('help', const {}, flags);
  }
  final command = first;
  final options = <String, String>{};
  final flags = <String>{};
  const valueOptions = {
    'target',
    'work',
    'doc',
    'source',
    'offset',
    'length',
    'max-chars',
    'limit',
    'query',
    'cursor',
    'revision',
    'request-id',
    'session',
    'agent',
    'summary',
    'request-ref',
    'parent-change-set',
    'change-set',
    'proposal',
    'expected-version',
    'expected-generation',
    'rationale',
    'title',
    'parent-folder',
    'position',
    'proposed-doc-id',
    'base-identity-file',
    'body-file',
    'payload-file',
    'status',
    'version',
    'max-hunks',
    'audit-session',
    'audit-agent',
  };
  const flagOptions = {
    'full',
    'compact',
    'verbose',
    'body-stdin',
    'payload-stdin',
    'no-bodies',
  };

  var i = 1;
  while (i < args.length) {
    final token = args[i];
    if (!token.startsWith('--')) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '不明な位置引数です: $token',
      );
    }
    final raw = token.substring(2);
    final eq = raw.indexOf('=');
    final name = eq >= 0 ? raw.substring(0, eq) : raw;
    if (flagOptions.contains(name)) {
      if (eq >= 0) {
        throw WorkApiException(
          WorkApiErrorCode.invalidArguments,
          'フラグ --$name に値は指定できません。',
        );
      }
      flags.add(name);
      i += 1;
      continue;
    }
    if (!valueOptions.contains(name)) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '未定義のオプションです: --$name',
      );
    }
    if (options.containsKey(name)) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'オプション --$name が重複指定されています。',
      );
    }
    if (eq >= 0) {
      options[name] = raw.substring(eq + 1);
      i += 1;
    } else {
      if (i + 1 >= args.length) {
        throw WorkApiException(
          WorkApiErrorCode.invalidArguments,
          'オプション --$name の値が不足しています。',
        );
      }
      final nextToken = args[i + 1];
      if (nextToken.startsWith('--')) {
        final nextRaw = nextToken.substring(2);
        final nextEq = nextRaw.indexOf('=');
        final nextName = nextEq >= 0 ? nextRaw.substring(0, nextEq) : nextRaw;
        if (valueOptions.contains(nextName) || flagOptions.contains(nextName)) {
          throw WorkApiException(
            WorkApiErrorCode.invalidArguments,
            'オプション --$name の値が不足しています（"--" で始まる値を渡す場合は --$name=$nextToken 形式で指定してください）。',
          );
        }
      }
      options[name] = nextToken;
      i += 2;
    }
  }
  return _ParsedArgs(command, options, flags);
}

String _requireOption(_ParsedArgs parsed, String name) {
  final value = parsed.options[name];
  if (value == null || value.isEmpty) {
    throw WorkApiException(
      WorkApiErrorCode.invalidArguments,
      '必須オプション --$name を指定してください。',
    );
  }
  return value;
}

int _parseIntOption(
  _ParsedArgs parsed,
  String name, {
  int? defaultValue,
  bool required = false,
}) {
  final raw = parsed.options[name];
  if (raw == null) {
    if (required) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '必須オプション --$name を指定してください。',
      );
    }
    return defaultValue!;
  }
  final value = int.tryParse(raw);
  if (value == null) {
    throw WorkApiException(
      WorkApiErrorCode.invalidArguments,
      'オプション --$name には整数を指定してください: $raw',
    );
  }
  return value;
}

int? _parseOptionalInt(_ParsedArgs parsed, String name) {
  final raw = parsed.options[name];
  if (raw == null) return null;
  final value = int.tryParse(raw);
  if (value == null) {
    throw WorkApiException(
      WorkApiErrorCode.invalidArguments,
      'オプション --$name には整数を指定してください: $raw',
    );
  }
  return value;
}

void _rejectUnexpectedOptions(
  _ParsedArgs parsed,
  Set<String> allowedOptions,
  Set<String> allowedFlags,
) {
  for (final key in parsed.options.keys) {
    if (!allowedOptions.contains(key)) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'コマンド ${parsed.command} では --$key を使用できません。',
      );
    }
  }
  for (final flag in parsed.flags) {
    if (!allowedFlags.contains(flag)) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'コマンド ${parsed.command} では --$flag を使用できません。',
      );
    }
  }
}

void _validateCommandArgsBeforeOpen(_ParsedArgs parsed) {
  switch (parsed.command) {
    case 'list_works':
      _rejectUnexpectedOptions(parsed, const {'target'}, const {
        'compact',
        'verbose',
      });
    case 'list_documents':
      _rejectUnexpectedOptions(
        parsed,
        const {'target', 'work', 'offset', 'limit'},
        const {'compact', 'verbose'},
      );
      _requireOption(parsed, 'work');
      _parseIntOption(parsed, 'offset', defaultValue: 0);
      _parseIntOption(parsed, 'limit', defaultValue: defaultDocumentListLimit);
    case 'read_document':
      _rejectUnexpectedOptions(
        parsed,
        const {
          'target',
          'work',
          'doc',
          'source',
          'offset',
          'length',
          'max-chars',
          'audit-session',
          'audit-agent',
          'change-set',
          'request-id',
        },
        const {'full', 'compact', 'verbose'},
      );
      _requireOption(parsed, 'work');
      _requireOption(parsed, 'doc');
      if (parsed.options.containsKey('audit-session') &&
          !parsed.options.containsKey('audit-agent')) {
        throw const WorkApiException(
          WorkApiErrorCode.invalidArguments,
          '--audit-session を指定する場合は --audit-agent も指定してください。',
        );
      }
      if (BodyReadPreference.parse(parsed.options['source']) == null) {
        throw WorkApiException(
          WorkApiErrorCode.invalidArguments,
          'sourceには latest / committed / draft のいずれかを指定してください: ${parsed.options['source']}',
        );
      }
      _parseIntOption(parsed, 'offset', defaultValue: 0);
      _parseOptionalInt(parsed, 'length');
      _parseOptionalInt(parsed, 'max-chars');
    case 'inspect_document':
      _rejectUnexpectedOptions(
        parsed,
        const {'target', 'work', 'doc'},
        const {'compact', 'verbose'},
      );
      _requireOption(parsed, 'work');
      _requireOption(parsed, 'doc');
    case 'search_text':
      _rejectUnexpectedOptions(
        parsed,
        const {'target', 'work', 'query', 'source', 'cursor', 'limit'},
        const {'compact', 'verbose'},
      );
      _requireOption(parsed, 'work');
      _requireOption(parsed, 'query');
      final src = BodyReadPreference.parse(parsed.options['source']);
      if (src == null || src == BodyReadPreference.draft) {
        throw WorkApiException(
          WorkApiErrorCode.invalidArguments,
          'sourceには latest / committed のいずれかを指定してください: ${parsed.options['source']}',
        );
      }
      _parseIntOption(parsed, 'limit', defaultValue: defaultSearchLimit);
    case 'list_revisions':
      _rejectUnexpectedOptions(
        parsed,
        const {'target', 'work', 'doc', 'offset', 'limit'},
        const {'compact', 'verbose'},
      );
      _requireOption(parsed, 'work');
      _requireOption(parsed, 'doc');
      _parseIntOption(parsed, 'offset', defaultValue: 0);
      _parseIntOption(parsed, 'limit', defaultValue: defaultRevisionListLimit);
    case 'read_revision':
      _rejectUnexpectedOptions(
        parsed,
        const {
          'target',
          'work',
          'doc',
          'revision',
          'offset',
          'length',
          'max-chars',
        },
        const {'full', 'compact', 'verbose'},
      );
      _requireOption(parsed, 'work');
      _requireOption(parsed, 'doc');
      _parseIntOption(parsed, 'revision', required: true);
      _parseIntOption(parsed, 'offset', defaultValue: 0);
      _parseOptionalInt(parsed, 'length');
      _parseOptionalInt(parsed, 'max-chars');
  }
}

Future<int> runWorkCli(
  List<String> args, {
  required StringSink out,
  required StringSink err,
  WorkReadOperations Function(String targetPath)? openReader,
  List<int> Function()? readStdin,
}) async {
  var command = args.isEmpty ? 'help' : args.first;
  String? targetPath;
  var compact = args.contains('--compact');
  var verbose = args.contains('--verbose');
  var isReadOnly =
      !proposalWriteCommands.contains(command) &&
      !args.any(
        (a) => a == '--audit-session' || a.startsWith('--audit-session='),
      );

  void writeJson(Map<String, Object?> payload) {
    out.writeln(compact ? jsonEncode(payload) : prettyJson(payload));
  }

  try {
    final parsed = _parseArgs(args);
    command = parsed.command;
    compact = parsed.flags.contains('compact');
    verbose = parsed.flags.contains('verbose');
    isReadOnly =
        !proposalWriteCommands.contains(command) &&
        !parsed.options.containsKey('audit-session');

    if (command == 'help') {
      writeJson(
        encodeWorkApiSuccess(
          command: 'help',
          sourceTarget: 'builtin',
          result: buildHelpPayload(),
        ),
      );
      return 0;
    }

    if (proposalWriteCommands.contains(command) ||
        proposalReadOnlyCommands.contains(command)) {
      targetPath = _requireOption(parsed, 'target');
      final response = executeProposalCommand(
        command: command,
        targetPath: targetPath,
        options: parsed.options,
        flags: parsed.flags,
        readStdin: readStdin,
      );
      writeJson(response);
      return 0;
    }

    const supportedCommands = {
      'list_works',
      'list_documents',
      'read_document',
      'inspect_document',
      'search_text',
      'list_revisions',
      'read_revision',
    };
    if (!supportedCommands.contains(command)) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '未対応のコマンドです: $command（help で一覧を確認できます）',
      );
    }

    targetPath = _requireOption(parsed, 'target');
    _validateCommandArgsBeforeOpen(parsed);

    // Audited read_document runs atomically in a single BEGIN IMMEDIATE transaction.
    if (command == 'read_document' &&
        parsed.options.containsKey('audit-session')) {
      final workId = _requireOption(parsed, 'work');
      final docId = _requireOption(parsed, 'doc');
      final source = BodyReadPreference.parse(parsed.options['source'])!;
      final offset = _parseIntOption(parsed, 'offset', defaultValue: 0);
      final length = _parseOptionalInt(parsed, 'length');
      final maxChars = _parseOptionalInt(parsed, 'max-chars');
      final full = parsed.flags.contains('full');
      final auditStore = SqliteProposalStore.openReadWrite(targetPath);
      try {
        final res = auditStore.readDocumentWithAudit(
          workId: workId,
          documentId: docId,
          sessionId: _requireOption(parsed, 'audit-session'),
          agentName: _requireOption(parsed, 'audit-agent'),
          source: source,
          offset: offset,
          length: length,
          full: full,
          maxFullChars: maxChars,
          changeSetId: parsed.options['change-set'],
          requestId: parsed.options['request-id'],
        );
        final slice = res.slice;
        writeJson(
          encodeWorkApiSuccess(
            command: command,
            sourceTarget: auditStore.targetPath,
            storageFormat: auditStore.storageFormat,
            readOnly: false,
            target: {'work_id': workId, 'document_id': docId},
            result: {
              ...slice.toJson(),
              'audit_event_id': res.auditEventId,
              'replayed': res.replayed,
            },
            page: PageInfo(
              returnedCount: slice.body.length,
              hasMore: slice.hasMore,
              totalCount: slice.identity.utf16Length,
              offset: slice.startOffset,
              limit: slice.requestedLength,
              nextOffset: slice.nextOffset,
            ),
          ),
        );
        return 0;
      } finally {
        auditStore.close();
      }
    }

    final reader = (openReader ?? SqliteWorkReader.open)(targetPath);
    try {
      switch (command) {
        case 'list_works':
          _rejectUnexpectedOptions(parsed, const {'target'}, const {
            'compact',
            'verbose',
          });
          final works = reader.listWorks();
          writeJson(
            encodeWorkApiSuccess(
              command: command,
              sourceTarget: reader.targetPath,
              storageFormat: reader.storageFormat,
              result: {
                'works': [for (final w in works) w.toJson()],
              },
              page: PageInfo(
                returnedCount: works.length,
                hasMore: false,
                totalCount: works.length,
              ),
            ),
          );
          return 0;

        case 'list_documents':
          _rejectUnexpectedOptions(
            parsed,
            const {'target', 'work', 'offset', 'limit'},
            const {'compact', 'verbose'},
          );
          final workId = _requireOption(parsed, 'work');
          final offset = _parseIntOption(parsed, 'offset', defaultValue: 0);
          final limit = _parseIntOption(
            parsed,
            'limit',
            defaultValue: defaultDocumentListLimit,
          );
          final res = reader.listDocuments(
            workId,
            offset: offset,
            limit: limit,
          );
          writeJson(
            encodeWorkApiSuccess(
              command: command,
              sourceTarget: reader.targetPath,
              storageFormat: reader.storageFormat,
              target: {'work_id': workId},
              result: {
                'items': [for (final item in res.items) item.toJson()],
              },
              page: res.page,
            ),
          );
          return 0;

        case 'read_document':
          final workId = _requireOption(parsed, 'work');
          final docId = _requireOption(parsed, 'doc');
          final source = BodyReadPreference.parse(parsed.options['source'])!;
          final offset = _parseIntOption(parsed, 'offset', defaultValue: 0);
          final length = _parseOptionalInt(parsed, 'length');
          final maxChars = _parseOptionalInt(parsed, 'max-chars');
          final full = parsed.flags.contains('full');
          final slice = reader.readDocument(
            workId,
            docId,
            source: source,
            offset: offset,
            length: length,
            full: full,
            maxFullChars: maxChars,
          );
          writeJson(
            encodeWorkApiSuccess(
              command: command,
              sourceTarget: reader.targetPath,
              storageFormat: reader.storageFormat,
              readOnly: true,
              target: {'work_id': workId, 'document_id': docId},
              result: slice.toJson(),
              page: PageInfo(
                returnedCount: slice.body.length,
                hasMore: slice.hasMore,
                totalCount: slice.identity.utf16Length,
                offset: slice.startOffset,
                limit: slice.requestedLength,
                nextOffset: slice.nextOffset,
              ),
            ),
          );
          return 0;

        case 'inspect_document':
          _rejectUnexpectedOptions(
            parsed,
            const {'target', 'work', 'doc'},
            const {'compact', 'verbose'},
          );
          final workId = _requireOption(parsed, 'work');
          final docId = _requireOption(parsed, 'doc');
          final info = reader.inspectDocument(workId, docId);
          writeJson(
            encodeWorkApiSuccess(
              command: command,
              sourceTarget: reader.targetPath,
              storageFormat: reader.storageFormat,
              target: {'work_id': workId, 'document_id': docId},
              result: info.toJson(),
            ),
          );
          return 0;

        case 'search_text':
          _rejectUnexpectedOptions(
            parsed,
            const {'target', 'work', 'query', 'source', 'cursor', 'limit'},
            const {'compact', 'verbose'},
          );
          final workId = _requireOption(parsed, 'work');
          final query = _requireOption(parsed, 'query');
          final source = BodyReadPreference.parse(parsed.options['source']);
          if (source == null) {
            throw WorkApiException(
              WorkApiErrorCode.invalidArguments,
              'sourceには latest / committed のいずれかを指定してください: ${parsed.options['source']}',
            );
          }
          final cursor = parsed.options['cursor'];
          final limit = _parseIntOption(
            parsed,
            'limit',
            defaultValue: defaultSearchLimit,
          );
          final found = await reader.searchText(
            workId,
            query,
            source: source,
            cursor: cursor,
            limit: limit,
          );
          writeJson(
            encodeWorkApiSuccess(
              command: command,
              sourceTarget: reader.targetPath,
              storageFormat: reader.storageFormat,
              target: {'work_id': workId},
              result: found.toJson(),
              page: found.page,
            ),
          );
          return 0;

        case 'list_revisions':
          _rejectUnexpectedOptions(
            parsed,
            const {'target', 'work', 'doc', 'offset', 'limit'},
            const {'compact', 'verbose'},
          );
          final workId = _requireOption(parsed, 'work');
          final docId = _requireOption(parsed, 'doc');
          final offset = _parseIntOption(parsed, 'offset', defaultValue: 0);
          final limit = _parseIntOption(
            parsed,
            'limit',
            defaultValue: defaultRevisionListLimit,
          );
          final revs = reader.listRevisions(
            workId,
            docId,
            offset: offset,
            limit: limit,
          );
          writeJson(
            encodeWorkApiSuccess(
              command: command,
              sourceTarget: reader.targetPath,
              storageFormat: reader.storageFormat,
              target: {'work_id': workId, 'document_id': docId},
              result: {
                'revisions': [for (final r in revs.items) r.toJson()],
              },
              page: revs.page,
            ),
          );
          return 0;

        case 'read_revision':
          _rejectUnexpectedOptions(
            parsed,
            const {
              'target',
              'work',
              'doc',
              'revision',
              'offset',
              'length',
              'max-chars',
            },
            const {'full', 'compact', 'verbose'},
          );
          final workId = _requireOption(parsed, 'work');
          final docId = _requireOption(parsed, 'doc');
          final revision = _parseIntOption(parsed, 'revision', required: true);
          final offset = _parseIntOption(parsed, 'offset', defaultValue: 0);
          final length = _parseOptionalInt(parsed, 'length');
          final maxChars = _parseOptionalInt(parsed, 'max-chars');
          final full = parsed.flags.contains('full');
          final slice = reader.readRevision(
            workId,
            docId,
            revision,
            offset: offset,
            length: length,
            full: full,
            maxFullChars: maxChars,
          );
          writeJson(
            encodeWorkApiSuccess(
              command: command,
              sourceTarget: reader.targetPath,
              storageFormat: reader.storageFormat,
              target: {
                'work_id': workId,
                'document_id': docId,
                'revision': revision,
              },
              result: slice.toJson(),
              page: PageInfo(
                returnedCount: slice.body.length,
                hasMore: slice.hasMore,
                totalCount: slice.identity.utf16Length,
                offset: slice.startOffset,
                limit: slice.requestedLength,
                nextOffset: slice.nextOffset,
              ),
            ),
          );
          return 0;
      }
      return 0;
    } finally {
      reader.close();
    }
  } on WorkApiException catch (e, st) {
    if (verbose) {
      err.writeln('[diagnostic] ${e.code.wireName}: ${e.message}');
      err.writeln(st);
    }
    writeJson(
      encodeWorkApiError(
        command: command,
        sourceTarget: targetPath,
        readOnly: isReadOnly,
        error: e,
      ),
    );
    return e.code.exitCode;
  } catch (e, st) {
    if (verbose) {
      err.writeln('[diagnostic] INTERNAL_ERROR: $e');
      err.writeln(st);
    }
    writeJson(
      encodeWorkApiError(
        command: command,
        sourceTarget: targetPath,
        readOnly: isReadOnly,
        error: WorkApiException(
          WorkApiErrorCode.internalError,
          '予期しない内部エラーが発生しました: $e',
        ),
      ),
    );
    return WorkApiErrorCode.internalError.exitCode;
  }
}
