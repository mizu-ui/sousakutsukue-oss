import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'ai_proposal_schema.dart';
import 'author_review_schema.dart';
import 'editor_project_format.dart';
import 'manuscript_notation.dart';
import 'manuscript_search.dart';
import 'sqlite_open.dart';
import 'store.dart';
import 'work_api.dart';
import 'work_reader.dart';

const int maxProposalBodyUtf8Bytes = 2 * 1024 * 1024; // 2 MiB
const int maxDbBytesBeforeProposalWrite = 60 * 1024 * 1024; // 60 MiB (guards 64 MiB ZIP cap)
const int defaultChangeSetListLimit = 50;
const int maxChangeSetListLimit = 200;
const int defaultAuditListLimit = 100;
const int maxAuditListLimit = 500;
const int defaultDiffMaxHunks = 100;

const _uuid = Uuid();

/// Pure-Dart AI proposal, audit, and explicit schema migration store.
///
/// Security boundary:
/// - Writes ONLY to `ai_*` tables (and `PRAGMA user_version` during explicit
///   schema migration).
/// - NEVER modifies `works`, `nodes`, `documents`, `revisions`, `drafts`,
///   `revision_decoration`, `draft_decoration`, `revision_reference`,
///   `draft_reference`, `settings`, or `editor_state`.
/// - Exposes zero author-decision operations (apply / reject / undo / redo /
///   confirm).
class SqliteProposalStore {
  SqliteProposalStore._({
    required Database db,
    required this.storageFormat,
    required this.targetPath,
    required this.schemaVersion,
    required this.hasProposalSchema,
    this.projectId,
    String? originSeal,
  }) : _db = db,
       _originSeal = originSeal;

  final Database _db;
  final String? _originSeal;

  final WorkStorageFormat storageFormat;
  final String targetPath;
  int schemaVersion;
  bool hasProposalSchema;
  final String? projectId;
  bool _closed = false;

  static SqliteProposalStore openReadOnly(String rawTargetPath) =>
      _open(rawTargetPath, readOnly: true);

  static SqliteProposalStore openReadWrite(String rawTargetPath) =>
      _open(rawTargetPath, readOnly: false);

  static SqliteProposalStore _open(
    String rawTargetPath, {
    required bool readOnly,
  }) {
    // First validate authenticity and integrity using the strict read-only reader.
    final verifiedReader = SqliteWorkReader.open(rawTargetPath);
    final resolvedPath = verifiedReader.targetPath;
    final format = verifiedReader.storageFormat;
    final projId = verifiedReader.projectId;
    verifiedReader.close();

    String? seal;
    if (format == WorkStorageFormat.editorProject) {
      final originFile = File.fromUri(
        File(resolvedPath).parent.uri.resolve('origin.json'),
      );
      seal = sha256.convert(originFile.readAsBytesSync()).toString();
    }

    Database db;
    try {
      db = openSqliteDatabase(
        resolvedPath,
        mode: readOnly ? OpenMode.readOnly : OpenMode.readWrite,
      );
    } on SqliteException catch (e) {
      throw _classifySqlite(
        e,
        readOnly
            ? 'SQLiteを読取専用モードで開けませんでした。'
            : 'SQLiteを書込み可能モードで開けませんでした。',
      );
    }

    try {
      db.execute(
        readOnly
            ? 'PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=4000'
            : 'PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; PRAGMA recursive_triggers=ON; PRAGMA busy_timeout=4000; PRAGMA synchronous=FULL',
      );
      // Verify schema & authenticity on this actual connection inside a transaction.
      db.execute('BEGIN');
      late final int userVersion;
      try {
        userVersion =
            db.select('PRAGMA user_version').single.values.single as int;
        if (format == WorkStorageFormat.legacyLibrary) {
          Store.verifySchema(db);
        } else {
          verifiedEditorTicket(db, originSeal: seal);
          if (userVersion != editorProjectVersion &&
              userVersion != editorProjectProposalVersion &&
              userVersion != editorProjectAuthorReviewVersion) {
            throw WorkApiException(
              WorkApiErrorCode.unsupportedFormat,
              '非対応のプロジェクトDBスキーマ版（v$userVersion）です。',
            );
          }
          // Verify all required editor_touch_* triggers exist on this actual
          // write connection so no unexpected trigger drops or side effects pass.
          final triggers = <String>{
            for (final r in db.select(
              "SELECT name FROM sqlite_schema WHERE type='trigger'",
            ))
              r['name'] as String,
          };
          for (final table in const [
            'works',
            'nodes',
            'documents',
            'revisions',
            'drafts',
            'revision_decoration',
            'draft_decoration',
            'revision_reference',
            'draft_reference',
            'settings',
            'migration_metadata',
            'project_import',
            'import_intent',
            'import_receipt',
            'normal_import',
            'legacy_raw',
          ]) {
            for (final verb in const ['insert', 'update', 'delete']) {
              if (!triggers.contains('editor_touch_${table}_$verb')) {
                throw WorkApiException(
                  WorkApiErrorCode.databaseUnreadable,
                  'プロジェクトDBの必須トリガーが欠落しています: editor_touch_${table}_$verb',
                );
              }
            }
          }
          if (userVersion == editorProjectAuthorReviewVersion) {
            for (final table in const [
              'author_content_blobs',
              'author_proposal_events',
              'author_proposal_states',
            ]) {
              for (final verb in const ['insert', 'update', 'delete']) {
                if (!triggers.contains('editor_touch_${table}_$verb')) {
                  throw WorkApiException(
                    WorkApiErrorCode.databaseUnreadable,
                    'プロジェクトDBの作者判断必須トリガーが欠落しています: editor_touch_${table}_$verb',
                  );
                }
              }
            }
          }
        }
      } finally {
        if (!db.autocommit) db.execute('ROLLBACK');
      }
      final hasSchema = format == WorkStorageFormat.legacyLibrary
          ? (userVersion == legacyProposalSchemaVersion ||
                userVersion == legacyAuthorReviewSchemaVersion)
          : (userVersion == editorProjectProposalVersion ||
                userVersion == editorProjectAuthorReviewVersion);
      return SqliteProposalStore._(
        db: db,
        storageFormat: format,
        targetPath: resolvedPath,
        schemaVersion: userVersion,
        hasProposalSchema: hasSchema,
        projectId: projId,
        originSeal: seal,
      );
    } catch (e) {
      db.close();
      if (e is WorkApiException) rethrow;
      if (e is SqliteException) {
        throw _classifySqlite(e, 'SQLiteの初期化に失敗しました。');
      }
      throw WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        'データベースの初期化に失敗しました: $e',
      );
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _db.close();
  }

  static WorkApiException _classifySqlite(SqliteException e, String fallback) {
    if (e.resultCode == 5 || e.resultCode == 6) {
      return WorkApiException(
        WorkApiErrorCode.storageConflict,
        'データベースが他プロセスによりロックされています。しばらく待ってから再試行してください。',
        details: {'sqlite_code': e.extendedResultCode},
      );
    }
    if (e.message.contains('immutable') || e.message.contains('append-only') ||
        e.message.contains('submitted') || e.message.contains('cannot move')) {
      return WorkApiException(
        WorkApiErrorCode.immutableProposal,
        '提出済み変更案または不変監査領域は変更できません (${e.message})',
      );
    }
    return WorkApiException(
      WorkApiErrorCode.databaseUnreadable,
      '$fallback (${e.message})',
      details: {'sqlite_code': e.extendedResultCode},
    );
  }

