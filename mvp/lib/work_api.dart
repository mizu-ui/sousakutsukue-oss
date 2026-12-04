import 'dart:convert';

const String workApiVersion = '1.0';

enum WorkStorageFormat {
  legacyLibrary('legacy_library'),
  editorProject('editor_project');

  const WorkStorageFormat(this.wireName);
  final String wireName;
}

enum BodySourceKind {
  committedRevision('committed_revision'),
  persistedDraft('persisted_draft'),
  historicalRevision('historical_revision');

  const BodySourceKind(this.wireName);
  final String wireName;
}

enum BodyReadPreference {
  latest('latest'),
  committed('committed'),
  draft('draft');

  const BodyReadPreference(this.wireName);
  final String wireName;

  static BodyReadPreference? parse(String? value) {
    if (value == null) return BodyReadPreference.latest;
    if (value.isEmpty) return null;
    for (final v in values) {
      if (v.wireName == value) return v;
    }
    return null;
  }
}

enum GuiUnsavedState {
  unknown('unknown');

  const GuiUnsavedState(this.wireName);
  final String wireName;
}

enum WorkApiErrorCode {
  workNotFound('WORK_NOT_FOUND', 10),
  documentNotFound('DOCUMENT_NOT_FOUND', 11),
  documentNotInWork('DOCUMENT_NOT_IN_WORK', 12),
  revisionNotFound('REVISION_NOT_FOUND', 13),
  unsupportedFormat('UNSUPPORTED_FORMAT', 20),
  databaseUnreadable('DATABASE_UNREADABLE', 21),
  storageConflict('STORAGE_CONFLICT', 22),
  idempotencyConflict('IDEMPOTENCY_CONFLICT', 23),
  schemaMigrationRequired('SCHEMA_MIGRATION_REQUIRED', 24),
  immutableProposal('IMMUTABLE_PROPOSAL', 25),
  invalidOffset('INVALID_OFFSET', 30),
  invalidArguments('INVALID_ARGUMENTS', 31),
  limitExceeded('LIMIT_EXCEEDED', 32),
  cursorExpired('CURSOR_EXPIRED', 33),
  internalError('INTERNAL_ERROR', 99);

  const WorkApiErrorCode(this.wireName, this.exitCode);
  final String wireName;
  final int exitCode;
}

class WorkApiException implements Exception {
  const WorkApiException(
    this.code,
    this.message, {
    this.details = const {},
  });

  final WorkApiErrorCode code;
  final String message;
  final Map<String, Object?> details;

  Map<String, Object?> toJson() => {
    'code': code.wireName,
    'exit_code': code.exitCode,
    'message': message,
    if (details.isNotEmpty) 'details': details,
  };

  @override
  String toString() => 'WorkApiException(${code.wireName}): $message';
}

/// Canonical identity of a document body snapshot, used for conflict detection
/// in future AI change-proposal workflows (Stage 23+).
class BodyIdentity {
  const BodyIdentity({
    required this.workId,
    required this.documentId,
    required this.committedRevision,
    required this.sourceKind,
    required this.bodySha256,
    required this.bodyFingerprint,
    required this.utf16Length,
    this.bodyIsNull = false,
    this.draftId,
    this.draftUpdatedAt,
    this.revisionNumber,
    this.projectId,
    this.originSeal,
    this.editorTicket,
    this.guiUnsavedState = GuiUnsavedState.unknown,
  });

  final String workId;
  final String documentId;
  final int committedRevision;
  final BodySourceKind sourceKind;
  final String bodySha256;
  final String bodyFingerprint;
  final int utf16Length;
  final bool bodyIsNull;
  final String? draftId;
  final String? draftUpdatedAt;
  final int? revisionNumber;
  final String? projectId;
  final String? originSeal;
  final int? editorTicket;
  final GuiUnsavedState guiUnsavedState;

  Map<String, Object?> toJson() => {
    'work_id': workId,
    'document_id': documentId,
    'committed_revision': committedRevision,
    'revision': revisionNumber ?? committedRevision,
    'source_kind': sourceKind.wireName,
    'draft_id': draftId,
    'draft_updated_at': draftUpdatedAt,
    'body_sha256': bodySha256,
    'body_fingerprint': bodyFingerprint,
    'utf16_length': utf16Length,
    'body_is_null': bodyIsNull,
    if (projectId != null) 'project_id': projectId,
    if (originSeal != null) 'origin_seal': originSeal,
    if (editorTicket != null) 'editor_ticket': editorTicket,
    'gui_unsaved_state': guiUnsavedState.wireName,
  };

