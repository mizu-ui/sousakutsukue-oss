import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:characters/characters.dart';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'ai_proposal_schema.dart';
import 'author_review_schema.dart';
import 'editor_project_format.dart';
import 'manuscript_search.dart';
import 'sqlite_open.dart';
import 'store.dart';
import 'work_api.dart';

const int defaultDocumentListLimit = 200;
const int maxDocumentListLimit = 1000;
const int defaultReadSliceLength = 16384;
const int maxReadSliceLength = 65536;
const int defaultMaxFullChars = 524288;
const int defaultSearchLimit = 30;
const int maxSearchLimit = 100;
const int defaultRevisionListLimit = 50;
const int maxRevisionListLimit = 200;

const _editorProjectWatchedTables = <String>[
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
];

/// Pure-Dart, strictly read-only work service backed by SQLite.
///
/// Guarantees:
/// - Never creates, migrates, repairs, or mutates any database content, schema,
///   or application settings.
/// - Opens with [OpenMode.readOnly] and enforces `PRAGMA query_only=ON`.
/// - Supports both legacy library (`NOVL` v3) and editor project (`STPR` v2),
///   verifying project origin evidence, provenance hash, triggers, and
///   per-transaction `editor_state` ticket/dirty integrity.
/// - Note on SQLite WAL sidecars: when opening a `journal_mode=WAL` database in
///   a writable directory without existing `-shm`, SQLite itself may create a
///   temporary `-shm` index file during connection lifetime even under
///   `OpenMode.readOnly`; logical DB content and main DB bytes remain untouched.
class SqliteWorkReader implements WorkReadOperations {
  SqliteWorkReader._({
    required Database db,
    required this.storageFormat,
    required this.targetPath,
    this.projectId,
    String? originSeal,
  }) : _db = db,
       _originSeal = originSeal;

  final Database _db;
  final String? _originSeal;

  @override
  final WorkStorageFormat storageFormat;

  @override
  final String targetPath;

  @override
  final String? projectId;

  bool _closed = false;