  /// Validates UTF-8 bytes without losing leading BOM or altering line endings,
  /// and rejects malformed UTF-8 or lone UTF-16 surrogates.
  static String decodeStrictUtf8Body(List<int> bytes) {
    if (bytes.length > maxProposalBodyUtf8Bytes) {
      throw WorkApiException(
        WorkApiErrorCode.limitExceeded,
        '提案本文のUTF-8バイト長（${bytes.length}）が上限（$maxProposalBodyUtf8Bytes）を超えています。',
        details: {
          'bytes': bytes.length,
          'max_bytes': maxProposalBodyUtf8Bytes,
        },
      );
    }
    final String text;
    try {
      // Dart's utf8.decode strips a leading UTF-8 BOM (EF BB BF). Count and
      // strip ALL consecutive leading BOM sequences before decoding, then
      // prepend the exact same number of U+FEFF code units so multiple leading
      // BOMs (e.g. U+FEFF U+FEFF X) round-trip identically.
      var bomCount = 0;
      var start = 0;
      while (start + 2 < bytes.length &&
          bytes[start] == 0xEF &&
          bytes[start + 1] == 0xBB &&
          bytes[start + 2] == 0xBF) {
        bomCount++;
        start += 3;
      }
      final decoded = utf8.decode(
        start == 0 ? bytes : bytes.sublist(start),
        allowMalformed: false,
      );
      text = bomCount == 0 ? decoded : '${'\uFEFF' * bomCount}$decoded';
    } on FormatException {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '提案本文が不正なUTF-8バイト列です。',
      );
    }
    validateNoLoneSurrogates(text);
    return text;
  }

  static void validateNoLoneSurrogates(String text) {
    for (var i = 0; i < text.length; i++) {
      final u = text.codeUnitAt(i);
      if (u >= 0xD800 && u <= 0xDBFF) {
        if (i + 1 >= text.length) {
          throw const WorkApiException(
            WorkApiErrorCode.invalidArguments,
            '提案本文に孤立した上位サロゲートが含まれています。',
          );
        }
        final next = text.codeUnitAt(i + 1);
        if (next < 0xDC00 || next > 0xDFFF) {
          throw const WorkApiException(
            WorkApiErrorCode.invalidArguments,
            '提案本文に孤立した上位サロゲートが含まれています。',
          );
        }
        i += 1;
      } else if (u >= 0xDC00 && u <= 0xDFFF) {
        throw const WorkApiException(
          WorkApiErrorCode.invalidArguments,
          '提案本文に孤立した下位サロゲートが含まれています。',
        );
      }
    }
  }

  void _requireProposalSchema() {
    if (!hasProposalSchema) {
      throw WorkApiException(
        WorkApiErrorCode.schemaMigrationRequired,
        'AI変更案テーブルが未導入のスキーマ（v$schemaVersion）です。明示的に migrate_proposal_schema を実行してください。',
        details: {
          'storage_format': storageFormat.wireName,
          'current_schema_version': schemaVersion,
          'required_schema_version':
              storageFormat == WorkStorageFormat.legacyLibrary
              ? legacyProposalSchemaVersion
              : editorProjectProposalVersion,
        },
      );
    }
  }

  void _checkDbCapacityInTx() {
    final pageCount =
        _db.select('PRAGMA page_count').single.values.single as int;
    final pageSize = _db.select('PRAGMA page_size').single.values.single as int;
    final totalBytes = pageCount * pageSize;
    if (totalBytes > maxDbBytesBeforeProposalWrite) {
      throw WorkApiException(
        WorkApiErrorCode.limitExceeded,
        'SQLiteファイルサイズ（$totalBytes bytes）が提案書込み保護上限（$maxDbBytesBeforeProposalWrite bytes）を超えています。',
        details: {
          'db_bytes': totalBytes,
          'limit_bytes': maxDbBytesBeforeProposalWrite,
        },
      );
    }
  }

  int? _verifyEditorStateInTx() {
    if (storageFormat != WorkStorageFormat.editorProject) return null;
    try {
      return verifiedEditorTicket(_db, originSeal: _originSeal);
    } on FormatException catch (e) {
      throw WorkApiException(WorkApiErrorCode.storageConflict, e.message);
    }
  }

  /// Explicitly migrates legacy v3 -> v4 or editor_project v2 -> v3 inside
  /// a single `BEGIN IMMEDIATE` transaction. Rolls back cleanly on any failure.
  Map<String, Object?> migrateProposalSchema({
    required String requestId,
    required String sessionId,
    required String agentName,
    void Function()? onBeforeCommit,
  }) {
    _requireNonEmpty(requestId, 'request_id');
    _requireNonEmpty(sessionId, 'session_id');
    _requireNonEmpty(agentName, 'agent');

    final payloadSha = _canonicalHash({
      'command': 'migrate_proposal_schema',
      'target': targetPath,
      'session_id': sessionId,
      'agent': agentName,
    });

    try {
      _db.execute('BEGIN IMMEDIATE');
      try {
        final ticket = _verifyEditorStateInTx();
        _checkDbCapacityInTx();
        final currentVer =
            _db.select('PRAGMA user_version').single.values.single as int;
        final targetVer = storageFormat == WorkStorageFormat.legacyLibrary
            ? legacyProposalSchemaVersion
            : editorProjectProposalVersion;

        if (currentVer >= targetVer) {
          hasProposalSchema = true;
          schemaVersion = currentVer;
          final replayed = _checkIdempotencyInTx(
            requestId: requestId,
            command: 'migrate_proposal_schema',
            payloadSha: payloadSha,
          );
          if (replayed != null) {
            _db.execute('ROLLBACK');
            return {...replayed, 'replayed': true};
          }
          final response = <String, Object?>{
            'migrated': false,
            'already_migrated': true,
            'storage_format': storageFormat.wireName,
            'previous_schema_version': currentVer,
            'schema_version': currentVer,
            'request_id': requestId,
          };
          _saveIdempotencyInTx(
            requestId: requestId,
            command: 'migrate_proposal_schema',
            payloadSha: payloadSha,
            response: response,
          );
          _insertAuditInTx(
            sessionId: sessionId,
            agentName: agentName,
            operation: 'migrate_proposal_schema',
            requestId: requestId,
            outcome: 'success',
            detail: {'migrated': false, 'schema_version': currentVer},
          );
          onBeforeCommit?.call();
          _db.execute('COMMIT');
          return response;
        }

        final expectedOld = storageFormat == WorkStorageFormat.legacyLibrary
            ? 3
            : editorProjectVersion;
        if (currentVer != expectedOld) {
          throw WorkApiException(
            WorkApiErrorCode.unsupportedFormat,
            '移行元のスキーマ版（v$currentVer）は未対応です。v$expectedOld が必要です。',
          );
        }

        _db.execute(aiProposalSchema);
        _db.execute('PRAGMA user_version=$targetVer');

        if (storageFormat == WorkStorageFormat.legacyLibrary) {
          try {
            Store.verifySchema(_db);
            Store.integrity(_db);
          } on FormatException catch (e) {
            throw WorkApiException(
              WorkApiErrorCode.databaseUnreadable,
              '移行後のスキーマ整合性検証に失敗しました: ${e.message}',
            );
          }
        } else {
          Store.integrity(_db);
          if (_verifyEditorStateInTx() != ticket) {
            throw const WorkApiException(
              WorkApiErrorCode.databaseUnreadable,
              '移行中に editor_state が意図せず変化しました。',
            );
          }
        }

        final response = <String, Object?>{
          'migrated': true,
          'already_migrated': false,
          'storage_format': storageFormat.wireName,
          'previous_schema_version': currentVer,
          'schema_version': targetVer,
          'request_id': requestId,
        };
        _saveIdempotencyInTx(
          requestId: requestId,
          command: 'migrate_proposal_schema',
          payloadSha: payloadSha,
          response: response,
        );
        _insertAuditInTx(
          sessionId: sessionId,
          agentName: agentName,
          operation: 'migrate_proposal_schema',
          requestId: requestId,
          outcome: 'success',
          detail: {
            'migrated': true,
            'previous_schema_version': currentVer,
            'schema_version': targetVer,
          },
        );
        onBeforeCommit?.call();
        _db.execute('COMMIT');
        schemaVersion = targetVer;
        hasProposalSchema = true;
        return response;
      } catch (_) {
        if (!_db.autocommit) _db.execute('ROLLBACK');
        rethrow;
      }
    } on WorkApiException {
      rethrow;
    } on SqliteException catch (e) {
      throw _classifySqlite(e, 'スキーマ移行に失敗しました。');
    }
  }

  /// Creates a new AI change set in `drafting` status.
  Map<String, Object?> createChangeSet({
    required String requestId,
    required String workId,
    required String sessionId,
    required String agentName,
    required String summary,
    String? requestRef,
    String? parentChangeSetId,
    void Function()? onBeforeCommit,
  }) {
    _requireProposalSchema();
    _requireNonEmpty(requestId, 'request_id');
    _requireNonEmpty(workId, 'work_id');
    _requireNonEmpty(sessionId, 'session_id');
    _requireNonEmpty(agentName, 'agent');
    _requireNonEmpty(summary, 'summary');

    final payloadSha = _canonicalHash({
      'command': 'create_change_set',
      'target': targetPath,
      'work_id': workId,
      'session_id': sessionId,
      'agent': agentName,
      'summary': summary,
      'request_ref': requestRef,
      'parent_change_set_id': parentChangeSetId,
    });

    return _runIdempotentWrite(
      requestId: requestId,
      command: 'create_change_set',
      payloadSha: payloadSha,
      sessionId: sessionId,
      agentName: agentName,
      workId: workId,
      onBeforeCommit: onBeforeCommit,
      action: (ticket) {
        _requireActiveWorkInTx(workId);
        if (parentChangeSetId != null) {
          final parent = _db.select(
            'SELECT id, work_id FROM ai_change_sets WHERE id=?',
            [parentChangeSetId],
          ).firstOrNull;
          if (parent == null || parent['work_id'] != workId) {
            throw WorkApiException(
              WorkApiErrorCode.invalidArguments,
              '指定された親変更セットが見つからないか作品が一致しません: $parentChangeSetId',
            );
          }
        }
        final now = _nowUtc();
        final id = _uuid.v4();
        _db.execute(
          '''
          INSERT INTO ai_change_sets(
            id, work_id, project_id, agent_name, session_id, summary,
            request_ref, status, generation, schema_version,
            source_origin_seal, source_editor_ticket, created_request_id,
            parent_change_set_id, created_at, updated_at
          ) VALUES(?,?,?,?,?,?,?,'drafting',1,?,?,?,?,?,?,?)
          ''',
          [
            id,
            workId,
            projectId,
            agentName,
            sessionId,
            summary,
            requestRef,
            schemaVersion,
            _originSeal,
            ticket,
            requestId,
            parentChangeSetId,
            now,
            now,
          ],
        );
        final result = <String, Object?>{
          'change_set_id': id,
          'work_id': workId,
          'project_id': projectId,
          'agent_name': agentName,
          'session_id': sessionId,
          'summary': summary,
          'request_ref': requestRef,
          'status': 'drafting',
          'generation': 1,
          'schema_version': schemaVersion,
          'source_origin_seal': _originSeal,
          'source_editor_ticket': ticket,
          'parent_change_set_id': parentChangeSetId,
          'created_request_id': requestId,
          'created_at': now,
          'updated_at': now,
        };
        _insertAuditInTx(
          sessionId: sessionId,
          agentName: agentName,
          changeSetId: id,
          operation: 'create_change_set',
          workId: workId,
          requestId: requestId,
          outcome: 'success',
          detail: {'summary_length': summary.length},
        );
        return result;
      },
    );
  }

  /// Registers an edit proposal for an existing document, atomically verifying
  /// [baseIdentity] against live DB state inside the same `BEGIN IMMEDIATE`
  /// transaction.
  Map<String, Object?> addEditProposal({
    required String requestId,
    required String changeSetId,
    required String sessionId,
    required String agentName,
    required BodyIdentity baseIdentity,
    required String proposedBody,
    required String rationale,
    void Function()? onBeforeCommit,
  }) {
    _requireProposalSchema();
    _requireNonEmpty(requestId, 'request_id');
    _requireNonEmpty(changeSetId, 'change_set_id');
    _requireNonEmpty(sessionId, 'session_id');
    _requireNonEmpty(agentName, 'agent');
    _requireNonEmpty(rationale, 'rationale');
    validateNoLoneSurrogates(proposedBody);

    final proposedSha = _sha256Utf8(proposedBody);
    final proposedFp = searchFingerprint(proposedBody);
    final payloadSha = _canonicalHash({
      'command': 'add_edit_proposal',
      'target': targetPath,
      'change_set_id': changeSetId,
      'session_id': sessionId,
      'agent': agentName,
      'base_identity': baseIdentity.toJson(),
      'proposed_body_sha256': proposedSha,
      'rationale': rationale,
    });

    return _runIdempotentWrite(
      requestId: requestId,
      command: 'add_edit_proposal',
      payloadSha: payloadSha,
      sessionId: sessionId,
      agentName: agentName,
      changeSetId: changeSetId,
      workId: baseIdentity.workId,
      documentId: baseIdentity.documentId,
      onBeforeCommit: onBeforeCommit,
      action: (ticket) {
        final cs = _requireDraftingChangeSetInTx(changeSetId);
        final workId = cs['work_id'] as String;
        if (baseIdentity.workId != workId) {
          throw WorkApiException(
            WorkApiErrorCode.documentNotInWork,
            '変更セットの作品ID（$workId）と基準文書の作品ID（${baseIdentity.workId}）が一致しません。',
          );
        }

        // Check duplicate edit proposal for same document in same change set.
        final existing = _db.select(
          "SELECT id FROM ai_proposals WHERE change_set_id=? AND kind='edit_document' AND target_document_id=?",
          [changeSetId, baseIdentity.documentId],
        ).firstOrNull;
        if (existing != null) {
          throw WorkApiException(
            WorkApiErrorCode.storageConflict,
            'この変更セットには既に同一文書への編集案（${existing['id']}）が存在します。修正には revise_proposal を使用してください。',
            details: {'existing_proposal_id': existing['id']},
          );
        }

        final verified = _verifyBaseIdentityInTx(
          workId: workId,
          baseIdentity: baseIdentity,
          currentTicket: ticket,
        );
        final now = _nowUtc();
        _storeBlobInTx(
          sha256Hex: verified.identity.bodySha256,
          body: verified.body,
          fingerprint: verified.identity.bodyFingerprint,
          now: now,
        );
        _storeBlobInTx(
          sha256Hex: proposedSha,
          body: proposedBody,
          fingerprint: proposedFp,
          now: now,
        );

        final baseDecorations = _captureBaseDecorationsInTx(
          documentId: baseIdentity.documentId,
          committedRevision: verified.identity.committedRevision,
          draftId: verified.identity.draftId,
          body: verified.body,
        );
        final proposedDecorations = _analyzeProposedDecorations(
          proposedBody: proposedBody,
          baseDecorations: baseDecorations,
        );
        final conflictCheck = <String, Object?>{
          'verified_at': now,
          'matched': true,
          'checked_source_kind': verified.identity.sourceKind.wireName,
          'checked_committed_revision': verified.identity.committedRevision,
          'checked_draft_id': verified.identity.draftId,
          'checked_editor_ticket': ticket,
          'gui_unsaved_state': GuiUnsavedState.unknown.wireName,
        };

        final proposalId = _uuid.v4();
        _db.execute(
          '''
          INSERT INTO ai_proposals(
            id, change_set_id, work_id, kind, target_document_id,
            current_version, created_at, updated_at
          ) VALUES(?,?,?,'edit_document',?,1,?,?)
          ''',
          [proposalId, changeSetId, workId, baseIdentity.documentId, now, now],
        );
        _db.execute(
          '''
          INSERT INTO ai_proposal_versions(
            proposal_id, version, rationale, agent_name, request_id,
            base_committed_revision, base_read_revision, base_source_kind,
            base_draft_id, base_draft_updated_at, base_body_sha256,
            base_body_fingerprint, base_utf16_length, base_body_is_null,
            base_origin_seal, base_editor_ticket, base_decorations_json,
            proposed_body_sha256, proposed_body_fingerprint,
            proposed_utf16_length, proposed_decorations_json,
            conflict_check_json, created_at
          ) VALUES(?,1,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
          ''',
          [
            proposalId,
            rationale,
            agentName,
            requestId,
            verified.identity.committedRevision,
            baseIdentity.revisionNumber ?? verified.identity.committedRevision,
            verified.identity.sourceKind.wireName,
            verified.identity.draftId,
            verified.identity.draftUpdatedAt,
            verified.identity.bodySha256,
            verified.identity.bodyFingerprint,
            verified.identity.utf16Length,
            verified.identity.bodyIsNull ? 1 : 0,
            _originSeal,
            ticket,
            jsonEncode(baseDecorations),
            proposedSha,
            proposedFp,
            proposedBody.length,
            jsonEncode(proposedDecorations),
            jsonEncode(conflictCheck),
            now,
          ],
        );
        final nextGen = _bumpChangeSetGenerationInTx(changeSetId, now);

        final afterIdentity = <String, Object?>{
          'proposal_id': proposalId,
          'proposal_version': 1,
          'proposed_body_sha256': proposedSha,
          'proposed_body_fingerprint': proposedFp,
          'proposed_utf16_length': proposedBody.length,
        };
        _insertAuditInTx(
          sessionId: sessionId,
          agentName: agentName,
          changeSetId: changeSetId,
          operation: 'add_edit_proposal',
          workId: workId,
          documentId: baseIdentity.documentId,
          proposalId: proposalId,
          proposalVersion: 1,
          requestId: requestId,
          outcome: 'success',
          beforeIdentity: verified.identity.toJson(),
          afterIdentity: afterIdentity,
          detail: {
            'reference_review_required_count':
                proposedDecorations['review_required_reference_count'],
          },
        );
        return {
          'change_set_id': changeSetId,
          'change_set_generation': nextGen,
          'proposal_id': proposalId,
          'version': 1,
          'kind': 'edit_document',
          'work_id': workId,
          'document_id': baseIdentity.documentId,
          'rationale': rationale,
          'base_identity': verified.identity.toJson(),
          'proposed_body_sha256': proposedSha,
          'proposed_body_fingerprint': proposedFp,
          'proposed_utf16_length': proposedBody.length,
          'decorations_impact': proposedDecorations,
          'conflict_check': conflictCheck,
          'created_at': now,
        };
      },
    );
  }

  /// Registers a proposal to create a new document under an existing folder
  /// (or work root if [parentFolderId] is null). Does NOT modify `nodes` or
  /// `documents`.
  Map<String, Object?> addCreateDocumentProposal({
    required String requestId,
    required String changeSetId,
    required String sessionId,
    required String agentName,
    required String proposedTitle,
    required String proposedBody,
    required String rationale,
    String? parentFolderId,
    int? proposedPosition,
    String? proposedDocumentId,
    void Function()? onBeforeCommit,
  }) {
    _requireProposalSchema();
    _requireNonEmpty(requestId, 'request_id');
    _requireNonEmpty(changeSetId, 'change_set_id');
    _requireNonEmpty(sessionId, 'session_id');
    _requireNonEmpty(agentName, 'agent');
    _requireNonEmpty(proposedTitle, 'title');
    _requireNonEmpty(rationale, 'rationale');
    if (proposedPosition != null && proposedPosition < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'proposed_position は0以上を指定してください。',
      );
    }
    validateNoLoneSurrogates(proposedTitle);
    validateNoLoneSurrogates(proposedBody);

    final proposedSha = _sha256Utf8(proposedBody);
    final proposedFp = searchFingerprint(proposedBody);
    final payloadSha = _canonicalHash({
      'command': 'add_create_document_proposal',
      'target': targetPath,
      'change_set_id': changeSetId,
      'session_id': sessionId,
      'agent': agentName,
      'parent_folder_id': parentFolderId,
      'proposed_position': proposedPosition,
      'proposed_document_id': proposedDocumentId,
      'proposed_title': proposedTitle,
      'proposed_body_sha256': proposedSha,
      'rationale': rationale,
    });

    return _runIdempotentWrite(
      requestId: requestId,
      command: 'add_create_document_proposal',
      payloadSha: payloadSha,
      sessionId: sessionId,
      agentName: agentName,
      changeSetId: changeSetId,
      proposedDocumentId: proposedDocumentId,
      onBeforeCommit: onBeforeCommit,
      action: (ticket) {
        final cs = _requireDraftingChangeSetInTx(changeSetId);
        final workId = cs['work_id'] as String;
        _requireActiveWorkInTx(workId);

        final parentInfo = _verifyParentFolderInTx(workId, parentFolderId);
        final tempDocId = (proposedDocumentId != null && proposedDocumentId.isNotEmpty)
            ? proposedDocumentId
            : 'proposed-${_uuid.v4()}';

        if (_db.select('SELECT id FROM nodes WHERE id=?', [tempDocId]).isNotEmpty) {
          throw WorkApiException(
            WorkApiErrorCode.storageConflict,
            '指定された提案文書IDは既存ノードIDと衝突しています: $tempDocId',
          );
        }
        if (_db.select(
          "SELECT id FROM ai_proposals WHERE change_set_id=? AND kind='create_document' AND proposed_document_id=?",
          [changeSetId, tempDocId],
        ).isNotEmpty) {
          throw WorkApiException(
            WorkApiErrorCode.storageConflict,
            '指定された提案文書IDは同変更セット内で既に使用されています: $tempDocId',
          );
        }

        final now = _nowUtc();
        _storeBlobInTx(
          sha256Hex: proposedSha,
          body: proposedBody,
          fingerprint: proposedFp,
          now: now,
        );
        final proposedDecorations = _analyzeProposedDecorations(
          proposedBody: proposedBody,
          baseDecorations: const {'references': <Object?>[]},
        );
        final conflictCheck = <String, Object?>{
          'verified_at': now,
          'matched': true,
          'parent_folder_id': parentFolderId,
          'parent_folder_path': parentInfo.folderPath,
          'sibling_count_at_registration': parentInfo.siblingCount,
          'checked_editor_ticket': ticket,
        };

        final proposalId = _uuid.v4();
        _db.execute(
          '''
          INSERT INTO ai_proposals(
            id, change_set_id, work_id, kind, proposed_document_id,
            parent_folder_id, proposed_position, proposed_title,
            current_version, created_at, updated_at
          ) VALUES(?,?,?,'create_document',?,?,?,?,1,?,?)
          ''',
          [
            proposalId,
            changeSetId,
            workId,
            tempDocId,
            parentFolderId,
            proposedPosition,
            proposedTitle,
            now,
            now,
          ],
        );
        _db.execute(
          '''
          INSERT INTO ai_proposal_versions(
            proposal_id, version, rationale, agent_name, request_id,
            base_origin_seal, base_editor_ticket, proposed_title,
            proposed_body_sha256, proposed_body_fingerprint,
            proposed_utf16_length, proposed_decorations_json,
            conflict_check_json, created_at
          ) VALUES(?,1,?,?,?,?,?,?,?,?,?,?,?,?)
          ''',
          [
            proposalId,
            rationale,
            agentName,
            requestId,
            _originSeal,
            ticket,
            proposedTitle,
            proposedSha,
            proposedFp,
            proposedBody.length,
            jsonEncode(proposedDecorations),
            jsonEncode(conflictCheck),
            now,
          ],
        );
        final nextGen = _bumpChangeSetGenerationInTx(changeSetId, now);

        _insertAuditInTx(
          sessionId: sessionId,
          agentName: agentName,
          changeSetId: changeSetId,
          operation: 'add_create_document_proposal',
          workId: workId,
          proposedDocumentId: tempDocId,
          proposalId: proposalId,
          proposalVersion: 1,
          requestId: requestId,
          outcome: 'success',
          afterIdentity: {
            'proposal_id': proposalId,
            'proposed_document_id': tempDocId,
            'proposed_body_sha256': proposedSha,
            'proposed_utf16_length': proposedBody.length,
          },
          detail: {'parent_folder_id': parentFolderId},
        );
        return {
          'change_set_id': changeSetId,
          'change_set_generation': nextGen,
          'proposal_id': proposalId,
          'version': 1,
          'kind': 'create_document',
          'work_id': workId,
          'proposed_document_id': tempDocId,
          'parent_folder_id': parentFolderId,
          'parent_folder_path': parentInfo.folderPath,
          'proposed_position': proposedPosition,
          'proposed_title': proposedTitle,
          'rationale': rationale,
          'proposed_body_sha256': proposedSha,
          'proposed_body_fingerprint': proposedFp,
          'proposed_utf16_length': proposedBody.length,
          'decorations_impact': proposedDecorations,
          'conflict_check': conflictCheck,
          'created_at': now,
        };
      },
    );
  }

  /// Appends a new version to an unsubmitted (`drafting`) proposal with
  /// optimistic version locking (`expectedVersion`). Never overwrites prior
  /// versions.
  Map<String, Object?> reviseProposal({
    required String requestId,
    required String proposalId,
    required int expectedVersion,
    required String sessionId,
    required String agentName,
    required String proposedBody,
    required String rationale,
    BodyIdentity? refreshedBaseIdentity,
    String? proposedTitle,
    void Function()? onBeforeCommit,
  }) {
    _requireProposalSchema();
    _requireNonEmpty(requestId, 'request_id');
    _requireNonEmpty(proposalId, 'proposal_id');
    _requireNonEmpty(sessionId, 'session_id');
    _requireNonEmpty(agentName, 'agent');
    _requireNonEmpty(rationale, 'rationale');
    if (expectedVersion < 1) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'expected_version は1以上を指定してください。',
      );
    }
    validateNoLoneSurrogates(proposedBody);
    if (proposedTitle != null) validateNoLoneSurrogates(proposedTitle);

    final proposedSha = _sha256Utf8(proposedBody);
    final proposedFp = searchFingerprint(proposedBody);
    final payloadSha = _canonicalHash({
      'command': 'revise_proposal',
      'target': targetPath,
      'proposal_id': proposalId,
      'expected_version': expectedVersion,
      'session_id': sessionId,
      'agent': agentName,
      'proposed_body_sha256': proposedSha,
      'rationale': rationale,
      'refreshed_base_identity': refreshedBaseIdentity?.toJson(),
      'proposed_title': proposedTitle,
    });

    return _runIdempotentWrite(
      requestId: requestId,
      command: 'revise_proposal',
      payloadSha: payloadSha,
      sessionId: sessionId,
      agentName: agentName,
      proposalId: proposalId,
      onBeforeCommit: onBeforeCommit,
      action: (ticket) {
        final prop = _db.select(
          'SELECT * FROM ai_proposals WHERE id=?',
          [proposalId],
        ).firstOrNull;
        if (prop == null) {
          throw WorkApiException(
            WorkApiErrorCode.documentNotFound,
            '指定された提案が見つかりません: $proposalId',
          );
        }
        final changeSetId = prop['change_set_id'] as String;
        final workId = prop['work_id'] as String;
        final kind = prop['kind'] as String;
        _requireDraftingChangeSetInTx(changeSetId);

        final currentVer = prop['current_version'] as int;
        if (currentVer != expectedVersion) {
          throw WorkApiException(
            WorkApiErrorCode.storageConflict,
            '提案バージョンが競合しています（期待: v$expectedVersion, 現在: v$currentVer）。再読取して改訂してください。',
            details: {
              'proposal_id': proposalId,
              'expected_version': expectedVersion,
              'current_version': currentVer,
            },
          );
        }
        final prevVer = _db
            .select(
              'SELECT * FROM ai_proposal_versions WHERE proposal_id=? AND version=?',
              [proposalId, currentVer],
            )
            .single;

        final now = _nowUtc();
        _storeBlobInTx(
          sha256Hex: proposedSha,
          body: proposedBody,
          fingerprint: proposedFp,
          now: now,
        );

        final nextVer = currentVer + 1;
        Map<String, Object?>? baseDecorations;
        Map<String, Object?> conflictCheck;
        int? baseCommittedRev = prevVer['base_committed_revision'] as int?;
        int? baseReadRev = prevVer['base_read_revision'] as int?;
        String? baseSourceKind = prevVer['base_source_kind'] as String?;
        String? baseDraftId = prevVer['base_draft_id'] as String?;
        String? baseDraftUpdated = prevVer['base_draft_updated_at'] as String?;
        String? baseSha = prevVer['base_body_sha256'] as String?;
        String? baseFp = prevVer['base_body_fingerprint'] as String?;
        int? baseLen = prevVer['base_utf16_length'] as int?;
        int baseIsNull = prevVer['base_body_is_null'] as int;
        String? baseSeal = prevVer['base_origin_seal'] as String?;
        int? baseTicket = prevVer['base_editor_ticket'] as int?;

        if (kind == 'edit_document') {
          final docId = prop['target_document_id'] as String;
          if (refreshedBaseIdentity != null) {
            if (refreshedBaseIdentity.workId != workId ||
                refreshedBaseIdentity.documentId != docId) {
              throw WorkApiException(
                WorkApiErrorCode.storageConflict,
                '改訂基準の文書ID（${refreshedBaseIdentity.documentId}）または作品IDが提案対象（$docId）と一致しません。',
              );
            }
          }
          final effectiveBase = refreshedBaseIdentity ??
              BodyIdentity(
                workId: workId,
                documentId: docId,
                committedRevision: baseCommittedRev!,
                revisionNumber: baseReadRev ?? baseCommittedRev,
                sourceKind: BodySourceKind.values.firstWhere(
                  (k) => k.wireName == baseSourceKind,
                ),
                draftId: baseDraftId,
                draftUpdatedAt: baseDraftUpdated,
                bodySha256: baseSha!,
                bodyFingerprint: baseFp!,
                utf16Length: baseLen!,
                bodyIsNull: baseIsNull == 1,
                projectId: projectId,
                originSeal: baseSeal,
                editorTicket: baseTicket,
              );
          final verified = _verifyBaseIdentityInTx(
            workId: workId,
            baseIdentity: effectiveBase,
            currentTicket: ticket,
          );
          _storeBlobInTx(
            sha256Hex: verified.identity.bodySha256,
            body: verified.body,
            fingerprint: verified.identity.bodyFingerprint,
            now: now,
          );
          baseCommittedRev = verified.identity.committedRevision;
          baseReadRev = effectiveBase.revisionNumber ?? baseCommittedRev;
          baseSourceKind = verified.identity.sourceKind.wireName;
          baseDraftId = verified.identity.draftId;
          baseDraftUpdated = verified.identity.draftUpdatedAt;
          baseSha = verified.identity.bodySha256;
          baseFp = verified.identity.bodyFingerprint;
          baseLen = verified.identity.utf16Length;
          baseIsNull = verified.identity.bodyIsNull ? 1 : 0;
          baseSeal = _originSeal;
          baseTicket = ticket;
          baseDecorations = _captureBaseDecorationsInTx(
            documentId: docId,
            committedRevision: baseCommittedRev,
            draftId: baseDraftId,
            body: verified.body,
          );
          conflictCheck = {
            'verified_at': now,
            'matched': true,
            'revised_from_version': currentVer,
            'checked_editor_ticket': ticket,
          };
        } else {
          final parentFolderId = prop['parent_folder_id'] as String?;
          final parentInfo = _verifyParentFolderInTx(workId, parentFolderId);
          conflictCheck = {
            'verified_at': now,
            'matched': true,
            'revised_from_version': currentVer,
            'parent_folder_id': parentFolderId,
            'parent_folder_path': parentInfo.folderPath,
            'checked_editor_ticket': ticket,
          };
        }

        final proposedDecorations = _analyzeProposedDecorations(
          proposedBody: proposedBody,
          baseDecorations:
              baseDecorations ?? const {'references': <Object?>[]},
        );

        final effectiveTitle = kind == 'create_document' && proposedTitle != null
            ? proposedTitle
            : prop['proposed_title'] as String?;

        _db.execute(
          '''
          INSERT INTO ai_proposal_versions(
            proposal_id, version, rationale, agent_name, request_id,
            base_committed_revision, base_read_revision, base_source_kind,
            base_draft_id, base_draft_updated_at, base_body_sha256,
            base_body_fingerprint, base_utf16_length, base_body_is_null,
            base_origin_seal, base_editor_ticket, base_decorations_json,
            proposed_title, proposed_body_sha256, proposed_body_fingerprint,
            proposed_utf16_length, proposed_decorations_json,
            conflict_check_json, created_at
          ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
          ''',
          [
            proposalId,
            nextVer,
            rationale,
            agentName,
            requestId,
            baseCommittedRev,
            baseReadRev,
            baseSourceKind,
            baseDraftId,
            baseDraftUpdated,
            baseSha,
            baseFp,
            baseLen,
            baseIsNull,
            baseSeal,
            baseTicket,
            baseDecorations == null ? null : jsonEncode(baseDecorations),
            effectiveTitle,
            proposedSha,
            proposedFp,
            proposedBody.length,
            jsonEncode(proposedDecorations),
            jsonEncode(conflictCheck),
            now,
          ],
        );

        _db.execute(
          'UPDATE ai_proposals SET current_version=?, proposed_title=?, updated_at=? WHERE id=?',
          [nextVer, effectiveTitle, now, proposalId],
        );
        final nextGen = _bumpChangeSetGenerationInTx(changeSetId, now);

        _insertAuditInTx(
          sessionId: sessionId,
          agentName: agentName,
          changeSetId: changeSetId,
          operation: 'revise_proposal',
          workId: workId,
          documentId: prop['target_document_id'] as String?,
          proposedDocumentId: prop['proposed_document_id'] as String?,
          proposalId: proposalId,
          proposalVersion: nextVer,
          requestId: requestId,
          outcome: 'success',
          beforeIdentity: {
            'proposal_id': proposalId,
            'version': currentVer,
            'proposed_body_sha256': prevVer['proposed_body_sha256'],
          },
          afterIdentity: {
            'proposal_id': proposalId,
            'version': nextVer,
            'proposed_body_sha256': proposedSha,
          },
        );
        return {
          'change_set_id': changeSetId,
          'change_set_generation': nextGen,
          'proposal_id': proposalId,
          'previous_version': currentVer,
          'version': nextVer,
          'kind': kind,
          'proposed_title': effectiveTitle,
          'rationale': rationale,
          'proposed_body_sha256': proposedSha,
          'proposed_body_fingerprint': proposedFp,
          'proposed_utf16_length': proposedBody.length,
          'conflict_check': conflictCheck,
          'updated_at': now,
        };
      },
    );
  }

  /// Submits a `drafting` change set for author review (`status = 'submitted'`).
  /// Computes a canonical `submitted_digest` over all proposals & versions so
  /// any tampering is detectable, and locks the change set immutably via
  /// SQLite triggers.
  Map<String, Object?> submitChangeSet({
    required String requestId,
    required String changeSetId,
    required String sessionId,
    required String agentName,
    int? expectedGeneration,
    void Function()? onBeforeCommit,
  }) {
    _requireProposalSchema();
    _requireNonEmpty(requestId, 'request_id');
    _requireNonEmpty(changeSetId, 'change_set_id');
    _requireNonEmpty(sessionId, 'session_id');
    _requireNonEmpty(agentName, 'agent');

    final payloadSha = _canonicalHash({
      'command': 'submit_change_set',
      'target': targetPath,
      'change_set_id': changeSetId,
      'session_id': sessionId,
      'agent': agentName,
      'expected_generation': expectedGeneration,
    });

    return _runIdempotentWrite(
      requestId: requestId,
      command: 'submit_change_set',
      payloadSha: payloadSha,
      sessionId: sessionId,
      agentName: agentName,
      changeSetId: changeSetId,
      onBeforeCommit: onBeforeCommit,
      action: (ticket) {
        final cs = _requireDraftingChangeSetInTx(changeSetId);
        final workId = cs['work_id'] as String;
        final currentGen = cs['generation'] as int;
        if (expectedGeneration != null && currentGen != expectedGeneration) {
          throw WorkApiException(
            WorkApiErrorCode.storageConflict,
            '変更セット世代が競合しています（期待: $expectedGeneration, 現在: $currentGen）。',
          );
        }

        final proposals = _db.select(
          'SELECT * FROM ai_proposals WHERE change_set_id=? ORDER BY created_at, id',
          [changeSetId],
        );
        if (proposals.isEmpty) {
          throw const WorkApiException(
            WorkApiErrorCode.invalidArguments,
            '提案が1件も登録されていない変更セットは提出できません。',
          );
        }

        final digest = _computeSubmittedDigestInTx(cs, proposals)!;
        final now = _nowUtc();
        _db.execute(
          '''
          UPDATE ai_change_sets
          SET status='submitted', submitted_at=?, submitted_request_id=?,
              submitted_digest=?, updated_at=?
          WHERE id=?
          ''',
          [now, requestId, digest, now, changeSetId],
        );

        _insertAuditInTx(
          sessionId: sessionId,
          agentName: agentName,
          changeSetId: changeSetId,
          operation: 'submit_change_set',
          workId: workId,
          requestId: requestId,
          outcome: 'success',
          detail: {
            'proposal_count': proposals.length,
            'generation': currentGen,
            'submitted_digest': digest,
          },
        );
        return {
          'change_set_id': changeSetId,
          'work_id': workId,
          'status': 'submitted',
          'generation': currentGen,
          'proposal_count': proposals.length,
          'submitted_at': now,
          'submitted_digest': digest,
          'author_decision_status': 'pending_author_review',
        };
      },
    );
  }

  /// Performs an audited document read atomically inside a single
  /// `BEGIN IMMEDIATE` transaction (verifying capacity, optional change-set
  /// ownership/session, and optional request-id idempotency).
  ({DocumentSliceResult slice, String auditEventId, bool replayed})
  readDocumentWithAudit({
    required String workId,
    required String documentId,
    required String sessionId,
    required String agentName,
    BodyReadPreference source = BodyReadPreference.latest,
    int offset = 0,
    int? length,
    bool full = false,
    int? maxFullChars,
    String? changeSetId,
    String? requestId,
  }) {
    _requireProposalSchema();
    _requireNonEmpty(sessionId, 'session_id');
    _requireNonEmpty(agentName, 'agent');
    if (offset < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidOffset,
        'offsetは0以上を指定してください。',
      );
    }
    if (full && (offset > 0 || length != null)) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '--full と --offset / --length は同時に指定できません。',
      );
    }
    if (length != null && (length <= 0 || length > maxReadSliceLength)) {
      throw WorkApiException(
        length <= 0
            ? WorkApiErrorCode.invalidArguments
            : WorkApiErrorCode.limitExceeded,
        'lengthは1〜$maxReadSliceLengthの範囲で指定してください。',
      );
    }

    final payloadSha = requestId == null
        ? null
        : _canonicalHash({
            'command': 'session_read_document',
            'target': targetPath,
            'work_id': workId,
            'document_id': documentId,
            'source': source.wireName,
            'offset': offset,
            'length': length,
            'full': full,
            'max_chars': maxFullChars,
            'session_id': sessionId,
            'agent': agentName,
            'change_set_id': changeSetId,
          });

    try {
      _db.execute('BEGIN IMMEDIATE');
      try {
        final ticket = _verifyEditorStateInTx();
        _checkDbCapacityInTx();

        if (changeSetId != null) {
          final cs = _db.select(
            'SELECT id, work_id, session_id FROM ai_change_sets WHERE id=?',
            [changeSetId],
          ).firstOrNull;
          if (cs == null) {
            throw WorkApiException(
              WorkApiErrorCode.documentNotFound,
              '指定された変更セットが見つかりません: $changeSetId',
            );
          }
          if (cs['work_id'] != workId || cs['session_id'] != sessionId) {
            throw const WorkApiException(
              WorkApiErrorCode.storageConflict,
              '指定された変更セットの作品またはセッションが一致しません。',
            );
          }
        }

        if (requestId != null && payloadSha != null) {
          final replayed = _checkIdempotencyInTx(
            requestId: requestId,
            command: 'session_read_document',
            payloadSha: payloadSha,
          );
          if (replayed != null) {
            final snap = _readDocumentSliceInTx(
              workId: workId,
              documentId: documentId,
              source: source,
              offset: offset,
              length: length,
              full: full,
              maxFullChars: maxFullChars,
              editorTicket: ticket,
            );
            _db.execute('ROLLBACK');
            return (
              slice: snap,
              auditEventId: replayed['audit_event_id'] as String,
              replayed: true,
            );
          }
        }

        final slice = _readDocumentSliceInTx(
          workId: workId,
          documentId: documentId,
          source: source,
          offset: offset,
          length: length,
          full: full,
          maxFullChars: maxFullChars,
          editorTicket: ticket,
        );
        final eventId = _insertAuditInTx(
          sessionId: sessionId,
          agentName: agentName,
          changeSetId: changeSetId,
          operation: 'session_read_document',
          workId: workId,
          documentId: documentId,
          requestId: requestId,
          outcome: 'success',
          beforeIdentity: slice.identity.toJson(),
          detail: {
            'start_offset': slice.startOffset,
            'end_offset': slice.endOffset,
          },
        );
        if (requestId != null && payloadSha != null) {
          _saveIdempotencyInTx(
            requestId: requestId,
            command: 'session_read_document',
            payloadSha: payloadSha,
            response: {'audit_event_id': eventId},
          );
        }
        _checkDbCapacityInTx();
        _db.execute('COMMIT');
        return (slice: slice, auditEventId: eventId, replayed: false);
      } catch (_) {
        if (!_db.autocommit) _db.execute('ROLLBACK');
        rethrow;
      }
    } on WorkApiException {
      rethrow;
    } on SqliteException catch (e) {
      throw _classifySqlite(e, '監査付き読取に失敗しました。');
    }
  }

  DocumentSliceResult _readDocumentSliceInTx({
    required String workId,
    required String documentId,
    required BodyReadPreference source,
    required int offset,
    required int? length,
    required bool full,
    required int? maxFullChars,
    required int? editorTicket,
  }) {
    _requireActiveWorkInTx(workId);
    final rawNode = _db.select(
      'SELECT id, work, name, kind FROM nodes WHERE id=?',
      [documentId],
    ).firstOrNull;
    if (rawNode == null || rawNode['kind'] != 'document') {
      throw WorkApiException(
        WorkApiErrorCode.documentNotFound,
        '指定された文書が見つかりません: $documentId',
      );
    }
    if (rawNode['work'] != workId) {
      throw WorkApiException(
        WorkApiErrorCode.documentNotInWork,
        '指定された文書は指定作品に属していません。',
      );
    }
    if (!_visibleDocumentIdsInTx(workId).contains(documentId)) {
      throw WorkApiException(
        WorkApiErrorCode.documentNotFound,
        '指定された文書は削除済み、またはごみ箱フォルダ配下にあります: $documentId',
      );
    }
    final docRow = _db
        .select(
          'SELECT d.head AS rev, r.created AS created, char(1)||r.body AS body '
          'FROM documents d JOIN revisions r ON r.doc=d.id AND r.rev=d.head WHERE d.id=?',
          [documentId],
        )
        .single;
    final head = docRow['rev'] as int;
    final committedCreatedAt = docRow['created'] as String;
    final draftRow = _db.select(
      'SELECT id, updated, char(1)||body AS body FROM drafts '
      'WHERE doc=? AND base=? ORDER BY updated DESC, id LIMIT 1',
      [documentId, head],
    ).firstOrNull;

    late final String body;
    late final bool isNull;
    late final BodySourceKind sourceKind;
    late final String saveState;
    String? draftId;
    String? draftUpdatedAt;
    if (source == BodyReadPreference.draft) {
      if (draftRow == null) {
        throw WorkApiException(
          WorkApiErrorCode.storageConflict,
          '指定文書に書込み済み下書きは存在しません。',
        );
      }
      final dec = _decodePrefixed(draftRow['body'] as String?);
      body = dec.text;
      isNull = dec.isNull;
      sourceKind = BodySourceKind.persistedDraft;
      saveState = 'has_persisted_draft';
      draftId = draftRow['id'] as String;
      draftUpdatedAt = draftRow['updated'] as String;
    } else if (source == BodyReadPreference.latest && draftRow != null) {
      final dec = _decodePrefixed(draftRow['body'] as String?);
      body = dec.text;
      isNull = dec.isNull;
      sourceKind = BodySourceKind.persistedDraft;
      saveState = 'has_persisted_draft';
      draftId = draftRow['id'] as String;
      draftUpdatedAt = draftRow['updated'] as String;
    } else {
      final dec = _decodePrefixed(docRow['body'] as String?);
      body = dec.text;
      isNull = dec.isNull;
      sourceKind = BodySourceKind.committedRevision;
      saveState = draftRow == null ? 'committed' : 'committed_with_persisted_draft';
    }

    if (offset > body.length) {
      throw WorkApiException(
        WorkApiErrorCode.invalidOffset,
        'offset（$offset）が本文長（${body.length}）を超えています。',
      );
    }
    final int start;
    final int end;
    if (full) {
      final cap = maxFullChars ?? defaultMaxFullChars;
      if (body.length > cap) {
        throw WorkApiException(
          WorkApiErrorCode.limitExceeded,
          '本文長が全文取得上限（$cap）を超えています。',
        );
      }
      start = 0;
      end = body.length;
    } else {
      final reqLen = length ?? defaultReadSliceLength;
      start = offset;
      end = math.min(start + reqLen, body.length);
    }
    final identity = BodyIdentity(
      workId: workId,
      documentId: documentId,
      committedRevision: head,
      revisionNumber: head,
      sourceKind: sourceKind,
      draftId: draftId,
      draftUpdatedAt: draftUpdatedAt,
      bodySha256: _sha256Utf8(body),
      bodyFingerprint: searchFingerprint(body),
      utf16Length: body.length,
      bodyIsNull: isNull,
      projectId: projectId,
      originSeal: _originSeal,
      editorTicket: editorTicket,
    );
    return DocumentSliceResult(
      documentName: rawNode['name'] as String,
      identity: identity,
      saveState: saveState,
      body: body.substring(start, end),
      startOffset: start,
      endOffset: end,
      requestedOffset: offset,
      requestedLength: full ? null : (length ?? defaultReadSliceLength),
      rangeAdjusted: false,
      hasMore: end < body.length,
      nextOffset: end < body.length ? end : null,
      isHead: sourceKind == BodySourceKind.persistedDraft ? null : true,
      createdAt: committedCreatedAt,
    );
  }

  ({List<Map<String, Object?>> items, PageInfo page}) listChangeSets({
    String? workId,
    String? status,
    int offset = 0,
    int limit = defaultChangeSetListLimit,
  }) {
    if (offset < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidOffset,
        'offsetは0以上を指定してください。',
      );
    }
    if (limit <= 0 || limit > maxChangeSetListLimit) {
      throw WorkApiException(
        limit <= 0
            ? WorkApiErrorCode.invalidArguments
            : WorkApiErrorCode.limitExceeded,
        'limitは1〜$maxChangeSetListLimitの範囲で指定してください。',
      );
    }
    if (!hasProposalSchema) {
      return (
        items: const [],
        page: PageInfo(
          returnedCount: 0,
          hasMore: false,
          totalCount: 0,
          offset: offset,
          limit: limit,
        ),
      );
    }
    return _readTx(() {
      final where = <String>[];
      final args = <Object?>[];
      if (workId != null && workId.isNotEmpty) {
        where.add('work_id=?');
        args.add(workId);
      }
      if (status != null && status.isNotEmpty) {
        if (status != 'drafting' && status != 'submitted') {
          throw WorkApiException(
            WorkApiErrorCode.invalidArguments,
            'statusには drafting または submitted を指定してください: $status',
          );
        }
        where.add('status=?');
        args.add(status);
      }
      final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
      final total =
          _db.select('SELECT COUNT(*) AS c FROM ai_change_sets $whereSql', args)
                  .single['c']
              as int;
      final rows = _db.select(
        'SELECT * FROM ai_change_sets $whereSql ORDER BY created_at DESC, id LIMIT ? OFFSET ?',
        [...args, limit, offset],
      );
      final items = <Map<String, Object?>>[];
      for (final row in rows) {
        final csId = row['id'] as String;
        final propCount =
            _db
                    .select(
                      'SELECT COUNT(*) AS c FROM ai_proposals WHERE change_set_id=?',
                      [csId],
                    )
                    .single['c']
                as int;
        items.add({
          'change_set_id': csId,
          'work_id': row['work_id'],
          'project_id': row['project_id'],
          'agent_name': row['agent_name'],
          'session_id': row['session_id'],
          'summary': row['summary'],
          'request_ref': row['request_ref'],
          'status': row['status'],
          'generation': row['generation'],
          'proposal_count': propCount,
          'submitted_at': row['submitted_at'],
          'submitted_digest': row['submitted_digest'],
          'parent_change_set_id': row['parent_change_set_id'],
          'created_at': row['created_at'],
          'updated_at': row['updated_at'],
        });
      }
      final hasMore = offset + items.length < total;
      return (
        items: items,
        page: PageInfo(
          returnedCount: items.length,
          hasMore: hasMore,
          totalCount: total,
          offset: offset,
          limit: limit,
          nextOffset: hasMore ? offset + items.length : null,
        ),
      );
    });
  }

  Map<String, Object?> inspectChangeSet(String changeSetId) {
    _requireProposalSchema();
    _requireNonEmpty(changeSetId, 'change_set_id');
    return _readTx(() {
      final cs = _db.select(
        'SELECT * FROM ai_change_sets WHERE id=?',
        [changeSetId],
      ).firstOrNull;
      if (cs == null) {
        throw WorkApiException(
          WorkApiErrorCode.documentNotFound,
          '指定された変更セットが見つかりません: $changeSetId',
        );
      }
      final workId = cs['work_id'] as String;
      final sessionId = cs['session_id'] as String;
      final proposals = _db.select(
        'SELECT * FROM ai_proposals WHERE change_set_id=? ORDER BY created_at, id',
        [changeSetId],
      );

      bool? digestValid;
      if (cs['status'] == 'submitted') {
        final recomputed = _computeSubmittedDigestInTx(
          cs,
          proposals,
          verifyBlobContents: true,
        );
        digestValid = recomputed != null && recomputed == cs['submitted_digest'];
      }

      final proposalList = <Map<String, Object?>>[];
      final proposedEditDocs = <String>{};
      final proposedNewDocs = <String>{};
      for (final p in proposals) {
        final pid = p['id'] as String;
        final curVer = p['current_version'] as int;
        final ver = _db
            .select(
              'SELECT * FROM ai_proposal_versions WHERE proposal_id=? AND version=?',
              [pid, curVer],
            )
            .single;
        if (p['kind'] == 'edit_document' && p['target_document_id'] != null) {
          proposedEditDocs.add(p['target_document_id'] as String);
        }
        if (p['kind'] == 'create_document' &&
            p['proposed_document_id'] != null) {
          proposedNewDocs.add(p['proposed_document_id'] as String);
        }
        proposalList.add({
          'proposal_id': pid,
          'kind': p['kind'],
          'target_document_id': p['target_document_id'],
          'proposed_document_id': p['proposed_document_id'],
          'parent_folder_id': p['parent_folder_id'],
          'proposed_position': p['proposed_position'],
          'proposed_title': p['proposed_title'],
          'current_version': curVer,
          'rationale': ver['rationale'],
          'base_body_sha256': ver['base_body_sha256'],
          'base_body_is_null': (ver['base_body_is_null'] as int) == 1,
          'proposed_body_sha256': ver['proposed_body_sha256'],
          'proposed_utf16_length': ver['proposed_utf16_length'],
          'updated_at': p['updated_at'],
        });
      }

      // Compute 5-way session document classification.
      final readDocs = <String>{};
      final failedDocs = <String>{};
      final auditRows = _db.select(
        'SELECT operation, document_id, proposed_document_id, outcome '
        'FROM ai_audit_events WHERE session_id=? AND (work_id=? OR work_id IS NULL)',
        [sessionId, workId],
      );
      for (final a in auditRows) {
        final docId = a['document_id'] as String?;
        final propDocId = a['proposed_document_id'] as String?;
        if (a['outcome'] == 'failure') {
          if (docId != null) failedDocs.add(docId);
          if (propDocId != null) failedDocs.add(propDocId);
        } else if (a['operation'] == 'session_read_document' && docId != null) {
          readDocs.add(docId);
        }
      }
      final visibleDocIds = _visibleDocumentIdsInTx(workId);
      final readAndProposed = proposedEditDocs.intersection(readDocs).toList()
        ..sort();
      final proposedWithoutAuditedRead =
          proposedEditDocs.difference(readDocs).toList()..sort();
      final readOnlyReferenced =
          readDocs.difference(proposedEditDocs).toList()..sort();
      final proposedNew = proposedNewDocs.toList()..sort();
      final notAuditedInSession = visibleDocIds
          .difference(readDocs)
          .difference(proposedEditDocs)
          .toList()
        ..sort();
      final failedList = failedDocs.toList()..sort();

      return {
        'change_set_id': changeSetId,
        'work_id': workId,
        'project_id': cs['project_id'],
        'agent_name': cs['agent_name'],
        'session_id': sessionId,
        'summary': cs['summary'],
        'request_ref': cs['request_ref'],
        'status': cs['status'],
        'generation': cs['generation'],
        'schema_version': cs['schema_version'],
        'source_origin_seal': cs['source_origin_seal'],
        'source_editor_ticket': cs['source_editor_ticket'],
        'parent_change_set_id': cs['parent_change_set_id'],
        'created_request_id': cs['created_request_id'],
        'submitted_at': cs['submitted_at'],
        'submitted_request_id': cs['submitted_request_id'],
        'submitted_digest': cs['submitted_digest'],
        if (digestValid != null) 'submitted_digest_valid': digestValid,
        'created_at': cs['created_at'],
        'updated_at': cs['updated_at'],
        'proposals': proposalList,
        'document_classification': {
          'read_and_proposed': readAndProposed,
          'proposed_without_audited_read': proposedWithoutAuditedRead,
          'read_only_referenced': readOnlyReferenced,
          'proposed_new_document': proposedNew,
          'not_audited_in_session': notAuditedInSession,
          'failed_operations': failedList,
          'untracked_read_only_note':
              '通常の読取専用CLI（read_only: true）の実行は監査対象外のため not_audited_in_session から除外されません。',
        },
      };
    });
  }

  Map<String, Object?> readProposal(
    String proposalId, {
    int? version,
    bool includeBodies = true,
  }) {
    _requireProposalSchema();
    _requireNonEmpty(proposalId, 'proposal_id');
    return _readTx(() {
      final prop = _db.select(
        'SELECT * FROM ai_proposals WHERE id=?',
        [proposalId],
      ).firstOrNull;
      if (prop == null) {
        throw WorkApiException(
          WorkApiErrorCode.documentNotFound,
          '指定された提案が見つかりません: $proposalId',
        );
      }
      final cs = _db
          .select('SELECT status, generation FROM ai_change_sets WHERE id=?', [
            prop['change_set_id'],
          ])
          .single;
      final targetVer = version ?? (prop['current_version'] as int);
      final verRow = _db.select(
        'SELECT * FROM ai_proposal_versions WHERE proposal_id=? AND version=?',
        [proposalId, targetVer],
      ).firstOrNull;
      if (verRow == null) {
        throw WorkApiException(
          WorkApiErrorCode.revisionNotFound,
          '指定された提案バージョンが見つかりません: v$targetVer',
        );
      }

      String? baseBody;
      final baseSha = verRow['base_body_sha256'] as String?;
      if (includeBodies && baseSha != null) {
        baseBody = _loadBlobInTx(baseSha);
      }
      final propSha = verRow['proposed_body_sha256'] as String;
      final proposedBody = includeBodies ? _loadBlobInTx(propSha) : null;

      final history = _db.select(
        'SELECT version, rationale, agent_name, request_id, proposed_body_sha256, proposed_utf16_length, created_at '
        'FROM ai_proposal_versions WHERE proposal_id=? ORDER BY version DESC',
        [proposalId],
      );

      return {
        'proposal_id': proposalId,
        'change_set_id': prop['change_set_id'],
        'change_set_status': cs['status'],
        'work_id': prop['work_id'],
        'kind': prop['kind'],
        'target_document_id': prop['target_document_id'],
        'proposed_document_id': prop['proposed_document_id'],
        'parent_folder_id': prop['parent_folder_id'],
        'proposed_position': prop['proposed_position'],
        'proposed_title': verRow['proposed_title'] ?? prop['proposed_title'],
        'current_version': prop['current_version'],
        'version': targetVer,
        'rationale': verRow['rationale'],
        'agent_name': verRow['agent_name'],
        'request_id': verRow['request_id'],
        'base_committed_revision': verRow['base_committed_revision'],
        'base_read_revision': verRow['base_read_revision'],
        'base_source_kind': verRow['base_source_kind'],
        'base_draft_id': verRow['base_draft_id'],
        'base_draft_updated_at': verRow['base_draft_updated_at'],
        'base_body_sha256': baseSha,
        'base_body_fingerprint': verRow['base_body_fingerprint'],
        'base_utf16_length': verRow['base_utf16_length'],
        'base_body_is_null': (verRow['base_body_is_null'] as int) == 1,
        'base_origin_seal': verRow['base_origin_seal'],
        'base_editor_ticket': verRow['base_editor_ticket'],
        if (includeBodies && baseBody != null) 'base_body': baseBody,
        'proposed_body_sha256': propSha,
        'proposed_body_fingerprint': verRow['proposed_body_fingerprint'],
        'proposed_utf16_length': verRow['proposed_utf16_length'],
        if (includeBodies) 'proposed_body': proposedBody,
        if (verRow['base_decorations_json'] != null)
          'base_decorations': jsonDecode(verRow['base_decorations_json'] as String),
        if (verRow['proposed_decorations_json'] != null)
          'proposed_decorations': jsonDecode(
            verRow['proposed_decorations_json'] as String,
          ),
        'conflict_check': jsonDecode(verRow['conflict_check_json'] as String),
        'created_at': verRow['created_at'],
        'versions': [
          for (final h in history)
            {
              'version': h['version'],
              'rationale': h['rationale'],
              'agent_name': h['agent_name'],
              'request_id': h['request_id'],
              'proposed_body_sha256': h['proposed_body_sha256'],
              'proposed_utf16_length': h['proposed_utf16_length'],
              'created_at': h['created_at'],
            },
        ],
      };
    });
  }

  /// Generates a reproducible line-based diff between the proposal's immutable
  /// base snapshot and proposed body (fast prefix/suffix trimming for 120k+
  /// manuscripts).
  Map<String, Object?> diffProposal(
    String proposalId, {
    int? version,
    int maxHunks = defaultDiffMaxHunks,
  }) {
    if (maxHunks <= 0 || maxHunks > 500) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'max_hunks は 1〜500 の範囲で指定してください。',
      );
    }
    final detail = readProposal(proposalId, version: version, includeBodies: true);
    final baseText = (detail['base_body'] as String?) ?? '';
    final propText = detail['proposed_body'] as String;
    final baseLines = _splitLinesPreserveInfo(baseText);
    final propLines = _splitLinesPreserveInfo(propText);

    // Fast common prefix & suffix trimming (O(N) even for 120k chars).
    var prefix = 0;
    final minLen = math.min(baseLines.length, propLines.length);
    while (prefix < minLen && baseLines[prefix] == propLines[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < minLen - prefix &&
        baseLines[baseLines.length - 1 - suffix] ==
            propLines[propLines.length - 1 - suffix]) {
      suffix++;
    }

    final baseMidEnd = baseLines.length - suffix;
    final propMidEnd = propLines.length - suffix;
    final changed = prefix < baseMidEnd || prefix < propMidEnd || baseText != propText;

    final hunks = <Map<String, Object?>>[];
    if (changed) {
      final removedCount = baseMidEnd - prefix;
      final addedCount = propMidEnd - prefix;
      final contextStart = math.max(0, prefix - 2);
      final contextAfterBase = math.min(baseLines.length, baseMidEnd + 2);
      final ops = <Map<String, Object?>>[];
      for (var i = contextStart; i < prefix; i++) {
        ops.add({'op': 'context', 'line': baseLines[i]});
      }
      final maxPreviewLines = 200;
      var emitted = 0;
      for (var i = prefix; i < baseMidEnd && emitted < maxPreviewLines; i++) {
        ops.add({'op': 'remove', 'line': baseLines[i]});
        emitted++;
      }
      for (var i = prefix; i < propMidEnd && emitted < maxPreviewLines; i++) {
        ops.add({'op': 'add', 'line': propLines[i]});
        emitted++;
      }
      for (var i = baseMidEnd; i < contextAfterBase; i++) {
        ops.add({'op': 'context', 'line': baseLines[i]});
      }
      hunks.add({
        'base_start_line': prefix + 1,
        'base_line_count': removedCount,
        'proposed_start_line': prefix + 1,
        'proposed_line_count': addedCount,
        'truncated': (removedCount + addedCount) > maxPreviewLines,
        'lines': ops,
      });
    }

    return {
      'proposal_id': proposalId,
      'change_set_id': detail['change_set_id'],
      'version': detail['version'],
      'kind': detail['kind'],
      'has_changes': changed,
      'base_body_sha256': detail['base_body_sha256'],
      'base_body_is_null': detail['base_body_is_null'],
      'base_utf16_length': baseText.length,
      'proposed_body_sha256': detail['proposed_body_sha256'],
      'proposed_utf16_length': propText.length,
      'summary': {
        'base_line_count': baseLines.length,
        'proposed_line_count': propLines.length,
        'unchanged_prefix_lines': prefix,
        'unchanged_suffix_lines': suffix,
        'removed_lines': baseMidEnd - prefix,
        'added_lines': propMidEnd - prefix,
      },
      'hunks': hunks.take(maxHunks).toList(),
    };
  }

  ({List<Map<String, Object?>> items, PageInfo page}) listAiAudit({
    String? sessionId,
    String? changeSetId,
    String? workId,
    int offset = 0,
    int limit = defaultAuditListLimit,
  }) {
    if (offset < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidOffset,
        'offsetは0以上を指定してください。',
      );
    }
    if (limit <= 0 || limit > maxAuditListLimit) {
      throw WorkApiException(
        limit <= 0
            ? WorkApiErrorCode.invalidArguments
            : WorkApiErrorCode.limitExceeded,
        'limitは1〜$maxAuditListLimitの範囲で指定してください。',
      );
    }
    if (!hasProposalSchema) {
      return (
        items: const [],
        page: PageInfo(
          returnedCount: 0,
          hasMore: false,
          totalCount: 0,
          offset: offset,
          limit: limit,
        ),
      );
    }
    return _readTx(() {
      final where = <String>[];
      final args = <Object?>[];
      if (sessionId != null && sessionId.isNotEmpty) {
        where.add('session_id=?');
        args.add(sessionId);
      }
      if (changeSetId != null && changeSetId.isNotEmpty) {
        where.add('change_set_id=?');
        args.add(changeSetId);
      }
      if (workId != null && workId.isNotEmpty) {
        where.add('work_id=?');
        args.add(workId);
      }
      final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
      final total =
          _db
                  .select(
                    'SELECT COUNT(*) AS c FROM ai_audit_events $whereSql',
                    args,
                  )
                  .single['c']
              as int;
      final rows = _db.select(
        'SELECT * FROM ai_audit_events $whereSql ORDER BY occurred_at DESC, id LIMIT ? OFFSET ?',
        [...args, limit, offset],
      );
      final items = [
        for (final r in rows)
          {
            'event_id': r['id'],
            'occurred_at': r['occurred_at'],
            'session_id': r['session_id'],
            'agent_name': r['agent_name'],
            'change_set_id': r['change_set_id'],
            'operation': r['operation'],
            'work_id': r['work_id'],
            'document_id': r['document_id'],
            'proposed_document_id': r['proposed_document_id'],
            'proposal_id': r['proposal_id'],
            'proposal_version': r['proposal_version'],
            'request_id': r['request_id'],
            'outcome': r['outcome'],
            'error_code': r['error_code'],
            if (r['before_identity_json'] != null)
              'before_identity': jsonDecode(r['before_identity_json'] as String),
            if (r['after_identity_json'] != null)
              'after_identity': jsonDecode(r['after_identity_json'] as String),
            if (r['detail_json'] != null)
              'detail': jsonDecode(r['detail_json'] as String),
          },
      ];
      final hasMore = offset + items.length < total;
      return (
        items: items,
        page: PageInfo(
          returnedCount: items.length,
          hasMore: hasMore,
          totalCount: total,
          offset: offset,
          limit: limit,
          nextOffset: hasMore ? offset + items.length : null,
        ),
      );
    });
  }

  // --- Internal helpers ---

  T _readTx<T>(T Function() action) {
    if (_closed) {
      throw const WorkApiException(
        WorkApiErrorCode.internalError,
        'ProposalStoreは既に閉じられています。',
      );
    }
    try {
      _db.execute('BEGIN');
      try {
        _verifyEditorStateInTx();
        return action();
      } finally {
        if (!_db.autocommit) _db.execute('ROLLBACK');
      }
    } on WorkApiException {
      rethrow;
    } on SqliteException catch (e) {
      throw _classifySqlite(e, '提案データの読取に失敗しました。');
    }
  }

  Map<String, Object?> _runIdempotentWrite({
    required String requestId,
    required String command,
    required String payloadSha,
    required String sessionId,
    required String agentName,
    String? changeSetId,
    String? workId,
    String? documentId,
    String? proposedDocumentId,
    String? proposalId,
    void Function()? onBeforeCommit,
    required Map<String, Object?> Function(int? editorTicket) action,
  }) {
    if (_closed) {
      throw const WorkApiException(
        WorkApiErrorCode.internalError,
        'ProposalStoreは既に閉じられています。',
      );
    }
    try {
      _db.execute('BEGIN IMMEDIATE');
      try {
        final ticket = _verifyEditorStateInTx();
        final replayed = _checkIdempotencyInTx(
          requestId: requestId,
          command: command,
          payloadSha: payloadSha,
        );
        if (replayed != null) {
          _db.execute('ROLLBACK');
          return {...replayed, 'replayed': true};
        }
        _checkDbCapacityInTx();
        final result = action(ticket);
        _saveIdempotencyInTx(
          requestId: requestId,
          command: command,
          payloadSha: payloadSha,
          response: result,
        );
        _checkDbCapacityInTx();
        onBeforeCommit?.call();
        _db.execute('COMMIT');
        return {...result, 'replayed': false};
      } catch (_) {
        if (!_db.autocommit) _db.execute('ROLLBACK');
        rethrow;
      }
    } on WorkApiException catch (e) {
      final recorded = e.code == WorkApiErrorCode.limitExceeded
          ? false
          : _tryRecordFailureAudit(
              sessionId: sessionId,
              agentName: agentName,
              changeSetId: changeSetId,
              operation: command,
              workId: workId,
              documentId: documentId,
              proposedDocumentId: proposedDocumentId,
              proposalId: proposalId,
              requestId: requestId,
              errorCode: e.code.wireName,
            );
      throw WorkApiException(
        e.code,
        e.message,
        details: {...e.details, 'audit_recorded': recorded},
      );
    } on SqliteException catch (e) {
      final apiErr = _classifySqlite(e, '$command の実行に失敗しました。');
      final recorded = _tryRecordFailureAudit(
        sessionId: sessionId,
        agentName: agentName,
        changeSetId: changeSetId,
        operation: command,
        workId: workId,
        documentId: documentId,
        proposedDocumentId: proposedDocumentId,
        proposalId: proposalId,
        requestId: requestId,
        errorCode: apiErr.code.wireName,
      );
      throw WorkApiException(
        apiErr.code,
        apiErr.message,
        details: {...apiErr.details, 'audit_recorded': recorded},
      );
    }
  }

  bool _tryRecordFailureAudit({
    required String sessionId,
    required String agentName,
    String? changeSetId,
    required String operation,
    String? workId,
    String? documentId,
    String? proposedDocumentId,
    String? proposalId,
    String? requestId,
    required String errorCode,
  }) {
    if (!hasProposalSchema || _closed) return false;
    try {
      _db.execute('BEGIN IMMEDIATE');
      try {
        _checkDbCapacityInTx();
        String? resolvedCsId = changeSetId;
        String? resolvedWorkId = workId;
        String? resolvedDocId = documentId;
        String? resolvedPropDocId = proposedDocumentId;
        if (proposalId != null) {
          final p = _db.select(
            'SELECT change_set_id, work_id, target_document_id, proposed_document_id FROM ai_proposals WHERE id=?',
            [proposalId],
          ).firstOrNull;
          if (p != null) {
            resolvedCsId ??= p['change_set_id'] as String?;
            resolvedWorkId ??= p['work_id'] as String?;
            resolvedDocId ??= p['target_document_id'] as String?;
            resolvedPropDocId ??= p['proposed_document_id'] as String?;
          }
        }
        String? validCsId = resolvedCsId;
        Map<String, Object?>? detail;
        if (validCsId != null &&
            _db.select('SELECT id FROM ai_change_sets WHERE id=?', [
              validCsId,
            ]).isEmpty) {
          detail = {'requested_change_set_id': validCsId};
          validCsId = null;
        }
        _insertAuditInTx(
          sessionId: sessionId,
          agentName: agentName,
          changeSetId: validCsId,
          operation: operation,
          workId: resolvedWorkId,
          documentId: resolvedDocId,
          proposedDocumentId: resolvedPropDocId,
          proposalId: proposalId,
          requestId: requestId,
          outcome: 'failure',
          errorCode: errorCode,
          detail: detail,
        );
        _db.execute('COMMIT');
        return true;
      } catch (_) {
        if (!_db.autocommit) _db.execute('ROLLBACK');
        return false;
      }
    } catch (_) {
      return false;
    }
  }

  Map<String, Object?>? _checkIdempotencyInTx({
    required String requestId,
    required String command,
    required String payloadSha,
  }) {
    final row = _db.select(
      'SELECT command, payload_sha256, response_json FROM ai_idempotency_keys WHERE request_id=?',
      [requestId],
    ).firstOrNull;
    if (row == null) return null;
    if (row['command'] != command || row['payload_sha256'] != payloadSha) {
      throw WorkApiException(
        WorkApiErrorCode.idempotencyConflict,
        '同一の request_id（$requestId）で異なるコマンドまたは内容が送信されました。',
        details: {
          'request_id': requestId,
          'original_command': row['command'],
          'requested_command': command,
        },
      );
    }
    return jsonDecode(row['response_json'] as String) as Map<String, Object?>;
  }

  void _saveIdempotencyInTx({
    required String requestId,
    required String command,
    required String payloadSha,
    required Map<String, Object?> response,
  }) {
    _db.execute(
      'INSERT INTO ai_idempotency_keys(request_id, command, payload_sha256, response_json, created_at) '
      'VALUES(?,?,?,?,?)',
      [requestId, command, payloadSha, jsonEncode(response), _nowUtc()],
    );
  }

  String _insertAuditInTx({
    required String sessionId,
    required String agentName,
    String? changeSetId,
    required String operation,
    String? workId,
    String? documentId,
    String? proposedDocumentId,
    String? proposalId,
    int? proposalVersion,
    String? requestId,
    required String outcome,
    String? errorCode,
    Map<String, Object?>? beforeIdentity,
    Map<String, Object?>? afterIdentity,
    Map<String, Object?>? detail,
  }) {
    final id = _uuid.v4();
    _db.execute(
      '''
      INSERT INTO ai_audit_events(
        id, occurred_at, session_id, agent_name, change_set_id,
        operation, work_id, document_id, proposed_document_id,
        proposal_id, proposal_version, request_id, outcome, error_code,
        before_identity_json, after_identity_json, detail_json
      ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
      ''',
      [
        id,
        _nowUtc(),
        sessionId,
        agentName,
        changeSetId,
        operation,
        workId,
        documentId,
        proposedDocumentId,
        proposalId,
        proposalVersion,
        requestId,
        outcome,
        errorCode,
        beforeIdentity == null ? null : jsonEncode(beforeIdentity),
        afterIdentity == null ? null : jsonEncode(afterIdentity),
        detail == null ? null : jsonEncode(detail),
      ],
    );
    return id;
  }

  Row _requireDraftingChangeSetInTx(String changeSetId) {
    final cs = _db.select(
      'SELECT * FROM ai_change_sets WHERE id=?',
      [changeSetId],
    ).firstOrNull;
    if (cs == null) {
      throw WorkApiException(
        WorkApiErrorCode.documentNotFound,
        '指定された変更セットが見つかりません: $changeSetId',
      );
    }
    if (cs['status'] != 'drafting') {
      throw WorkApiException(
        WorkApiErrorCode.immutableProposal,
        '提出済みの変更セット（$changeSetId）は変更できません。新しい変更セットを作成してください。',
      );
    }
    return cs;
  }

  void _requireActiveWorkInTx(String workId) {
    final row = _db.select(
      'SELECT id, deleted FROM works WHERE id=?',
      [workId],
    ).firstOrNull;
    if (row == null || row['deleted'] != 0) {
      throw WorkApiException(
        WorkApiErrorCode.workNotFound,
        '指定された作品が見つかりません: $workId',
      );
    }
  }

  Set<String> _visibleDocumentIdsInTx(String workId) {
    final rows = _db.select(
      'SELECT id, parent, kind, deleted FROM nodes WHERE work=? ORDER BY position, id',
      [workId],
    );
    final children = <String?, List<Row>>{};
    for (final r in rows) {
      children.putIfAbsent(r['parent'] as String?, () => []).add(r);
    }
    final docs = <String>{};
    final visited = <String>{};
    void visit(String? parent) {
      for (final r in children[parent] ?? const []) {
        final id = r['id'] as String;
        if (r['deleted'] != 0 || !visited.add(id)) continue;
        if (r['kind'] == 'document') {
          docs.add(id);
        } else {
          visit(id);
        }
      }
    }

    visit(null);
    return docs;
  }

  ({List<String> folderPath, int siblingCount}) _verifyParentFolderInTx(
    String workId,
    String? parentFolderId,
  ) {
    if (parentFolderId == null) {
      final count =
          _db
                  .select(
                    'SELECT COUNT(*) AS c FROM nodes WHERE work=? AND parent IS NULL AND deleted=0',
                    [workId],
                  )
                  .single['c']
              as int;
      return (folderPath: const <String>[], siblingCount: count);
    }
    final raw = _db.select(
      'SELECT id, work, parent, name, kind, deleted FROM nodes WHERE id=?',
      [parentFolderId],
    ).firstOrNull;
    if (raw == null || raw['kind'] != 'folder') {
      throw WorkApiException(
        WorkApiErrorCode.documentNotFound,
        '指定された親フォルダが見つかりません: $parentFolderId',
      );
    }
    if (raw['work'] != workId) {
      throw WorkApiException(
        WorkApiErrorCode.documentNotInWork,
        '指定された親フォルダは別作品に属しています: $parentFolderId',
      );
    }
    final path = <String>[];
    String? cursor = parentFolderId;
    final seen = <String>{};
    while (cursor != null) {
      if (!seen.add(cursor)) {
        throw const WorkApiException(
          WorkApiErrorCode.databaseUnreadable,
          'フォルダ階層に循環参照が検出されました。',
        );
      }
      final node = _db.select(
        'SELECT parent, name, kind, deleted FROM nodes WHERE id=? AND work=?',
        [cursor, workId],
      ).firstOrNull;
      if (node == null || node['deleted'] != 0 || node['kind'] != 'folder') {
        throw WorkApiException(
          WorkApiErrorCode.documentNotFound,
          '指定された親フォルダ（または祖先フォルダ）は削除済みです: $parentFolderId',
        );
      }
      path.insert(0, node['name'] as String);
      cursor = node['parent'] as String?;
    }
    final siblings =
        _db
                .select(
                  'SELECT COUNT(*) AS c FROM nodes WHERE work=? AND parent=? AND deleted=0',
                  [workId, parentFolderId],
                )
                .single['c']
            as int;
    return (folderPath: path, siblingCount: siblings);
  }

  ({String body, BodyIdentity identity}) _verifyBaseIdentityInTx({
    required String workId,
    required BodyIdentity baseIdentity,
    required int? currentTicket,
  }) {
    if (baseIdentity.sourceKind == BodySourceKind.historicalRevision) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '過去確定版（historical_revision）を直接の編集基準には指定できません。最新の確定本文または下書きを基準にしてください。',
      );
    }
    if (storageFormat == WorkStorageFormat.editorProject) {
      if (baseIdentity.projectId != projectId ||
          baseIdentity.originSeal != _originSeal ||
          baseIdentity.editorTicket != currentTicket) {
        throw WorkApiException(
          WorkApiErrorCode.storageConflict,
          'プロジェクト世代・証跡が変更されているため競合を検出しました。再読取してください。',
          details: {
            'expected_project_id': baseIdentity.projectId,
            'actual_project_id': projectId,
            'expected_ticket': baseIdentity.editorTicket,
            'actual_ticket': currentTicket,
          },
        );
      }
    }

    final rawNode = _db.select(
      'SELECT id, work, kind, deleted FROM nodes WHERE id=?',
      [baseIdentity.documentId],
    ).firstOrNull;
    if (rawNode == null || rawNode['kind'] != 'document') {
      throw WorkApiException(
        WorkApiErrorCode.documentNotFound,
        '対象文書が見つかりません: ${baseIdentity.documentId}',
      );
    }
    if (rawNode['work'] != workId) {
      throw WorkApiException(
        WorkApiErrorCode.documentNotInWork,
        '対象文書は指定作品に属していません: ${baseIdentity.documentId}',
      );
    }
    if (!_visibleDocumentIdsInTx(workId).contains(baseIdentity.documentId)) {
      throw WorkApiException(
        WorkApiErrorCode.storageConflict,
        '対象文書が削除またはごみ箱へ移動されたため競合を検出しました: ${baseIdentity.documentId}',
      );
    }

    final docRow = _db
        .select(
          'SELECT d.head AS rev, char(1)||r.body AS body '
          'FROM documents d JOIN revisions r ON r.doc=d.id AND r.rev=d.head WHERE d.id=?',
          [baseIdentity.documentId],
        )
        .single;
    if (baseIdentity.revisionNumber != null &&
        baseIdentity.revisionNumber != baseIdentity.committedRevision) {
      throw WorkApiException(
        WorkApiErrorCode.storageConflict,
        '基準の読取リビジョン（${baseIdentity.revisionNumber}）と確定リビジョン（${baseIdentity.committedRevision}）が一致しません。',
      );
    }
    final head = docRow['rev'] as int;
    if (head != baseIdentity.committedRevision) {
      throw WorkApiException(
        WorkApiErrorCode.storageConflict,
        '確定リビジョンが更新されています（基準: rev ${baseIdentity.committedRevision}, 現在: rev $head）。',
        details: {
          'expected_revision': baseIdentity.committedRevision,
          'actual_revision': head,
        },
      );
    }

    final draftRow = _db.select(
      'SELECT id, updated, char(1)||body AS body FROM drafts '
      'WHERE doc=? AND base=? ORDER BY updated DESC, id LIMIT 1',
      [baseIdentity.documentId, head],
    ).firstOrNull;

    late final String liveBody;
    late final bool liveIsNull;
    String? liveDraftId;
    String? liveDraftUpdated;
    if (baseIdentity.sourceKind == BodySourceKind.committedRevision) {
      if (draftRow != null) {
        throw WorkApiException(
          WorkApiErrorCode.storageConflict,
          '基準読取後に書込み済み下書き（${draftRow['id']}）が発生したため競合を検出しました。',
          details: {'current_draft_id': draftRow['id']},
        );
      }
      final dec = _decodePrefixed(docRow['body'] as String?);
      liveBody = dec.text;
      liveIsNull = dec.isNull;
    } else {
      if (draftRow == null ||
          draftRow['id'] != baseIdentity.draftId ||
          draftRow['updated'] != baseIdentity.draftUpdatedAt) {
        throw WorkApiException(
          WorkApiErrorCode.storageConflict,
          '基準の下書きが更新または削除されたため競合を検出しました。',
          details: {
            'expected_draft_id': baseIdentity.draftId,
            'actual_draft_id': draftRow?['id'],
          },
        );
      }
      final dec = _decodePrefixed(draftRow['body'] as String?);
      liveBody = dec.text;
      liveIsNull = dec.isNull;
      liveDraftId = draftRow['id'] as String;
      liveDraftUpdated = draftRow['updated'] as String;
    }

    final liveSha = _sha256Utf8(liveBody);
    final liveFp = searchFingerprint(liveBody);
    if (liveSha != baseIdentity.bodySha256 ||
        liveFp != baseIdentity.bodyFingerprint ||
        liveBody.length != baseIdentity.utf16Length ||
        liveIsNull != baseIdentity.bodyIsNull) {
      throw WorkApiException(
        WorkApiErrorCode.storageConflict,
        '基準本文のハッシュまたは内容が現在DBと一致しません。',
        details: {
          'expected_sha256': baseIdentity.bodySha256,
          'actual_sha256': liveSha,
        },
      );
    }

    return (
      body: liveBody,
      identity: BodyIdentity(
        workId: workId,
        documentId: baseIdentity.documentId,
        committedRevision: head,
        revisionNumber: baseIdentity.revisionNumber ?? head,
        sourceKind: baseIdentity.sourceKind,
        draftId: liveDraftId,
        draftUpdatedAt: liveDraftUpdated,
        bodySha256: liveSha,
        bodyFingerprint: liveFp,
        utf16Length: liveBody.length,
        bodyIsNull: liveIsNull,
        projectId: projectId,
        originSeal: _originSeal,
        editorTicket: currentTicket,
      ),
    );
  }

  Map<String, Object?> _captureBaseDecorationsInTx({
    required String documentId,
    required int committedRevision,
    required String? draftId,
    required String body,
  }) {
    final refs = draftId != null
        ? _db.select(
            'SELECT id, start, end, char(1)||quote AS preserved_quote, status, char(1)||name AS preserved_name, target_doc, target_anchor '
            'FROM draft_reference WHERE draft=? ORDER BY start, end, id',
            [draftId],
          )
        : _db.select(
            'SELECT id, start, end, char(1)||quote AS preserved_quote, status, char(1)||name AS preserved_name, target_doc, target_anchor '
            'FROM revision_reference WHERE doc=? AND rev=? ORDER BY start, end, id',
            [documentId, committedRevision],
          );
    final notationSpans = parseManuscriptNotation(body);
    return {
      'notation_count': notationSpans.length,
      'references': [
        for (final r in refs)
          {
            'id': r['id'],
            'start': r['start'],
            'end': r['end'],
            'anchor': (r['preserved_quote'] as String).substring(1),
            'status': r['status'],
            'name': r['preserved_name'] == null
                ? null
                : (r['preserved_name'] as String).substring(1),
            'target_doc': r['target_doc'],
            'target_anchor': r['target_anchor'],
          },
      ],
    };
  }

  Map<String, Object?> _analyzeProposedDecorations({
    required String proposedBody,
    required Map<String, Object?> baseDecorations,
  }) {
    final notationSpans = parseManuscriptNotation(proposedBody);
    final baseRefs =
        (baseDecorations['references'] as List?)?.cast<Map<String, Object?>>() ??
        const [];
    final refStatus = <Map<String, Object?>>[];
    var reviewRequired = 0;
    for (final r in baseRefs) {
      final start = r['start'] as int;
      final end = r['end'] as int;
      final anchor = (r['anchor'] as String?) ?? '';
      final intactAtSameOffset =
          start >= 0 &&
          end <= proposedBody.length &&
          start <= end &&
          proposedBody.substring(start, end) == anchor;
      final status = intactAtSameOffset ? 'preserved_exact' : 'review_required';
      if (!intactAtSameOffset) reviewRequired++;
      refStatus.add({
        'id': r['id'],
        'original_start': start,
        'original_end': end,
        'status': status,
      });
    }
    return {
      'proposed_notation_count': notationSpans.length,
      'invalid_notation_count':
          notationSpans.where((s) => s.kind == NotationKind.invalid).length,
      'reference_impacts': refStatus,
      'review_required_reference_count': reviewRequired,
    };
  }

  void _storeBlobInTx({
    required String sha256Hex,
    required String body,
    required String fingerprint,
    required String now,
  }) {
    _db.execute(
      'INSERT OR IGNORE INTO ai_content_blobs(sha256, utf16_length, body_fingerprint, body, created_at) '
      'VALUES(?,?,?,?,?)',
      [sha256Hex, body.length, fingerprint, body, now],
    );
  }

  String _loadBlobInTx(String sha256Hex) {
    final row = _db
        .select('SELECT char(1)||body AS body FROM ai_content_blobs WHERE sha256=?', [
          sha256Hex,
        ])
        .single;
    return _decodePrefixed(row['body'] as String?).text;
  }

  int _bumpChangeSetGenerationInTx(String changeSetId, String now) {
    _db.execute(
      'UPDATE ai_change_sets SET generation=generation+1, updated_at=? WHERE id=?',
      [now, changeSetId],
    );
    return _db
            .select('SELECT generation FROM ai_change_sets WHERE id=?', [
              changeSetId,
            ])
            .single['generation']
        as int;
  }

  String? _computeSubmittedDigestInTx(
    Row cs,
    List<Row> proposals, {
    bool verifyBlobContents = false,
  }) {
    final entries = <Map<String, Object?>>[];
    for (final p in proposals) {
      final pid = p['id'] as String;
      final curVer = p['current_version'] as int;
      final v = _db
          .select(
            'SELECT * FROM ai_proposal_versions WHERE proposal_id=? AND version=?',
            [pid, curVer],
          )
          .single;
      if (verifyBlobContents) {
        final baseSha = v['base_body_sha256'] as String?;
        if (baseSha != null && _sha256Utf8(_loadBlobInTx(baseSha)) != baseSha) {
          return null;
        }
        final propSha = v['proposed_body_sha256'] as String;
        if (_sha256Utf8(_loadBlobInTx(propSha)) != propSha) {
          return null;
        }
      }
      entries.add({
        'proposal_id': pid,
        'kind': p['kind'],
        'target_document_id': p['target_document_id'],
        'proposed_document_id': p['proposed_document_id'],
        'parent_folder_id': p['parent_folder_id'],
        'proposed_position': p['proposed_position'],
        'proposed_title': v['proposed_title'] ?? p['proposed_title'],
        'version': curVer,
        'rationale': v['rationale'],
        'base_committed_revision': v['base_committed_revision'],
        'base_read_revision': v['base_read_revision'],
        'base_source_kind': v['base_source_kind'],
        'base_draft_id': v['base_draft_id'],
        'base_draft_updated_at': v['base_draft_updated_at'],
        'base_body_sha256': v['base_body_sha256'],
        'base_body_is_null': v['base_body_is_null'],
        'base_origin_seal': v['base_origin_seal'],
        'base_editor_ticket': v['base_editor_ticket'],
        'base_decorations_json': v['base_decorations_json'],
        'proposed_body_sha256': v['proposed_body_sha256'],
        'proposed_decorations_json': v['proposed_decorations_json'],
      });
    }
    return _canonicalHash({
      'digest_version': 1,
      'change_set_id': cs['id'],
      'work_id': cs['work_id'],
      'project_id': cs['project_id'],
      'generation': cs['generation'],
      'proposals': entries,
    });
  }

  static List<String> _splitLinesPreserveInfo(String text) {
    if (text.isEmpty) return const [];
    final out = <String>[];
    var start = 0;
    for (var i = 0; i < text.length; i++) {
      final u = text.codeUnitAt(i);
      if (u == 0x0A) {
        out.add(text.substring(start, i + 1));
        start = i + 1;
      } else if (u == 0x0D) {
        if (i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A) {
          out.add(text.substring(start, i + 2));
          i += 1;
          start = i + 1;
        } else {
          out.add(text.substring(start, i + 1));
          start = i + 1;
        }
      }
    }
    if (start < text.length) out.add(text.substring(start));
    return out;
  }

  static ({String text, bool isNull}) _decodePrefixed(String? raw) {
    if (raw == null) return (text: '', isNull: true);
    if (raw.isEmpty) return (text: '', isNull: false);
    return (text: raw.substring(1), isNull: false);
  }

  static String _sha256Utf8(String text) =>
      sha256.convert(utf8.encode(text)).toString();

  static String _canonicalHash(Object? value) =>
      sha256.convert(utf8.encode(jsonEncode(value))).toString();

  static String _nowUtc() => DateTime.now().toUtc().toIso8601String();

  static void _requireNonEmpty(String value, String name) {
    if (value.trim().isEmpty) {
      throw WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '$name は空にできません。',
      );
    }
  }
}