  static BodyIdentity fromJson(Map<String, Object?> json) {
    BodySourceKind? parseKind(Object? raw) {
      for (final k in BodySourceKind.values) {
        if (k.wireName == raw) return k;
      }
      return null;
    }

    final workId = json['work_id'];
    final docId = json['document_id'];
    final committedRev = json['committed_revision'];
    final rev = json['revision'];
    final kind = parseKind(json['source_kind']);
    final sha = json['body_sha256'];
    final fp = json['body_fingerprint'];
    final len = json['utf16_length'];
    final isNull = json['body_is_null'];
    if (workId is! String ||
        workId.isEmpty ||
        docId is! String ||
        docId.isEmpty ||
        committedRev is! int ||
        kind == null ||
        sha is! String ||
        sha.isEmpty ||
        fp is! String ||
        fp.isEmpty ||
        len is! int ||
        len < 0) {
      throw const WorkApiException(
        WorkApiErrorCode.invalidArguments,
        'base_identity の必須フィールドが不足または不正です。',
      );
    }
    return BodyIdentity(
      workId: workId,
      documentId: docId,
      committedRevision: committedRev,
      revisionNumber: rev is int ? rev : committedRev,
      sourceKind: kind,
      draftId: json['draft_id'] as String?,
      draftUpdatedAt: json['draft_updated_at'] as String?,
      bodySha256: sha,
      bodyFingerprint: fp,
      utf16Length: len,
      bodyIsNull: isNull is bool ? isNull : false,
      projectId: json['project_id'] as String?,
      originSeal: json['origin_seal'] as String?,
      editorTicket: json['editor_ticket'] as int?,
    );
  }
}

class WorkSummary {
  const WorkSummary({
    required this.workId,
    required this.name,
    required this.status,
    required this.storageFormat,
    required this.documentCount,
    required this.folderCount,
    this.projectId,
  });

  final String workId;
  final String name;
  final String status;
  final WorkStorageFormat storageFormat;
  final int documentCount;
  final int folderCount;
  final String? projectId;

  Map<String, Object?> toJson() => {
    'work_id': workId,
    'name': name,
    'status': status,
    'storage_format': storageFormat.wireName,
    'document_count': documentCount,
    'folder_count': folderCount,
    if (projectId != null) 'project_id': projectId,
  };
}

class DocumentNodeSummary {
  const DocumentNodeSummary({
    required this.id,
    required this.name,
    required this.kind,
    required this.workId,
    required this.parentId,
    required this.position,
    required this.folderPath,
    this.committedRevision,
    this.hasPersistedDraft = false,
  });

  final String id;
  final String name;
  final String kind;
  final String workId;
  final String? parentId;
  final int position;
  final List<String> folderPath;
  final int? committedRevision;
  final bool hasPersistedDraft;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    'work_id': workId,
    'parent_id': parentId,
    'position': position,
    'folder_path': folderPath,
    if (kind == 'document') 'committed_revision': committedRevision,
    if (kind == 'document') 'has_persisted_draft': hasPersistedDraft,
  };
}

class PageInfo {
  const PageInfo({
    required this.returnedCount,
    required this.hasMore,
    this.totalCount,
    this.offset,
    this.limit,
    this.nextOffset,
    this.nextCursor,
  });

  final int returnedCount;
  final bool hasMore;
  final int? totalCount;
  final int? offset;
  final int? limit;
  final int? nextOffset;
  final String? nextCursor;

  Map<String, Object?> toJson() => {
    'returned_count': returnedCount,
    'has_more': hasMore,
    if (totalCount != null) 'total_count': totalCount,
    if (offset != null) 'offset': offset,
    if (limit != null) 'limit': limit,
    if (nextOffset != null) 'next_offset': nextOffset,
    if (nextCursor != null) 'next_cursor': nextCursor,
  };
}

class DocumentSliceResult {
  const DocumentSliceResult({
    required this.documentName,
    required this.identity,
    required this.saveState,
    required this.body,
    required this.startOffset,
    required this.endOffset,
    required this.requestedOffset,
    required this.requestedLength,
    required this.rangeAdjusted,
    required this.hasMore,
    this.nextOffset,
    this.isHead,
    this.createdAt,
  });