  static SqliteWorkReader open(String rawTargetPath) {
    final dbFile = _resolveTargetDatabaseFile(rawTargetPath);
    Database db;
    try {
      db = openSqliteDatabase(dbFile.path, mode: OpenMode.readOnly);
    } on SqliteException catch (e) {
      throw _classifySqliteException(e, 'SQLiteを開けませんでした。');
    }
    try {
      db.execute(
        'PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=4000',
      );
      db.execute('BEGIN');
      try {
        final appId =
            db.select('PRAGMA application_id').single.values.single as int;
        if (appId == applicationId) {
          final int version;
          try {
            version = Store.verifySchema(db);
          } on FormatException catch (e) {
            throw WorkApiException(
              WorkApiErrorCode.unsupportedFormat,
              e.message,
            );
          }
          if (version != schemaVersion &&
              version != legacyProposalSchemaVersion &&
              version != legacyAuthorReviewSchemaVersion) {
            throw WorkApiException(
              WorkApiErrorCode.unsupportedFormat,
              '旧版のライブラリ形式（schema v$version）には対応していません。GUIから変換して開いてください。',
              details: {'schema_version': version},
            );
          }
          try {
            Store.integrity(db);
          } on FormatException catch (e) {
            throw WorkApiException(
              WorkApiErrorCode.databaseUnreadable,
              e.message,
            );
          }
          return SqliteWorkReader._(
            db: db,
            storageFormat: WorkStorageFormat.legacyLibrary,
            targetPath: dbFile.path,
          );
        }

        if (appId == editorProjectApplicationId) {
          final verified = _verifyEditorProjectInTx(db, dbFile);
          return SqliteWorkReader._(
            db: db,
            storageFormat: WorkStorageFormat.editorProject,
            targetPath: dbFile.path,
            projectId: verified.projectId,
            originSeal: verified.originSeal,
          );
        }

        throw WorkApiException(
          WorkApiErrorCode.unsupportedFormat,
          '創作机のSQLite形式ではありません。',
          details: {'application_id': '0x${appId.toRadixString(16)}'},
        );
      } finally {
        if (!db.autocommit) db.execute('ROLLBACK');
      }
    } on WorkApiException {
      db.close();
      rethrow;
    } on SqliteException catch (e) {
      db.close();
      throw _classifySqliteException(e, 'SQLiteの検査に失敗しました。');
    } catch (e) {
      db.close();
      throw WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        'データベースを開けませんでした: $e',
      );
    }
  }

  static ({String projectId, String originSeal, int ticket})
  _verifyEditorProjectInTx(Database db, File dbFile) {
    final userVersion =
        db.select('PRAGMA user_version').single.values.single as int;
    final encoding =
        db.select('PRAGMA encoding').single.values.single as String;
    if ((userVersion != editorProjectVersion &&
            userVersion != editorProjectProposalVersion &&
            userVersion != editorProjectAuthorReviewVersion) ||
        encoding != 'UTF-8') {
      throw WorkApiException(
        WorkApiErrorCode.unsupportedFormat,
        '非対応のプロジェクトDB形式です。',
        details: {'user_version': userVersion, 'encoding': encoding},
      );
    }

    // Require origin.json and provenance.json alongside project.sqlite.
    final originFile = File.fromUri(dbFile.parent.uri.resolve('origin.json'));
    final provenanceFile = File.fromUri(
      dbFile.parent.uri.resolve('provenance.json'),
    );
    if (FileSystemEntity.typeSync(originFile.path, followLinks: false) !=
            FileSystemEntityType.file ||
        FileSystemEntity.typeSync(provenanceFile.path, followLinks: false) !=
            FileSystemEntityType.file) {
      throw const WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        'プロジェクトの証跡ファイル（origin.json / provenance.json）が不足しています。',
      );
    }
    final originBytes = originFile.readAsBytesSync();
    final provenanceBytes = provenanceFile.readAsBytesSync();
    final originSeal = sha256.convert(originBytes).toString();
    final provenanceSha = sha256.convert(provenanceBytes).toString();

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(originBytes));
    } catch (_) {
      throw const WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        'origin.json の解析に失敗しました。',
      );
    }
    if (decoded is! Map<String, Object?> ||
        decoded['format'] != 1 ||
        decoded['origin'] is! Map<String, Object?> ||
        decoded['files'] is! Map<String, Object?>) {
      throw const WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        'origin.json の構造が不正です。',
      );
    }
    final origin = decoded['origin'] as Map<String, Object?>;
    final files = decoded['files'] as Map<String, Object?>;
    final provEntry = files['provenance.json'];
    if (provEntry is! Map<String, Object?> ||
        provEntry['sha256'] != provenanceSha) {
      throw const WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        'provenance.json のSHA-256が origin.json と一致しません。',
      );
    }

    final expectedProject = origin['project'];
    final expectedLibrary = origin['library'];
    final expectedWork = origin['work'];
    final expectedSourceSha = origin['sourceSha256'];
    final expectedSourceVersion = origin['sourceVersion'];
    if (expectedProject is! String ||
        expectedLibrary is! String ||
        expectedWork is! String ||
        expectedSourceSha is! String ||
        expectedSourceVersion is! int) {
      throw const WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        'origin.json の由来項目が不足しています。',
      );
    }

    // Verify all 48 editor_touch_* triggers exist.
    final triggerNames = <String>{
      for (final r in db.select(
        "SELECT name FROM sqlite_schema WHERE type='trigger'",
      ))
        r['name'] as String,
    };
    for (final table in _editorProjectWatchedTables) {
      for (final verb in const ['insert', 'update', 'delete']) {
        if (!triggerNames.contains('editor_touch_${table}_$verb')) {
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
          if (!triggerNames.contains('editor_touch_${table}_$verb')) {
            throw WorkApiException(
              WorkApiErrorCode.databaseUnreadable,
              'プロジェクトDBの作者判断必須トリガーが欠落しています: editor_touch_${table}_$verb',
            );
          }
        }
      }
    }

    final int ticket;
    try {
      ticket = verifiedEditorTicket(db, originSeal: originSeal);
      Store.integrity(db);
    } on FormatException catch (e) {
      throw WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        e.message,
      );
    }

    final meta = db.select('SELECT * FROM migration_metadata');
    final works = db.select('SELECT id FROM works');
    if (meta.length != 1 ||
        works.length != 1 ||
        works.single['id'] != expectedWork ||
        meta.single['work'] != expectedWork ||
        meta.single['project'] != expectedProject ||
        meta.single['library'] != expectedLibrary ||
        meta.single['source_sha256'] != expectedSourceSha ||
        meta.single['source_version'] != expectedSourceVersion) {
      throw const WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        'プロジェクトDBのメタデータが origin.json と一致しません。',
      );
    }
    return (
      projectId: expectedProject,
      originSeal: originSeal,
      ticket: ticket,
    );
  }

  static File _resolveTargetDatabaseFile(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '対象パス（--target）を指定してください。',
      );
    }
    final kind = FileSystemEntity.typeSync(trimmed, followLinks: true);
    if (kind == FileSystemEntityType.notFound) {
      throw WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        '指定された対象が見つかりません: $trimmed',
      );
    }
    File candidate;
    if (kind == FileSystemEntityType.file) {
      candidate = File(trimmed);
    } else if (kind == FileSystemEntityType.directory) {
      final dir = Directory(trimmed);
      final projectDb = File.fromUri(dir.uri.resolve('project.sqlite'));
      if (FileSystemEntity.typeSync(projectDb.path, followLinks: false) ==
          FileSystemEntityType.file) {
        candidate = projectDb;
      } else {
        throw WorkApiException(
          WorkApiErrorCode.unsupportedFormat,
          '指定ディレクトリ直下に project.sqlite が見つかりません。対象DBファイルまたは作品プロジェクトディレクトリを明示指定してください。',
          details: {'target': trimmed},
        );
      }
    } else {
      throw WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        '指定パスは通常のファイルまたはディレクトリではありません: $trimmed',
      );
    }
    if (candidate.lengthSync() == 0) {
      throw const WorkApiException(
        WorkApiErrorCode.databaseUnreadable,
        '0バイトのSQLiteファイルです。作成が中断された可能性があります。',
      );
    }
    return candidate;
  }

  static WorkApiException _classifySqliteException(
    SqliteException e,
    String fallback,
  ) {
    if (e.resultCode == 5 || e.resultCode == 6) {
      return WorkApiException(
        WorkApiErrorCode.storageConflict,
        'データベースが他プロセスによりロックされています。しばらく待ってから再試行してください。',
        details: {'sqlite_code': e.extendedResultCode},
      );
    }
    return WorkApiException(
      WorkApiErrorCode.databaseUnreadable,
      '$fallback (${e.message})',
      details: {'sqlite_code': e.extendedResultCode},
    );
  }

  T _readTransaction<T>(T Function(int? editorTicket) action) {
    if (_closed) {
      throw const WorkApiException(
        WorkApiErrorCode.internalError,
        'WorkReaderは既に閉じられています。',
      );
    }
    try {
      _db.execute('BEGIN');
      try {
        int? ticket;
        if (storageFormat == WorkStorageFormat.editorProject) {
          try {
            ticket = verifiedEditorTicket(_db, originSeal: _originSeal);
          } on FormatException catch (e) {
            throw WorkApiException(
              WorkApiErrorCode.storageConflict,
              e.message,
            );
          }
        }
        return action(ticket);
      } finally {
        if (!_db.autocommit) _db.execute('ROLLBACK');
      }
    } on WorkApiException {
      rethrow;
    } on SqliteException catch (e) {
      throw _classifySqliteException(e, 'SQLiteの読み取りに失敗しました。');
    }
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _db.close();
  }

  @override
  List<WorkSummary> listWorks() => _readTransaction((_) {
    final rows = _db.select(
      'SELECT id, name, position, deleted FROM works WHERE deleted=0 ORDER BY position, id',
    );
    return [for (final row in rows) _buildWorkSummary(row)];
  });

  WorkSummary _buildWorkSummary(Row workRow) {
    final workId = workRow['id'] as String;
    final visible = _visibleNodesInTx(workId);
    var docCount = 0;
    var folderCount = 0;
    for (final node in visible) {
      if (node.kind == 'document') {
        docCount++;
      } else {
        folderCount++;
      }
    }
    return WorkSummary(
      workId: workId,
      name: workRow['name'] as String,
      status: 'active',
      storageFormat: storageFormat,
      documentCount: docCount,
      folderCount: folderCount,
      projectId: projectId,
    );
  }

  @override
  ({List<DocumentNodeSummary> items, PageInfo page}) listDocuments(
    String workId, {
    int offset = 0,
    int limit = defaultDocumentListLimit,
  }) {
    if (offset < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidOffset,
        'offsetは0以上を指定してください。',
      );
    }
    if (limit <= 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'limitは1以上を指定してください。',
      );
    }
    if (limit > maxDocumentListLimit) {
      throw WorkApiException(
        WorkApiErrorCode.limitExceeded,
        'list_documentsのlimit上限（$maxDocumentListLimit）を超えています。',
        details: {'max_limit': maxDocumentListLimit, 'requested': limit},
      );
    }
    return _readTransaction((_) {
      _requireActiveWorkInTx(workId);
      final all = _visibleNodesInTx(workId);
      final start = math.min(offset, all.length);
      final end = math.min(start + limit, all.length);
      final slice = all.sublist(start, end);
      final hasMore = end < all.length;
      return (
        items: slice,
        page: PageInfo(
          returnedCount: slice.length,
          hasMore: hasMore,
          totalCount: all.length,
          offset: start,
          limit: limit,
          nextOffset: hasMore ? end : null,
        ),
      );
    });
  }

  @override
  DocumentSliceResult readDocument(
    String workId,
    String documentId, {
    BodyReadPreference source = BodyReadPreference.latest,
    int offset = 0,
    int? length,
    bool full = false,
    int? maxFullChars,
  }) {
    _validateSliceParams(
      offset: offset,
      length: length,
      full: full,
      maxFullChars: maxFullChars,
    );
    return _readTransaction((ticket) {
      final node = _requireVisibleDocumentInTx(workId, documentId);
      final resolved = _loadDocumentBodyInTx(
        workId,
        documentId,
        source,
        editorTicket: ticket,
      );
      final slice = _sliceBodySafe(
        resolved.body,
        offset: offset,
        length: length,
        full: full,
        maxFullChars: maxFullChars,
      );
      final isDraft = resolved.identity.sourceKind == BodySourceKind.persistedDraft;
      return DocumentSliceResult(
        documentName: node.name,
        identity: resolved.identity,
        saveState: resolved.saveState,
        body: slice.text,
        startOffset: slice.start,
        endOffset: slice.end,
        requestedOffset: offset,
        requestedLength: full ? null : (length ?? defaultReadSliceLength),
        rangeAdjusted: slice.adjusted,
        hasMore: slice.hasMore,
        nextOffset: slice.hasMore ? slice.end : null,
        isHead: isDraft ? null : true,
        createdAt: resolved.committedCreatedAt,
      );
    });
  }

  @override
  DocumentInspection inspectDocument(String workId, String documentId) =>
      _readTransaction((ticket) {
        final node = _requireVisibleDocumentInTx(workId, documentId);
        final committed = _loadDocumentBodyInTx(
          workId,
          documentId,
          BodyReadPreference.committed,
          editorTicket: ticket,
        );
        final latest = _loadDocumentBodyInTx(
          workId,
          documentId,
          BodyReadPreference.latest,
          editorTicket: ticket,
        );
        final revCount =
            _db
                    .select(
                      'SELECT COUNT(*) AS c FROM revisions WHERE doc=?',
                      [documentId],
                    )
                    .single['c']
                as int;
        final refRows = _db.select(
          'SELECT target_doc FROM revision_reference WHERE doc=? AND rev=?',
          [documentId, committed.identity.committedRevision],
        );
        var anchors = 0;
        var links = 0;
        for (final r in refRows) {
          if (r['target_doc'] == null) {
            anchors++;
          } else {
            links++;
          }
        }
        return DocumentInspection(
          documentName: node.name,
          parentId: node.parentId,
          folderPath: node.folderPath,
          position: node.position,
          committedIdentity: committed.identity,
          latestIdentity: latest.identity,
          saveState: latest.saveState,
          revisionCount: revCount,
          committedCreatedAt: committed.committedCreatedAt,
          anchorCount: anchors,
          linkCount: links,
        );
      });

  @override
  Future<WorkSearchResult> searchText(
    String workId,
    String query, {
    BodyReadPreference source = BodyReadPreference.latest,
    String? cursor,
    int limit = defaultSearchLimit,
  }) async {
    if (query.isEmpty) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '検索語（--query）は空にできません。',
      );
    }
    if (limit <= 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'limitは1以上を指定してください。',
      );
    }
    if (limit > maxSearchLimit) {
      throw WorkApiException(
        WorkApiErrorCode.limitExceeded,
        'search_textのlimit上限（$maxSearchLimit）を超えています。',
        details: {'max_limit': maxSearchLimit, 'requested': limit},
      );
    }
    if (source == BodyReadPreference.draft) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'search_textのsourceには latest または committed を指定してください。',
      );
    }
    return _readTransaction((ticket) {
      _requireActiveWorkInTx(workId);
      final docs = _visibleNodesInTx(
        workId,
      ).where((n) => n.kind == 'document').toList();
      final stateHash = _workSearchStateHashInTx(
        workId,
        docs,
        source,
        editorTicket: ticket,
      );

      var startDoc = 0;
      var startOffset = 0;
      String? expectedDocSha;
      if (cursor != null && cursor.isNotEmpty) {
        final decoded = _decodeSearchCursor(cursor);
        if (decoded.query != query ||
            decoded.source != source.wireName ||
            decoded.workId != workId ||
            decoded.targetPath != targetPath ||
            decoded.workHash != stateHash ||
            decoded.docIndex < 0 ||
            decoded.docIndex > docs.length ||
            decoded.offset < 0) {
          throw const WorkApiException(
            WorkApiErrorCode.cursorExpired,
            '検索カーソルが失効しています（文書更新または条件不一致）。最初から再検索してください。',
          );
        }
        startDoc = decoded.docIndex;
        startOffset = decoded.offset;
        expectedDocSha = decoded.docSha256;
      }

      final hits = <WorkSearchHit>[];
      var remaining = limit;
      String? nextCursor;

      for (var i = startDoc; i < docs.length; i++) {
        final doc = docs[i];
        final loaded = _loadDocumentBodyInTx(
          workId,
          doc.id,
          source,
          editorTicket: ticket,
        );
        if (i == startDoc &&
            expectedDocSha != null &&
            loaded.identity.bodySha256 != expectedDocSha) {
          throw const WorkApiException(
            WorkApiErrorCode.cursorExpired,
            '検索継続対象の本文が変更されたためカーソルが失効しました。最初から再検索してください。',
          );
        }
        final body = loaded.body;
        final after = i == startDoc ? startOffset : 0;
        var docCount = 0;
        int? nextInDoc;
        final docHits = <({int start, int end, String before, String after})>[];

        for (final matchOffset in literalMatches(body, query)) {
          docCount++;
          if (matchOffset < after) continue;
          if (remaining == 0) {
            nextInDoc ??= matchOffset;
            continue;
          }
          final end = matchOffset + query.length;
          docHits.add((
            start: matchOffset,
            end: end,
            before: body.substring(
              _safeSurrogateBoundary(body, matchOffset - 24, forward: false),
              matchOffset,
            ),
            after: body.substring(
              end,
              _safeSurrogateBoundary(body, end + 24, forward: true),
            ),
          ));
          remaining--;
        }

        for (final h in docHits) {
          hits.add(
            WorkSearchHit(
              workId: workId,
              documentId: doc.id,
              documentName: doc.name,
              startOffset: h.start,
              endOffset: h.end,
              match: query,
              before: h.before,
              after: h.after,
              documentMatchCount: docCount,
              identity: loaded.identity,
            ),
          );
        }

        if (nextInDoc != null) {
          nextCursor = _encodeSearchCursor(
            targetPath: targetPath,
            workId: workId,
            query: query,
            source: source.wireName,
            docIndex: i,
            offset: nextInDoc,
            workHash: stateHash,
            docSha256: loaded.identity.bodySha256,
          );
          break;
        }
        if (remaining == 0 && i + 1 < docs.length) {
          nextCursor = _encodeSearchCursor(
            targetPath: targetPath,
            workId: workId,
            query: query,
            source: source.wireName,
            docIndex: i + 1,
            offset: 0,
            workHash: stateHash,
            docSha256: null,
          );
          break;
        }
      }

      return WorkSearchResult(
        workId: workId,
        query: query,
        sourcePreference: source,
        hits: hits,
        page: PageInfo(
          returnedCount: hits.length,
          hasMore: nextCursor != null,
          limit: limit,
          nextCursor: nextCursor,
        ),
      );
    });
  }

  @override
  ({List<RevisionSummary> items, PageInfo page}) listRevisions(
    String workId,
    String documentId, {
    int offset = 0,
    int limit = defaultRevisionListLimit,
  }) {
    if (offset < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidOffset,
        'offsetは0以上を指定してください。',
      );
    }
    if (limit <= 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'limitは1以上を指定してください。',
      );
    }
    if (limit > maxRevisionListLimit) {
      throw WorkApiException(
        WorkApiErrorCode.limitExceeded,
        'list_revisionsのlimit上限（$maxRevisionListLimit）を超えています。',
        details: {'max_limit': maxRevisionListLimit, 'requested': limit},
      );
    }
    return _readTransaction((_) {
      _requireVisibleDocumentInTx(workId, documentId);
      final head =
          _db
                  .select('SELECT head FROM documents WHERE id=?', [documentId])
                  .single['head']
              as int;
      final total =
          _db
                  .select(
                    'SELECT COUNT(*) AS c FROM revisions WHERE doc=?',
                    [documentId],
                  )
                  .single['c']
              as int;
      final rows = _db.select(
        'SELECT rev, created, char(1)||body AS body FROM revisions '
        'WHERE doc=? ORDER BY rev DESC LIMIT ? OFFSET ?',
        [documentId, limit, offset],
      );
      final items = <RevisionSummary>[
        for (final row in rows)
          () {
            final decoded = _decodePrefixedBody(row['body'] as String?);
            final rev = row['rev'] as int;
            return RevisionSummary(
              documentId: documentId,
              revision: rev,
              createdAt: row['created'] as String,
              isHead: rev == head,
              utf16Length: decoded.text.length,
              bodyIsNull: decoded.isNull,
              bodySha256: _sha256Utf8(decoded.text),
              bodyFingerprint: searchFingerprint(decoded.text),
            );
          }(),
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

  @override
  DocumentSliceResult readRevision(
    String workId,
    String documentId,
    int revision, {
    int offset = 0,
    int? length,
    bool full = false,
    int? maxFullChars,
  }) {
    if (revision < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'revisionは0以上を指定してください。',
      );
    }
    _validateSliceParams(
      offset: offset,
      length: length,
      full: full,
      maxFullChars: maxFullChars,
    );
    return _readTransaction((ticket) {
      final node = _requireVisibleDocumentInTx(workId, documentId);
      final head =
          _db
                  .select('SELECT head FROM documents WHERE id=?', [documentId])
                  .single['head']
              as int;
      final row = _db.select(
        'SELECT rev, created, char(1)||body AS body FROM revisions WHERE doc=? AND rev=?',
        [documentId, revision],
      ).firstOrNull;
      if (row == null) {
        throw WorkApiException(
          WorkApiErrorCode.revisionNotFound,
          '指定されたリビジョンが見つかりません: rev=$revision',
          details: {'document_id': documentId, 'revision': revision},
        );
      }
      final decoded = _decodePrefixedBody(row['body'] as String?);
      final slice = _sliceBodySafe(
        decoded.text,
        offset: offset,
        length: length,
        full: full,
        maxFullChars: maxFullChars,
      );
      final isHead = revision == head;
      final identity = BodyIdentity(
        workId: workId,
        documentId: documentId,
        committedRevision: head,
        revisionNumber: revision,
        sourceKind: BodySourceKind.historicalRevision,
        bodySha256: _sha256Utf8(decoded.text),
        bodyFingerprint: searchFingerprint(decoded.text),
        utf16Length: decoded.text.length,
        bodyIsNull: decoded.isNull,
        projectId: projectId,
        originSeal: _originSeal,
        editorTicket: ticket,
      );
      return DocumentSliceResult(
        documentName: node.name,
        identity: identity,
        saveState: isHead ? 'historical_head_revision' : 'historical_revision',
        body: slice.text,
        startOffset: slice.start,
        endOffset: slice.end,
        requestedOffset: offset,
        requestedLength: full ? null : (length ?? defaultReadSliceLength),
        rangeAdjusted: slice.adjusted,
        hasMore: slice.hasMore,
        nextOffset: slice.hasMore ? slice.end : null,
        isHead: isHead,
        createdAt: row['created'] as String,
      );
    });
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
        details: {'work_id': workId},
      );
    }
  }

  DocumentNodeSummary _requireVisibleDocumentInTx(
    String workId,
    String documentId,
  ) {
    _requireActiveWorkInTx(workId);
    final raw = _db.select(
      'SELECT id, work, kind, deleted FROM nodes WHERE id=?',
      [documentId],
    ).firstOrNull;
    if (raw == null || raw['kind'] != 'document') {
      throw WorkApiException(
        WorkApiErrorCode.documentNotFound,
        '指定された文書が見つかりません: $documentId',
        details: {'document_id': documentId},
      );
    }
    if (raw['work'] != workId) {
      throw WorkApiException(
        WorkApiErrorCode.documentNotInWork,
        '指定された文書は指定作品に属していません。',
        details: {'work_id': workId, 'document_id': documentId},
      );
    }
    final visible = _visibleNodesInTx(workId);
    for (final node in visible) {
      if (node.id == documentId && node.kind == 'document') {
        return node;
      }
    }
    throw WorkApiException(
      WorkApiErrorCode.documentNotFound,
      '指定された文書は削除済み、またはごみ箱フォルダ配下にあります: $documentId',
      details: {'work_id': workId, 'document_id': documentId},
    );
  }

  List<DocumentNodeSummary> _visibleNodesInTx(String workId) {
    final rows = _db.select(
      'SELECT id, work, parent, name, kind, position, deleted '
      'FROM nodes WHERE work=? ORDER BY position, id',
      [workId],
    );
    final headByDoc = <String, int>{};
    for (final r in _db.select(
      'SELECT d.id, d.head FROM documents d JOIN nodes n ON n.id=d.id WHERE n.work=?',
      [workId],
    )) {
      headByDoc[r['id'] as String] = r['head'] as int;
    }
    final draftDocSet = <String>{};
    for (final r in _db.select(
      'SELECT dr.doc FROM drafts dr '
      'JOIN documents d ON d.id=dr.doc AND d.head=dr.base '
      'JOIN nodes n ON n.id=d.id WHERE n.work=?',
      [workId],
    )) {
      draftDocSet.add(r['doc'] as String);
    }

    final children = <String?, List<Row>>{};
    for (final row in rows) {
      children.putIfAbsent(row['parent'] as String?, () => []).add(row);
    }

    final result = <DocumentNodeSummary>[];
    final visited = <String>{};
    void visit(String? parent, List<String> path) {
      for (final row in children[parent] ?? const []) {
        final id = row['id'] as String;
        if (row['deleted'] != 0 || !visited.add(id)) continue;
        final kind = row['kind'] as String;
        final name = row['name'] as String;
        result.add(
          DocumentNodeSummary(
            id: id,
            name: name,
            kind: kind,
            workId: workId,
            parentId: parent,
            position: row['position'] as int,
            folderPath: List<String>.unmodifiable(path),
            committedRevision: kind == 'document' ? headByDoc[id] : null,
            hasPersistedDraft: kind == 'document' && draftDocSet.contains(id),
          ),
        );
        if (kind == 'folder') {
          visit(id, [...path, name]);
        }
      }
    }

    visit(null, const []);
    return result;
  }

  ({
    String body,
    BodyIdentity identity,
    String saveState,
    String committedCreatedAt,
  }) _loadDocumentBodyInTx(
    String workId,
    String documentId,
    BodyReadPreference preference, {
    required int? editorTicket,
  }) {
    final docRow = _db
        .select(
          'SELECT d.head AS rev, r.created AS created, char(1)||r.body AS body '
          'FROM documents d JOIN revisions r ON r.doc=d.id AND r.rev=d.head '
          'WHERE d.id=?',
          [documentId],
        )
        .single;
    final head = docRow['rev'] as int;
    final committedDecoded = _decodePrefixedBody(docRow['body'] as String?);
    final committedCreatedAt = docRow['created'] as String;

    final draftRow = _db.select(
      'SELECT id, updated, char(1)||body AS body FROM drafts '
      'WHERE doc=? AND base=? ORDER BY updated DESC, id LIMIT 1',
      [documentId, head],
    ).firstOrNull;

    if (preference == BodyReadPreference.draft) {
      if (draftRow == null) {
        throw WorkApiException(
          WorkApiErrorCode.storageConflict,
          '指定文書に現在の確定版（rev=$head）に基づく書込み済み下書きは存在しません。',
          details: {'document_id': documentId, 'committed_revision': head},
        );
      }
      final draftDecoded = _decodePrefixedBody(draftRow['body'] as String?);
      return (
        body: draftDecoded.text,
        identity: BodyIdentity(
          workId: workId,
          documentId: documentId,
          committedRevision: head,
          sourceKind: BodySourceKind.persistedDraft,
          draftId: draftRow['id'] as String,
          draftUpdatedAt: draftRow['updated'] as String,
          bodySha256: _sha256Utf8(draftDecoded.text),
          bodyFingerprint: searchFingerprint(draftDecoded.text),
          utf16Length: draftDecoded.text.length,
          bodyIsNull: draftDecoded.isNull,
          projectId: projectId,
          originSeal: _originSeal,
          editorTicket: editorTicket,
        ),
        saveState: 'has_persisted_draft',
        committedCreatedAt: committedCreatedAt,
      );
    }

    if (preference == BodyReadPreference.latest && draftRow != null) {
      final draftDecoded = _decodePrefixedBody(draftRow['body'] as String?);
      return (
        body: draftDecoded.text,
        identity: BodyIdentity(
          workId: workId,
          documentId: documentId,
          committedRevision: head,
          sourceKind: BodySourceKind.persistedDraft,
          draftId: draftRow['id'] as String,
          draftUpdatedAt: draftRow['updated'] as String,
          bodySha256: _sha256Utf8(draftDecoded.text),
          bodyFingerprint: searchFingerprint(draftDecoded.text),
          utf16Length: draftDecoded.text.length,
          bodyIsNull: draftDecoded.isNull,
          projectId: projectId,
          originSeal: _originSeal,
          editorTicket: editorTicket,
        ),
        saveState: 'has_persisted_draft',
        committedCreatedAt: committedCreatedAt,
      );
    }

    return (
      body: committedDecoded.text,
      identity: BodyIdentity(
        workId: workId,
        documentId: documentId,
        committedRevision: head,
        sourceKind: BodySourceKind.committedRevision,
        bodySha256: _sha256Utf8(committedDecoded.text),
        bodyFingerprint: searchFingerprint(committedDecoded.text),
        utf16Length: committedDecoded.text.length,
        bodyIsNull: committedDecoded.isNull,
        projectId: projectId,
        originSeal: _originSeal,
        editorTicket: editorTicket,
      ),
      saveState: draftRow == null ? 'committed' : 'committed_with_persisted_draft',
      committedCreatedAt: committedCreatedAt,
    );
  }

  String _workSearchStateHashInTx(
    String workId,
    List<DocumentNodeSummary> docs,
    BodyReadPreference source, {
    required int? editorTicket,
  }) {
    final buf = StringBuffer()
      ..write(targetPath)
      ..write('|')
      ..write(workId)
      ..write('|')
      ..write(projectId ?? '')
      ..write('|')
      ..write(_originSeal ?? '')
      ..write('|')
      ..write(editorTicket ?? -1)
      ..write('\n');
    for (final doc in docs) {
      final revRow = _db.select(
        'SELECT r.created, length(r.body) AS len, r.body IS NULL AS is_null '
        'FROM documents d JOIN revisions r ON r.doc=d.id AND r.rev=d.head WHERE d.id=?',
        [doc.id],
      ).firstOrNull;
      buf.write(doc.id);
      buf.write(':');
      buf.write(doc.committedRevision ?? -1);
      buf.write(':');
      buf.write(revRow?['created'] ?? '');
      buf.write(':');
      buf.write(revRow?['len'] ?? -1);
      buf.write(':');
      buf.write(revRow?['is_null'] ?? -1);
      if (source == BodyReadPreference.latest) {
        final dr = _db.select(
          'SELECT id, updated, length(body) AS len FROM drafts '
          'WHERE doc=? AND base=? ORDER BY updated DESC, id LIMIT 1',
          [doc.id, doc.committedRevision ?? -1],
        ).firstOrNull;
        if (dr != null) {
          buf.write(':');
          buf.write(dr['id']);
          buf.write('@');
          buf.write(dr['updated']);
          buf.write('#');
          buf.write(dr['len']);
        }
      }
      buf.write('\n');
    }
    return _sha256Utf8(buf.toString());
  }

  static void _validateSliceParams({
    required int offset,
    required int? length,
    required bool full,
    required int? maxFullChars,
  }) {
    if (offset < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidOffset,
        'offsetは0以上を指定してください。',
      );
    }
    if (full && offset > 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '--full と --offset > 0 は同時に指定できません。',
      );
    }
    if (full && length != null) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        '--full と --length は同時に指定できません。',
      );
    }
    if (length != null) {
      if (length <= 0) {
        throw const WorkApiException(
          WorkApiErrorCode.invalidArguments,
          'lengthは1以上を指定してください。',
        );
      }
      if (length > maxReadSliceLength) {
        throw WorkApiException(
          WorkApiErrorCode.limitExceeded,
          '部分取得のlength上限（$maxReadSliceLength）を超えています。全文取得は --full を使用してください。',
          details: {'max_length': maxReadSliceLength, 'requested': length},
        );
      }
    }
    if (maxFullChars != null && maxFullChars <= 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'max-charsは1以上を指定してください。',
      );
    }
  }

  static ({String text, int start, int end, bool adjusted, bool hasMore})
  _sliceBodySafe(
    String body, {
    required int offset,
    required int? length,
    required bool full,
    required int? maxFullChars,
  }) {
    if (offset > body.length) {
      throw WorkApiException(
        WorkApiErrorCode.invalidOffset,
        'offset（$offset）が本文長（${body.length}）を超えています。',
        details: {'offset': offset, 'utf16_length': body.length},
      );
    }
    if (full) {
      final cap = maxFullChars ?? defaultMaxFullChars;
      if (body.length > cap) {
        throw WorkApiException(
          WorkApiErrorCode.limitExceeded,
          '本文長（${body.length}）が全文取得上限（$cap）を超えています。部分取得または --max-chars の明示指定を使用してください。',
          details: {'utf16_length': body.length, 'max_chars': cap},
        );
      }
      return (
        text: body,
        start: 0,
        end: body.length,
        adjusted: false,
        hasMore: false,
      );
    }
    final reqLen = length ?? defaultReadSliceLength;
    final rawStart = offset;
    final rawEnd = math.min(rawStart + reqLen, body.length);
    final start = _snapToGraphemeBoundary(body, rawStart, forward: false);
    var end = _snapToGraphemeBoundary(body, rawEnd, forward: true);
    if (end < start) end = start;
    if (end == start && rawEnd > rawStart && start < body.length) {
      end = _snapToGraphemeBoundary(body, start + 1, forward: true);
    }
    final adjusted = start != rawStart || end != rawEnd;
    return (
      text: body.substring(start, end),
      start: start,
      end: end,
      adjusted: adjusted,
      hasMore: end < body.length,
    );
  }

  /// Snaps [offset] to an exact Unicode grapheme cluster boundary without
  /// assuming a fixed window size (expands dynamically for arbitrarily long
  /// combining marks or ZWJ sequences so slices never overlap or split clusters).
  static int _snapToGraphemeBoundary(
    String body,
    int offset, {
    required bool forward,
  }) {
    if (offset <= 0) return 0;
    if (offset >= body.length) return body.length;

    var radius = 32;
    while (true) {
      final winStart = _safeSurrogateBoundary(
        body,
        offset - radius,
        forward: false,
      );
      final winEnd = _safeSurrogateBoundary(
        body,
        offset + radius,
        forward: true,
      );
      final window = body.substring(winStart, winEnd);
      final target = offset - winStart;
      var pos = 0;
      var foundStart = 0;
      var foundEnd = window.length;
      for (final cluster in window.characters) {
        final next = pos + cluster.length;
        if (target == pos) {
          // Verify this boundary is not clipped at the left window edge.
          if (pos == 0 && winStart > 0) {
            foundStart = 0;
            foundEnd = next;
            break;
          }
          return winStart + pos;
        }
        if (target > pos && target < next) {
          foundStart = pos;
          foundEnd = next;
          break;
        }
        pos = next;
      }
      final touchesLeftEdge = foundStart == 0 && winStart > 0;
      final touchesRightEdge = foundEnd == window.length && winEnd < body.length;
      if (!touchesLeftEdge && !touchesRightEdge) {
        return winStart + (forward ? foundEnd : foundStart);
      }
      if (winStart == 0 && winEnd == body.length) {
        return forward ? foundEnd : foundStart;
      }
      radius *= 2;
    }
  }

  static int _safeSurrogateBoundary(
    String body,
    int proposed, {
    required bool forward,
  }) {
    final offset = proposed.clamp(0, body.length);
    if (offset > 0 && offset < body.length) {
      final unit = body.codeUnitAt(offset);
      if (unit >= 0xDC00 && unit <= 0xDFFF) {
        return offset + (forward ? 1 : -1);
      }
    }
    return offset;
  }

  static ({String text, bool isNull}) _decodePrefixedBody(String? raw) {
    if (raw == null) return (text: '', isNull: true);
    if (raw.isEmpty) return (text: '', isNull: false);
    return (text: raw.substring(1), isNull: false);
  }

  static String _sha256Utf8(String text) =>
      sha256.convert(utf8.encode(text)).toString();

  static String _encodeSearchCursor({
    required String targetPath,
    required String workId,
    required String query,
    required String source,
    required int docIndex,
    required int offset,
    required String workHash,
    required String? docSha256,
  }) {
    final jsonText = jsonEncode({
      'v': 2,
      'tp': targetPath,
      'w': workId,
      'q': query,
      's': source,
      'd': docIndex,
      'o': offset,
      'wf': workHash,
      if (docSha256 != null) 'ds': docSha256,
    });
    return base64Url.encode(utf8.encode(jsonText));
  }

  static ({
    String targetPath,
    String workId,
    String query,
    String source,
    int docIndex,
    int offset,
    String workHash,
    String? docSha256,
  }) _decodeSearchCursor(String cursor) {
    try {
      final decoded = jsonDecode(utf8.decode(base64Url.decode(cursor)));
      if (decoded is! Map<String, Object?> || decoded['v'] != 2) {
        throw const FormatException('invalid cursor version');
      }
      return (
        targetPath: decoded['tp'] as String,
        workId: decoded['w'] as String,
        query: decoded['q'] as String,
        source: decoded['s'] as String,
        docIndex: decoded['d'] as int,
        offset: decoded['o'] as int,
        workHash: decoded['wf'] as String,
        docSha256: decoded['ds'] as String?,
      );
    } catch (_) {
      throw const WorkApiException(
        WorkApiErrorCode.cursorExpired,
        '検索カーソルの形式が不正です。最初から再検索してください。',
      );
    }
  }
}