  final String documentName;
  final BodyIdentity identity;
  final String saveState;
  final String body;
  final int startOffset;
  final int endOffset;
  final int requestedOffset;
  final int? requestedLength;
  final bool rangeAdjusted;
  final bool hasMore;
  final int? nextOffset;
  final bool? isHead;
  final String? createdAt;

  Map<String, Object?> toJson() => {
    'work_id': identity.workId,
    'document_id': identity.documentId,
    'document_name': documentName,
    'body': body,
    'utf16_length': identity.utf16Length,
    'returned_utf16_length': body.length,
    'start_offset': startOffset,
    'end_offset': endOffset,
    'next_offset': nextOffset,
    'has_more': hasMore,
    'range_adjusted': rangeAdjusted,
    'requested_offset': requestedOffset,
    if (requestedLength != null) 'requested_length': requestedLength,
    'body_sha256': identity.bodySha256,
    'body_fingerprint': identity.bodyFingerprint,
    'body_is_null': identity.bodyIsNull,
    'committed_revision': identity.committedRevision,
    'revision': identity.revisionNumber ?? identity.committedRevision,
    if (isHead != null) 'is_head': isHead,
    if (createdAt != null) 'committed_created_at': createdAt,
    'draft_id': identity.draftId,
    'draft_updated_at': identity.draftUpdatedAt,
    'source_kind': identity.sourceKind.wireName,
    'save_state': saveState,
    'gui_unsaved_state': identity.guiUnsavedState.wireName,
    'identity': identity.toJson(),
  };
}

class DocumentInspection {
  const DocumentInspection({
    required this.documentName,
    required this.parentId,
    required this.folderPath,
    required this.position,
    required this.committedIdentity,
    required this.latestIdentity,
    required this.saveState,
    required this.revisionCount,
    required this.committedCreatedAt,
    required this.anchorCount,
    required this.linkCount,
  });

  final String documentName;
  final String? parentId;
  final List<String> folderPath;
  final int position;
  final BodyIdentity committedIdentity;
  final BodyIdentity latestIdentity;
  final String saveState;
  final int revisionCount;
  final String committedCreatedAt;
  final int anchorCount;
  final int linkCount;

  Map<String, Object?> toJson() => {
    'work_id': latestIdentity.workId,
    'document_id': latestIdentity.documentId,
    'document_name': documentName,
    'parent_id': parentId,
    'folder_path': folderPath,
    'position': position,
    'save_state': saveState,
    'has_persisted_draft':
        latestIdentity.sourceKind == BodySourceKind.persistedDraft,
    'revision_count': revisionCount,
    'committed_revision': committedIdentity.committedRevision,
    'committed_created_at': committedCreatedAt,
    'committed_identity': committedIdentity.toJson(),
    'latest_identity': latestIdentity.toJson(),
    'anchor_count': anchorCount,
    'link_count': linkCount,
    'gui_unsaved_state': latestIdentity.guiUnsavedState.wireName,
  };
}

class RevisionSummary {
  const RevisionSummary({
    required this.documentId,
    required this.revision,
    required this.createdAt,
    required this.isHead,
    required this.utf16Length,
    required this.bodySha256,
    required this.bodyFingerprint,
    this.bodyIsNull = false,
  });

  final String documentId;
  final int revision;
  final String createdAt;
  final bool isHead;
  final int utf16Length;
  final String bodySha256;
  final String bodyFingerprint;
  final bool bodyIsNull;

  Map<String, Object?> toJson() => {
    'document_id': documentId,
    'revision': revision,
    'created_at': createdAt,
    'is_head': isHead,
    'utf16_length': utf16Length,
    'body_is_null': bodyIsNull,
    'body_sha256': bodySha256,
    'body_fingerprint': bodyFingerprint,
  };
}

class WorkSearchHit {
  const WorkSearchHit({
    required this.workId,
    required this.documentId,
    required this.documentName,
    required this.startOffset,
    required this.endOffset,
    required this.match,
    required this.before,
    required this.after,
    required this.documentMatchCount,
    required this.identity,
  });

  final String workId;
  final String documentId;
  final String documentName;
  final int startOffset;
  final int endOffset;
  final String match;
  final String before;
  final String after;
  final int documentMatchCount;
  final BodyIdentity identity;

  Map<String, Object?> toJson() => {
    'work_id': workId,
    'document_id': documentId,
    'document_name': documentName,
    'start_offset': startOffset,
    'end_offset': endOffset,
    'match': match,
    'before': before,
    'after': after,
    'document_match_count': documentMatchCount,
    'source_kind': identity.sourceKind.wireName,
    'committed_revision': identity.committedRevision,
    'draft_id': identity.draftId,
    'body_sha256': identity.bodySha256,
    'body_fingerprint': identity.bodyFingerprint,
  };
}

class WorkSearchResult {
  const WorkSearchResult({
    required this.workId,
    required this.query,
    required this.sourcePreference,
    required this.hits,
    required this.page,
  });

  final String workId;
  final String query;
  final BodyReadPreference sourcePreference;
  final List<WorkSearchHit> hits;
  final PageInfo page;

  Map<String, Object?> toJson() => {
    'work_id': workId,
    'query': query,
    'source_preference': sourcePreference.wireName,
    'hits': [for (final h in hits) h.toJson()],
  };
}

/// Read-only work operations interface shared by CLI, scripts, and future GUI
/// / AI proposal services. Pure Dart with zero Flutter dependencies.
abstract interface class WorkReadOperations {
  WorkStorageFormat get storageFormat;
  String get targetPath;
  String? get projectId;

  List<WorkSummary> listWorks();

  ({List<DocumentNodeSummary> items, PageInfo page}) listDocuments(
    String workId, {
    int offset = 0,
    int limit = 200,
  });

  DocumentSliceResult readDocument(
    String workId,
    String documentId, {
    BodyReadPreference source = BodyReadPreference.latest,
    int offset = 0,
    int? length,
    bool full = false,
    int? maxFullChars,
  });

  DocumentInspection inspectDocument(String workId, String documentId);

  Future<WorkSearchResult> searchText(
    String workId,
    String query, {
    BodyReadPreference source = BodyReadPreference.latest,
    String? cursor,
    int limit = 30,
  });

  ({List<RevisionSummary> items, PageInfo page}) listRevisions(
    String workId,
    String documentId, {
    int offset = 0,
    int limit = 50,
  });

  DocumentSliceResult readRevision(
    String workId,
    String documentId,
    int revision, {
    int offset = 0,
    int? length,
    bool full = false,
    int? maxFullChars,
  });

  void close();
}

/// Extension contract for Stage 23+ AI proposal drafting services.
///
/// Implementations MUST re-verify [BodyIdentity] (including `projectId`,
/// `originSeal`, `editorTicket`, `committedRevision`, `bodySha256`, and
/// `bodyIsNull`) atomically inside the same write transaction that registers
/// a proposal, rejecting stale bases with `STORAGE_CONFLICT`.
///
/// Author-only decisions (apply, reject, undo, redo, confirm) are intentionally
/// excluded from this port and belong exclusively to the GUI author workflow,
/// which must additionally reconcile against any unsaved GUI editor buffer.
abstract interface class AiProposalDraftingPort {
  Future<String> createChangeSet({
    required String workId,
    required String summary,
    required String authorAgent,
  });

  Future<String> registerDocumentProposal({
    required String changeSetId,
    required BodyIdentity baseIdentity,
    required String proposedBody,
    required String rationale,
  });

  Future<bool> verifyBaseIdentity(BodyIdentity baseIdentity);
}

/// Standard versioned JSON response envelope for CLI output.
Map<String, Object?> encodeWorkApiSuccess({
  required String command,
  required String sourceTarget,
  WorkStorageFormat? storageFormat,
  bool readOnly = true,
  Map<String, Object?>? target,
  required Object? result,
  PageInfo? page,
}) => {
  'api_version': workApiVersion,
  'ok': true,
  'command': command,
  'source': {
    'target': sourceTarget,
    if (storageFormat != null) 'storage_format': storageFormat.wireName,
    'read_only': readOnly,
    'gui_unsaved_state': GuiUnsavedState.unknown.wireName,
  },
  if (target != null && target.isNotEmpty) 'target': target,
  'result': result,
  if (page != null) 'page': page.toJson(),
};

Map<String, Object?> encodeWorkApiError({
  required String command,
  String? sourceTarget,
  bool readOnly = true,
  required WorkApiException error,
}) => {
  'api_version': workApiVersion,
  'ok': false,
  'command': command,
  if (sourceTarget != null)
    'source': {
      'target': sourceTarget,
      'read_only': readOnly,
      'gui_unsaved_state': GuiUnsavedState.unknown.wireName,
    },
  'error': error.toJson(),
};

String prettyJson(Map<String, Object?> payload) =>
    const JsonEncoder.withIndent('  ').convert(payload);
