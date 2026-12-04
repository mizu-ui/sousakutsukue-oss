import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'ai_proposal_schema.dart';
import 'author_diff.dart';
import 'author_review_schema.dart';
import 'manuscript_reference.dart';
import 'store.dart';

/// Soft warning threshold before the 64 MiB ZIP exchange limit.
const int authorReviewExchangeWarnBytes = 56 * 1024 * 1024;

/// Hard ZIP exchange snapshot limit (matches `editor_project_exchange.dart`).
const int authorReviewExchangeHardLimitBytes = 64 * 1024 * 1024;

/// Canonical author decision state per proposal.
///
/// Note: conflicts do NOT overwrite effective state (Astra C1); they are
/// recorded as append-only `conflict_blocked` events and surfaced via
/// `lastConflictEventId` / `lastConflictCode`.
enum AuthorProposalState {
  pending('pending', '未判断'),
  appliedUnconfirmed('applied_unconfirmed', '適用済み・未確定'),
  undoneUnconfirmed('undone_unconfirmed', '取消済み・未確定'),
  rejectedUnconfirmed('rejected_unconfirmed', '不採用・未確定'),
  appliedConfirmed('applied_confirmed', '適用済み・確定'),
  rejectedConfirmed('rejected_confirmed', '不採用・確定');

  const AuthorProposalState(this.wireName, this.labelJa);
  final String wireName;
  final String labelJa;

  static AuthorProposalState fromWire(String wire) => values.firstWhere(
    (e) => e.wireName == wire,
    orElse: () => throw AuthorReviewException(
      'HISTORY_INCONSISTENT',
      '不明な作者判断状態です: $wire',
    ),
  );
}

class AuthorReviewException implements Exception {
  const AuthorReviewException(this.code, this.message, {this.details});
  final String code;
  final String message;
  final Map<String, Object?>? details;

  @override
  String toString() => '[$code] $message';
}

/// Live snapshot of an open GUI editor surface for pre-apply conflict checks.
class GuiDocumentSnapshot {
  const GuiDocumentSnapshot({
    required this.documentId,
    required this.isOpen,
    required this.composing,
    required this.saving,
    required this.dirty,
    required this.failed,
    required this.hasRecoveredDraft,
    required this.baseRevision,
    required this.body,
    required this.bodyIsNull,
    required this.references,
  });

  final String documentId;
  final bool isOpen;
  final bool composing;
  final bool saving;
  final bool dirty;
  final bool failed;
  final bool hasRecoveredDraft;
  final int baseRevision;
  final String body;
  final bool bodyIsNull;
  final List<ManuscriptReference> references;
}

class AuthorProposalEventRecord {
  const AuthorProposalEventRecord({
    required this.id,
    required this.seq,
    required this.batchId,
    required this.requestId,
    required this.payloadSha256,
    required this.occurredAt,
    required this.operation,
    required this.changeSetId,
    required this.proposalId,
    required this.proposalVersion,
    required this.targetDocumentId,
    required this.selectedHunksJson,
    required this.beforeRevision,
    required this.afterRevision,
    required this.beforeBodySha256,
    required this.beforeBodyIsNull,
    required this.afterBodySha256,
    required this.afterBodyIsNull,
    required this.beforeReferencesJson,
    required this.afterReferencesJson,
    required this.beforeNodeStateJson,
    required this.afterNodeStateJson,
    required this.targetEventId,
    required this.outcome,
    required this.conflictCode,
    required this.reason,
    required this.detailJson,
  });

  final String id;
  final int seq;
  final String? batchId;
  final String requestId;
  final String payloadSha256;
  final String occurredAt;
  final String operation;
  final String changeSetId;
  final String proposalId;
  final int proposalVersion;
  final String? targetDocumentId;
  final String? selectedHunksJson;
  final int? beforeRevision;
  final int? afterRevision;
  final String? beforeBodySha256;
  final bool beforeBodyIsNull;
  final String? afterBodySha256;
  final bool afterBodyIsNull;
  final String? beforeReferencesJson;
  final String? afterReferencesJson;
  final String? beforeNodeStateJson;
  final String? afterNodeStateJson;
  final String? targetEventId;
  final String outcome;
  final String? conflictCode;
  final String? reason;
  final String? detailJson;
}

class AuthorProposalStateSummary {
  const AuthorProposalStateSummary({
    required this.proposalId,
    required this.changeSetId,
    required this.state,
    required this.lastEffectiveEventId,
    required this.lastAppliedEventId,
    required this.lastConflictEventId,
    required this.lastConflictCode,
    required this.createdDocumentId,
    required this.selectedHunksJson,
    required this.updatedAt,
    required this.hasActiveConflict,
  });

  final String proposalId;
  final String changeSetId;
  final AuthorProposalState state;
  final String? lastEffectiveEventId;
  final String? lastAppliedEventId;
  final String? lastConflictEventId;
  final String? lastConflictCode;
  final String? createdDocumentId;
  final String? selectedHunksJson;
  final String? updatedAt;
  final bool hasActiveConflict;
}

class ReviewNotice {
  const ReviewNotice(this.code, this.messageJa, [this.params = const {}]);
  final String code;
  final String messageJa;
  final Map<String, Object?> params;
}

class AuthorChangeSetListItem {
  const AuthorChangeSetListItem({
    required this.changeSetId,
    required this.workId,
    required this.workName,
    required this.summary,
    required this.agentName,
    required this.status,
    required this.submittedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.totalProposalCount,
    required this.editProposalCount,
    required this.createProposalCount,
    required this.submittedDigestValid,
    required this.authorSummaryLabel,
    required this.hasConflict,
    required this.lastAuthorActionAt,
    this.confirmedProposalCount = 0,
    this.pendingProposalCount = 0,
  });

  final String changeSetId;
  final String workId;
  final String workName;
  final String summary;
  final String agentName;
  final String status;
  final String? submittedAt;
  final String createdAt;
  final String updatedAt;
  final int totalProposalCount;
  final int editProposalCount;
  final int createProposalCount;
  final bool submittedDigestValid;
  final String authorSummaryLabel;
  final bool hasConflict;
  final String? lastAuthorActionAt;
  final int confirmedProposalCount;
  final int pendingProposalCount;

  bool get isSubmitted => status == 'submitted';
}

class AuthorProposalDetail {
  const AuthorProposalDetail({
    required this.proposalId,
    required this.changeSetId,
    required this.workId,
    required this.kind,
    required this.targetDocumentId,
    required this.proposedDocumentId,
    required this.parentFolderId,
    required this.parentFolderName,
    required this.proposedPosition,
    required this.proposedTitle,
    required this.targetDocumentTitle,
    required this.currentVersion,
    required this.rationale,
    required this.baseCommittedRevision,
    required this.baseSourceKind,
    required this.baseBodySha256,
    required this.baseBodyIsNull,
    required this.baseOriginSeal,
    required this.baseEditorTicket,
    required this.proposedBodySha256,
    required this.authorState,
    required this.events,
  });

  final String proposalId;
  final String changeSetId;
  final String workId;
  final String kind;
  final String? targetDocumentId;
  final String? proposedDocumentId;
  final String? parentFolderId;
  final String? parentFolderName;
  final int? proposedPosition;
  final String? proposedTitle;
  final String? targetDocumentTitle;
  final int currentVersion;
  final String rationale;
  final int? baseCommittedRevision;
  final String? baseSourceKind;
  final String? baseBodySha256;
  final bool baseBodyIsNull;
  final String? baseOriginSeal;
  final int? baseEditorTicket;
  final String proposedBodySha256;
  final AuthorProposalStateSummary authorState;
  final List<AuthorProposalEventRecord> events;

  bool get isCreateDocument => kind == 'create_document';
  String get displayTitle =>
      isCreateDocument
      ? (proposedTitle ?? '新規文書')
      : (targetDocumentTitle ?? targetDocumentId ?? '文書');
}

class AuthorChangeSetDetail {
  const AuthorChangeSetDetail({
    required this.item,
    required this.proposals,
    required this.historyConsistent,
    this.historyError,
  });

  final AuthorChangeSetListItem item;
  final List<AuthorProposalDetail> proposals;
  final bool historyConsistent;
  final String? historyError;
}

class AuthorProposalPreview {
  const AuthorProposalPreview({
    required this.proposal,
    required this.baseBody,
    required this.proposedBody,
    required this.currentDbBody,
    required this.currentDbBodyIsNull,
    required this.currentDbRevision,
    required this.diff,
    required this.buildResult,
    required this.conflictMessages,
    required this.warningMessages,
    required this.dbBytes,
    required this.exchangeCapacityWarning,
    required this.projectTicketAdvanced,
    this.conflictNotices = const [],
    this.warningNotices = const [],
    this.exchangeCapacityNotice,
  });

  final AuthorProposalDetail proposal;
  final String baseBody;
  final String proposedBody;
  final String? currentDbBody;
  final bool currentDbBodyIsNull;
  final int? currentDbRevision;
  final AuthorDiffResult? diff;
  final PartialApplyBuildResult? buildResult;
  final List<String> conflictMessages;
  final List<String> warningMessages;
  final int dbBytes;
  final String? exchangeCapacityWarning;
  final bool projectTicketAdvanced;
  final List<ReviewNotice> conflictNotices;
  final List<ReviewNotice> warningNotices;
  final ReviewNotice? exchangeCapacityNotice;

  bool get hasConflicts => conflictMessages.isNotEmpty;
}

class AuthorActionResult {
  const AuthorActionResult({
    required this.eventId,
    required this.operation,
    required this.proposalId,
    required this.targetDocumentId,
    required this.state,
    required this.replayed,
    this.adoptedVersion,
    this.createdDocumentId,
    this.trashedDocumentId,
    this.restoredDocumentId,
  });

  final String eventId;
  final String operation;
  final String proposalId;
  final String? targetDocumentId;
  final AuthorProposalState state;
  final bool replayed;
  final ManuscriptVersion? adoptedVersion;
  final String? createdDocumentId;
  final String? trashedDocumentId;
  final String? restoredDocumentId;
}

/// Author-only service reachable exclusively from the Flutter GUI layer.
///
/// Strictly separated from Stage 22/23 AI CLI (`work_cli.dart`,
/// `work_cli_proposals.dart`, `AiProposalDraftingPort`).
class AuthorReviewService {
  AuthorReviewService(this.store);

  final Store store;

  Database get _db => store.db;
  bool get isEditorProject => store.project != null;

  int get currentSchemaVersion =>
      _db.select('PRAGMA user_version').single.values.single as int;

  bool get hasAiProposalSchema {
    final v = currentSchemaVersion;
    return isEditorProject
        ? (v == editorProjectProposalVersion ||
              v == editorProjectAuthorReviewVersion)
        : (v == legacyProposalSchemaVersion ||
              v == legacyAuthorReviewSchemaVersion);
  }

  bool get hasAuthorReviewSchema {
    final v = currentSchemaVersion;
    return isEditorProject
        ? v == editorProjectAuthorReviewVersion
        : v == legacyAuthorReviewSchemaVersion;
  }

  int get currentDbBytes {
    final pageCount =
        _db.select('PRAGMA page_count').single.values.single as int;
    final pageSize = _db.select('PRAGMA page_size').single.values.single as int;
    return pageCount * pageSize;
  }

  ReviewNotice? capacityNoticeForBytes(int estimatedBytes) {
    final mib = (estimatedBytes / (1024 * 1024)).toStringAsFixed(1);
    if (estimatedBytes >= authorReviewExchangeHardLimitBytes) {
      return ReviewNotice(
        'capacity_exceed',
        'データベース容量（$mib MiB）が作品交換ZIP上限（64 MiB）に達するか超過する見込みです。操作自体は継続できますが、ZIP書き出しができなくなる可能性があります。',
        {'mib': mib},
      );
    }
    if (estimatedBytes >= authorReviewExchangeWarnBytes) {
      return ReviewNotice(
        'capacity_warn',
        'データベース容量（$mib MiB）が作品交換ZIP上限（64 MiB）に近づいています。',
        {'mib': mib},
      );
    }
    return null;
  }

  String? capacityWarningForBytes(int estimatedBytes) =>
      capacityNoticeForBytes(estimatedBytes)?.messageJa;

  /// Explicitly migrates legacy v4 -> v5 or editor_project v3 -> v4 in a
  /// single transaction without altering any Stage 23 `ai_*` tables or triggers.
  bool migrateAuthorReviewSchema({void Function()? onBeforeCommit}) {
    if (hasAuthorReviewSchema) return false;
    if (!hasAiProposalSchema) {
      throw AuthorReviewException(
        'AI_SCHEMA_NOT_PRESENT',
        'AI変更案テーブル（第23工程）が未導入のため、作者判断スキーマへ移行できません（現在 v$currentSchemaVersion）。',
      );
    }
    store.runAuthorTransaction(() {
      final v = currentSchemaVersion;
      final targetVer = isEditorProject
          ? editorProjectAuthorReviewVersion
          : legacyAuthorReviewSchemaVersion;
      if (v == targetVer) return;
      _db.execute(authorReviewSchema);
      if (isEditorProject) {
        _db.execute(authorReviewEditorTouchTriggers);
      }
      _db.execute('PRAGMA user_version=$targetVer');
      onBeforeCommit?.call();
    });
    return true;
  }

  /// Lists all AI change sets in the current store, strictly distinguishing
  /// `submitted` (eligible for author action) from `drafting` (in-progress).
  List<AuthorChangeSetListItem> listChangeSets({String? workId}) {
    if (!hasAiProposalSchema) return const [];
    final rows = workId == null
        ? _db.select(
            'SELECT * FROM ai_change_sets ORDER BY coalesce(submitted_at, updated_at) DESC, id DESC',
          )
        : _db.select(
            'SELECT * FROM ai_change_sets WHERE work_id=? ORDER BY coalesce(submitted_at, updated_at) DESC, id DESC',
            [workId],
          );

    final workNames = <String, String>{
      for (final r in _db.select('SELECT id, name FROM works'))
        r['id'] as String: r['name'] as String,
    };

    final items = <AuthorChangeSetListItem>[];
    for (final cs in rows) {
      final csId = cs['id'] as String;
      final proposals = _db.select(
        'SELECT * FROM ai_proposals WHERE change_set_id=? ORDER BY created_at, id',
        [csId],
      );
      var editCount = 0;
      var createCount = 0;
      for (final p in proposals) {
        if (p['kind'] == 'create_document') {
          createCount++;
        } else {
          editCount++;
        }
      }

      final digestValid = cs['status'] == 'submitted'
          ? _verifySubmittedDigestInTx(cs, proposals)
          : false;

      var hasConflict = !digestValid && cs['status'] == 'submitted';
      String? lastActionAt;
      final stateCounts = <AuthorProposalState, int>{};

      for (final p in proposals) {
        final pid = p['id'] as String;
        final stateSummary = _loadReconstructedStateReadOnly(csId, pid);
        stateCounts[stateSummary.state] =
            (stateCounts[stateSummary.state] ?? 0) + 1;
        if (stateSummary.hasActiveConflict) hasConflict = true;
        if (stateSummary.updatedAt != null &&
            (lastActionAt == null ||
                stateSummary.updatedAt!.compareTo(lastActionAt) > 0)) {
          lastActionAt = stateSummary.updatedAt;
        }
      }

      final summaryLabel = _summarizeChangeSetAuthorState(
        status: cs['status'] as String,
        digestValid: digestValid,
        total: proposals.length,
        counts: stateCounts,
        hasConflict: hasConflict,
      );

      final confirmedCount =
          (stateCounts[AuthorProposalState.appliedConfirmed] ?? 0) +
          (stateCounts[AuthorProposalState.rejectedConfirmed] ?? 0);
      final pendingCount = stateCounts[AuthorProposalState.pending] ?? 0;

      items.add(
        AuthorChangeSetListItem(
          changeSetId: csId,
          workId: cs['work_id'] as String,
          workName: workNames[cs['work_id']] ?? (cs['work_id'] as String),
          summary: cs['summary'] as String,
          agentName: cs['agent_name'] as String,
          status: cs['status'] as String,
          submittedAt: cs['submitted_at'] as String?,
          createdAt: cs['created_at'] as String,
          updatedAt: cs['updated_at'] as String,
          totalProposalCount: proposals.length,
          editProposalCount: editCount,
          createProposalCount: createCount,
          submittedDigestValid: digestValid,
          authorSummaryLabel: summaryLabel,
          hasConflict: hasConflict,
          lastAuthorActionAt: lastActionAt,
          confirmedProposalCount: confirmedCount,
          pendingProposalCount: pendingCount,
        ),
      );
    }
    return items;
  }

  AuthorChangeSetDetail inspectChangeSet(String changeSetId) {
    if (!hasAiProposalSchema) {
      throw const AuthorReviewException(
        'AI_SCHEMA_NOT_PRESENT',
        'AI変更案スキーマが存在しません。',
      );
    }
    final list = listChangeSets();
    final item = list.where((e) => e.changeSetId == changeSetId).firstOrNull;
    if (item == null) {
      throw AuthorReviewException(
        'NOT_FOUND',
        '変更セットが見つかりません: $changeSetId',
      );
    }
    final proposals = _db.select(
      'SELECT *, char(1)||proposed_title AS preserved_proposed_title FROM ai_proposals WHERE change_set_id=? ORDER BY created_at, id',
      [changeSetId],
    );

    final details = <AuthorProposalDetail>[];
    var consistent = true;
    String? historyError;

    for (final p in proposals) {
      final pid = p['id'] as String;
      final curVer = p['current_version'] as int;
      final ver = _db
          .select(
            'SELECT *, char(1)||proposed_title AS preserved_proposed_title FROM ai_proposal_versions WHERE proposal_id=? AND version=?',
            [pid, curVer],
          )
          .single;
      final targetDocId = p['target_document_id'] as String?;
      final parentFolderId = p['parent_folder_id'] as String?;
      final targetNode = targetDocId == null
          ? null
          : _db.select(
              'SELECT char(1)||name AS preserved_name FROM nodes WHERE id=?',
              [targetDocId],
            ).firstOrNull;
      final parentNode = parentFolderId == null
          ? null
          : _db.select(
              'SELECT char(1)||name AS preserved_name FROM nodes WHERE id=?',
              [parentFolderId],
            ).firstOrNull;

      late AuthorProposalStateSummary stateSummary;
      List<AuthorProposalEventRecord> events = const [];
      try {
        events = _loadEventsForProposal(pid);
        stateSummary = _verifyAndReconstructState(changeSetId, pid, events);
      } on AuthorReviewException catch (e) {
        consistent = false;
        historyError = e.message;
        stateSummary = AuthorProposalStateSummary(
          proposalId: pid,
          changeSetId: changeSetId,
          state: AuthorProposalState.pending,
          lastEffectiveEventId: null,
          lastAppliedEventId: null,
          lastConflictEventId: null,
          lastConflictCode: e.code,
          createdDocumentId: null,
          selectedHunksJson: null,
          updatedAt: null,
          hasActiveConflict: true,
        );
      }

      details.add(
        AuthorProposalDetail(
          proposalId: pid,
          changeSetId: changeSetId,
          workId: p['work_id'] as String,
          kind: p['kind'] as String,
          targetDocumentId: targetDocId,
          proposedDocumentId: p['proposed_document_id'] as String?,
          parentFolderId: parentFolderId,
          parentFolderName: (parentNode?['preserved_name'] as String?)
              ?.substring(1),
          proposedPosition: p['proposed_position'] as int?,
          proposedTitle:
              (ver['preserved_proposed_title'] as String?)?.substring(1) ??
              (p['preserved_proposed_title'] as String?)?.substring(1),
          targetDocumentTitle: (targetNode?['preserved_name'] as String?)
              ?.substring(1),
          currentVersion: curVer,
          rationale: ver['rationale'] as String,
          baseCommittedRevision: ver['base_committed_revision'] as int?,
          baseSourceKind: ver['base_source_kind'] as String?,
          baseBodySha256: ver['base_body_sha256'] as String?,
          baseBodyIsNull: (ver['base_body_is_null'] as int? ?? 0) != 0,
          baseOriginSeal: ver['base_origin_seal'] as String?,
          baseEditorTicket: ver['base_editor_ticket'] as int?,
          proposedBodySha256: ver['proposed_body_sha256'] as String,
          authorState: stateSummary,
          events: events,
        ),
      );
    }

    return AuthorChangeSetDetail(
      item: item,
      proposals: List.unmodifiable(details),
      historyConsistent: consistent,
      historyError: historyError,
    );
  }

  /// Computes diff, partial-apply build, reference/notation impact, and
  /// pre-flight conflict checks outside any SQLite write lock.
  AuthorProposalPreview previewProposal(
    String proposalId, {
    Set<String>? selectedHunkIds,
    GuiDocumentSnapshot? guiSnapshot,
  }) {
    final pRow = _db
        .select('SELECT * FROM ai_proposals WHERE id=?', [proposalId])
        .firstOrNull;
    if (pRow == null) {
      throw AuthorReviewException('NOT_FOUND', '提案が見つかりません: $proposalId');
    }
    final csId = pRow['change_set_id'] as String;
    final csDetail = inspectChangeSet(csId);
    final proposal = csDetail.proposals.firstWhere(
      (e) => e.proposalId == proposalId,
    );

    final conflictNotices = <ReviewNotice>[];
    final warningNotices = <ReviewNotice>[];
    void addConflict(
      String code,
      String messageJa, [
      Map<String, Object?> params = const {},
    ]) => conflictNotices.add(ReviewNotice(code, messageJa, params));
    void addWarning(
      String code,
      String messageJa, [
      Map<String, Object?> params = const {},
    ]) => warningNotices.add(ReviewNotice(code, messageJa, params));

    if (!csDetail.item.isSubmitted) {
      addConflict('drafting', 'この変更セットは作業中（drafting）のため適用できません。');
    }
    if (csDetail.item.isSubmitted && !csDetail.item.submittedDigestValid) {
      addConflict('digest_invalid', '提出済み変更セットのダイジェストまたは本文blobが改ざん・破損しています。');
    }
    if (!csDetail.historyConsistent) {
      addConflict(
        'history_inconsistent',
        '作者判断履歴に不整合が検出されました: ${csDetail.historyError}',
        {
          'detail': csDetail.historyError ?? '',
          'childNotice': _classifyPreviewNotice(csDetail.historyError ?? ''),
        },
      );
    }

    final proposedBody = _loadAiBlob(proposal.proposedBodySha256);
    if (sha256OfUtf8(proposedBody) != proposal.proposedBodySha256) {
      addConflict('proposed_blob_mismatch', '提案本文blobのSHA-256が一致しません。');
    }

    final baseBody = proposal.baseBodySha256 == null
        ? ''
        : _loadAiBlob(proposal.baseBodySha256!);
    if (proposal.baseBodySha256 != null &&
        sha256OfUtf8(baseBody) != proposal.baseBodySha256) {
      addConflict('base_blob_mismatch', '基準本文blobのSHA-256が一致しません。');
    }

    String? currentDbBody;
    var currentDbBodyIsNull = false;
    int? currentDbRevision;
    List<ManuscriptReference> currentRefs = const [];
    var ticketAdvanced = false;

    if (isEditorProject && proposal.baseEditorTicket != null) {
      final liveTicket = _currentEditorTicket();
      if (liveTicket != null && liveTicket != proposal.baseEditorTicket) {
        ticketAdvanced = true;
        addWarning(
          'ticket_advanced',
          '変更セット提出後にプロジェクト世代が更新されています（基準 ticket=${proposal.baseEditorTicket} / 現在 ticket=$liveTicket）。対象文書自体の一致を必ず確認してください。',
          {'baseTicket': proposal.baseEditorTicket, 'liveTicket': liveTicket},
        );
      }
    }

    if (proposal.isCreateDocument) {
      final workErr = _workVisibilityError(proposal.workId);
      if (workErr != null) {
        conflictNotices.add(_classifyPreviewNotice(workErr));
      } else if (proposal.parentFolderId != null) {
        final parentErr = _nodeVisibilityError(
          workId: proposal.workId,
          nodeId: proposal.parentFolderId!,
          expectedKind: 'folder',
        );
        if (parentErr != null) {
          addConflict(
            'parent_folder_invalid',
            '配置先フォルダが無効です: $parentErr',
            {'childNotice': _classifyPreviewNotice(parentErr)},
          );
        }
      }
      if (proposal.proposedPosition != null &&
          proposal.authorState.createdDocumentId == null) {
        final posErr = _proposedPositionError(
          workId: proposal.workId,
          parentFolderId: proposal.parentFolderId,
          proposedPosition: proposal.proposedPosition!,
        );
        if (posErr != null) {
          conflictNotices.add(_classifyPreviewNotice(posErr));
        }
      }
      if (proposal.authorState.createdDocumentId != null) {
        if (proposal.authorState.state ==
                AuthorProposalState.undoneUnconfirmed ||
            proposal.authorState.state ==
                AuthorProposalState.rejectedUnconfirmed) {
          final reuseErr = _reusableCreatedDocumentError(
            docId: proposal.authorState.createdDocumentId!,
            expectedWorkId: proposal.workId,
            expectedParentId: proposal.parentFolderId,
            expectedTitle: proposal.proposedTitle ?? '新規文書',
            expectedBodySha256: proposal.proposedBodySha256,
          );
          if (reuseErr != null) {
            conflictNotices.add(_classifyPreviewNotice(reuseErr));
          }
        } else {
          final existing = _db.select('SELECT deleted FROM nodes WHERE id=?', [
            proposal.authorState.createdDocumentId,
          ]).firstOrNull;
          if (existing != null && existing['deleted'] == 0) {
            addWarning('create_already_registered', 'この新規文書作成案はすでに正式登録されています。');
          }
        }
      }
      final dbBytes = currentDbBytes;
      final capNotice = capacityNoticeForBytes(
        dbBytes + utf8.encode(proposedBody).length * 2,
      );
      return AuthorProposalPreview(
        proposal: proposal,
        baseBody: '',
        proposedBody: proposedBody,
        currentDbBody: null,
        currentDbBodyIsNull: false,
        currentDbRevision: null,
        diff: null,
        buildResult: null,
        conflictMessages: List.unmodifiable(
          conflictNotices.map((n) => n.messageJa),
        ),
        warningMessages: List.unmodifiable(
          warningNotices.map((n) => n.messageJa),
        ),
        conflictNotices: List.unmodifiable(conflictNotices),
        warningNotices: List.unmodifiable(warningNotices),
        dbBytes: dbBytes,
        exchangeCapacityWarning: capNotice?.messageJa,
        exchangeCapacityNotice: capNotice,
        projectTicketAdvanced: ticketAdvanced,
      );
    }

    // Existing document edit proposal
    final docId = proposal.targetDocumentId!;
    if (proposal.baseSourceKind == 'draft') {
      addConflict(
        'draft_base_blocked',
        '下書き基準の提案は自動適用できません。作者が原稿を確定してから再提案してください。',
      );
    }
    final visErr = _nodeVisibilityError(
      workId: proposal.workId,
      nodeId: docId,
      expectedKind: 'document',
    );
    if (visErr != null) {
      conflictNotices.add(_classifyPreviewNotice(visErr));
    } else {
      final docRow = store.document(docId);
      currentDbRevision = docRow['rev'] as int;
      final rawBody = docRow['body'] as String?;
      currentDbBodyIsNull = rawBody == null;
      currentDbBody = rawBody ?? '';
      currentRefs = store.references.revision(docId, currentDbRevision);

      final draftCount =
          _db.select('SELECT COUNT(*) AS c FROM drafts WHERE doc=?', [
                docId,
              ]).single['c']
              as int;
      if (draftCount > 0) {
        addConflict(
          'db_draft_exists',
          '対象文書に未確定の下書き（$draftCount件）がDBに存在します。保存または下書き解消後に実行してください。',
          {'count': draftCount},
        );
      }

      if (proposal.authorState.state == AuthorProposalState.pending ||
          proposal.authorState.state == AuthorProposalState.undoneUnconfirmed ||
          proposal.authorState.state ==
              AuthorProposalState.rejectedUnconfirmed) {
        if (proposal.baseBodyIsNull != currentDbBodyIsNull) {
          addConflict('null_mismatch', '対象文書の本文NULL状態が提案基準と一致しません。');
        } else if (proposal.baseBodySha256 != null &&
            sha256OfUtf8(currentDbBody) != proposal.baseBodySha256) {
          addConflict(
            'body_changed',
            '対象文書の現在本文が提案基準から変更されています（自動上書きは行いません）。',
          );
        }
        if (proposal.baseCommittedRevision != null &&
            proposal.authorState.state == AuthorProposalState.pending &&
            currentDbRevision != proposal.baseCommittedRevision) {
          addConflict(
            'revision_mismatch',
            '対象文書の現在リビジョン（rev $currentDbRevision）が提案基準（rev ${proposal.baseCommittedRevision}）と異なります。',
            {
              'currentRev': currentDbRevision,
              'baseRev': proposal.baseCommittedRevision,
            },
          );
        }
      }
    }

    if (guiSnapshot != null && guiSnapshot.isOpen) {
      for (final err in _checkGuiSnapshotConflicts(
        guiSnapshot,
        currentDbRevision: currentDbRevision,
        currentDbBody: currentDbBody,
        currentDbBodyIsNull: currentDbBodyIsNull,
      )) {
        conflictNotices.add(_classifyPreviewNotice(err));
      }
    }

    final diff = computeAuthorDiff(baseBody, proposedBody);
    if (!diff.partialApplySupported && diff.partialApplyBlockedReason != null) {
      warningNotices.add(_classifyPreviewNotice(diff.partialApplyBlockedReason!));
    }

    PartialApplyBuildResult? buildResult;
    if (diff.hasChanges) {
      final ids =
          selectedHunkIds ?? {for (final h in diff.hunks) h.hunkId};
      if (ids.isNotEmpty) {
        try {
          buildResult = buildPartialApplyResult(
            diff: diff,
            selectedHunkIds: ids,
            baseReferences: currentRefs,
          );
          if (buildResult.warningReferenceCount > 0) {
            addWarning(
              'ref_warnings',
              'リンク・アンカー ${buildResult.warningReferenceCount} 件が「要確認」または「範囲消失」になります（自動再接続は行いません）。',
              {'count': buildResult.warningReferenceCount},
            );
          }
          if (buildResult.notationImpact.hasWarnings) {
            addWarning(
              'notation_impact',
              'ルビ・傍点記法への影響が検出されました（構文警告 ${buildResult.notationImpact.afterInvalidCount} 件、有効記法消失 ${buildResult.notationImpact.lostValidNotationCount} 件）。',
              {
                'invalidCount': buildResult.notationImpact.afterInvalidCount,
                'lostCount': buildResult.notationImpact.lostValidNotationCount,
              },
            );
          }
        } on PartialApplyException catch (e) {
          if (e.code == 'PARTIAL_APPLY_UNSUPPORTED') {
            final classified = _classifyPreviewNotice(e.message);
            conflictNotices.add(
              classified.code == 'raw'
                  ? ReviewNotice(e.code, e.message)
                  : classified,
            );
          } else if (e.code == 'UNKNOWN_HUNK_ID') {
            conflictNotices.add(
              ReviewNotice(e.code, e.message, {
                'hunkId': e.message.replaceFirst('不明な変更箇所IDが指定されました: ', ''),
              }),
            );
          } else {
            conflictNotices.add(ReviewNotice(e.code, e.message));
          }
        }
      }
    }

    final dbBytes = currentDbBytes;
    final estimatedDelta = utf8.encode(proposedBody).length * 2 + 16384;
    final capNotice = capacityNoticeForBytes(dbBytes + estimatedDelta);
    return AuthorProposalPreview(
      proposal: proposal,
      baseBody: baseBody,
      proposedBody: proposedBody,
      currentDbBody: currentDbBody,
      currentDbBodyIsNull: currentDbBodyIsNull,
      currentDbRevision: currentDbRevision,
      diff: diff,
      buildResult: buildResult,
      conflictMessages: List.unmodifiable(
        conflictNotices.map((n) => n.messageJa),
      ),
      warningMessages: List.unmodifiable(
        warningNotices.map((n) => n.messageJa),
      ),
      conflictNotices: List.unmodifiable(conflictNotices),
      warningNotices: List.unmodifiable(warningNotices),
      dbBytes: dbBytes,
      exchangeCapacityWarning: capNotice?.messageJa,
      exchangeCapacityNotice: capNotice,
      projectTicketAdvanced: ticketAdvanced,
    );
  }

  /// Applies a single proposal (full edit, partial edit, or create_document)
  /// atomically inside one SQLite `BEGIN IMMEDIATE` transaction.
  AuthorActionResult applyProposal({
    required String proposalId,
    required String requestId,
    String? expectedEffectiveEventId,
    Set<String>? selectedHunkIds,
    Map<String, GuiDocumentSnapshot> guiSnapshots = const {},
    String? reason,
    void Function()? onBeforeCommit,
  }) {
    final results = applyChangeSetBatch(
      proposalIds: [proposalId],
      requestIdPrefix: requestId,
      expectedEffectiveEventIds: {proposalId: expectedEffectiveEventId},
      selectedHunkIdsByProposal: {
        if (selectedHunkIds != null) proposalId: selectedHunkIds,
      },
      guiSnapshots: guiSnapshots,
      reason: reason,
      onBeforeCommit: onBeforeCommit,
    );
    return results.single;
  }

  /// Atomically applies one or more proposals within the same SQLite store.
  ///
  /// Enforces Astra C3:
  /// - Rejects duplicate target documents before any write occurs.
  /// - Validates ALL proposals, submitted digests, history consistency, live
  ///   documents, drafts, references, and GUI snapshots BEFORE the first write.
  /// - Writes all revisions, author blobs, append-only events, and states in
  ///   one `BEGIN IMMEDIATE` transaction; any error rolls back everything.
  List<AuthorActionResult> applyChangeSetBatch({
    required List<String> proposalIds,
    required String requestIdPrefix,
    Map<String, String?> expectedEffectiveEventIds = const {},
    Map<String, Set<String>> selectedHunkIdsByProposal = const {},
    Map<String, GuiDocumentSnapshot> guiSnapshots = const {},
    String? reason,
    void Function()? onBeforeCommit,
  }) {
    if (proposalIds.isEmpty) {
      throw const AuthorReviewException('INVALID_ARGS', '適用対象の提案が指定されていません。');
    }
    if (proposalIds.toSet().length != proposalIds.length) {
      throw const AuthorReviewException(
        'DUPLICATE_PROPOSAL_IN_BATCH',
        '同一の提案がバッチ内に重複しています。',
      );
    }
    _ensureAuthorSchemaMigrated();

    // Pre-compute heavy diffs outside the write lock (Astra Medium).
    final precomputed = <String, ({AuthorDiffResult diff, PartialApplyBuildResult build})>{};
    for (final pid in proposalIds) {
      final pRow = _db
          .select('SELECT * FROM ai_proposals WHERE id=?', [pid])
          .firstOrNull;
      if (pRow == null) {
        throw AuthorReviewException('NOT_FOUND', '提案が見つかりません: $pid');
      }
      if (pRow['kind'] == 'edit_document') {
        final curVer = pRow['current_version'] as int;
        final vRow = _db
            .select(
              'SELECT * FROM ai_proposal_versions WHERE proposal_id=? AND version=?',
              [pid, curVer],
            )
            .single;
        final baseBody = vRow['base_body_sha256'] == null
            ? ''
            : _loadAiBlob(vRow['base_body_sha256'] as String);
        final proposedBody = _loadAiBlob(
          vRow['proposed_body_sha256'] as String,
        );
        final docId = pRow['target_document_id'] as String;
        final docRow = _db.select('SELECT head FROM documents WHERE id=?', [
          docId,
        ]).firstOrNull;
        final refs = docRow == null
            ? const <ManuscriptReference>[]
            : store.references.revision(docId, docRow['head'] as int);
        final diff = computeAuthorDiff(baseBody, proposedBody);
        final sel =
            selectedHunkIdsByProposal[pid] ?? {for (final h in diff.hunks) h.hunkId};
        try {
          final build = buildPartialApplyResult(
            diff: diff,
            selectedHunkIds: sel,
            baseReferences: refs,
          );
          precomputed[pid] = (diff: diff, build: build);
        } on PartialApplyException catch (e) {
          throw AuthorReviewException(e.code, e.message);
        }
      }
    }

    final batchId = proposalIds.length > 1 ? newId() : null;

    return store.runAuthorTransaction(() {
      final results = <AuthorActionResult>[];
      final seenTargetDocs = <String>{};

      // Phase 1: Validate ALL items before any write (Astra C3).
      final validatedPlans = <_PreparedApplyPlan>[];
      for (var i = 0; i < proposalIds.length; i++) {
        final pid = proposalIds[i];
        final reqId = proposalIds.length == 1
            ? requestIdPrefix
            : '$requestIdPrefix:$i';
        final pRow = _db
            .select(
              'SELECT *, char(1)||proposed_title AS preserved_proposed_title FROM ai_proposals WHERE id=?',
              [pid],
            )
            .firstOrNull;
        if (pRow == null) {
          throw AuthorReviewException('NOT_FOUND', '提案が見つかりません: $pid');
        }
        final csId = pRow['change_set_id'] as String;
        final csRow = _db
            .select('SELECT * FROM ai_change_sets WHERE id=?', [csId])
            .single;
        final csProposals = _db.select(
          'SELECT *, char(1)||proposed_title AS preserved_proposed_title FROM ai_proposals WHERE change_set_id=? ORDER BY created_at, id',
          [csId],
        );

        if (csRow['status'] != 'submitted') {
          throw const AuthorReviewException(
            'NOT_SUBMITTED',
            '作業中（drafting）の変更セットは適用できません。',
          );
        }
        if (!_verifySubmittedDigestInTx(csRow, csProposals)) {
          throw const AuthorReviewException(
            'DIGEST_MISMATCH',
            '提出済み変更セットのダイジェストまたは本文blobが一致しません。',
          );
        }

        final curVer = pRow['current_version'] as int;
        final vRow = _db
            .select(
              'SELECT *, char(1)||proposed_title AS preserved_proposed_title FROM ai_proposal_versions WHERE proposal_id=? AND version=?',
              [pid, curVer],
            )
            .single;

        final payloadSha = _canonicalHash({
          'op': 'apply',
          'proposal_id': pid,
          'proposal_version': curVer,
          'selected_hunks': selectedHunkIdsByProposal[pid]?.toList()?..sort(),
          'reason': reason,
        });

        final replayed = _checkIdempotencyInTx(reqId, payloadSha);
        if (replayed != null) {
          results.add(replayed);
          continue;
        }

        final events = _loadEventsForProposal(pid);
        final stateSummary = _verifyAndReconstructState(csId, pid, events);

        if (expectedEffectiveEventIds.containsKey(pid) &&
            expectedEffectiveEventIds[pid] !=
                stateSummary.lastEffectiveEventId) {
          throw const AuthorReviewException(
            'STALE_EFFECTIVE_EVENT',
            '他の作者操作が先に実行されたため、この要求を中止しました。画面を更新してください。',
          );
        }

        if (stateSummary.state != AuthorProposalState.pending &&
            stateSummary.state != AuthorProposalState.undoneUnconfirmed &&
            stateSummary.state != AuthorProposalState.rejectedUnconfirmed) {
          throw AuthorReviewException(
            'INVALID_TRANSITION',
            '現在の状態（${stateSummary.state.labelJa}）からは適用できません。',
          );
        }

        if (isEditorProject) {
          final originSeal = vRow['base_origin_seal'] as String?;
          final liveSeal = _currentEditorOriginSeal();
          if (originSeal != null && liveSeal != null && originSeal != liveSeal) {
            throw const AuthorReviewException(
              'ORIGIN_SEAL_MISMATCH',
              'プロジェクトの由来識別子（origin_seal）が提案基準と一致しません。',
            );
          }
        }

        if (pRow['kind'] == 'create_document') {
          final proposedBody = _loadAiBlob(
            vRow['proposed_body_sha256'] as String,
          );
          final proposedSha = vRow['proposed_body_sha256'] as String;
          if (sha256OfUtf8(proposedBody) != proposedSha) {
            throw const AuthorReviewException(
              'DIGEST_MISMATCH',
              '新規文書提案の本文blobが破損しています。',
            );
          }
          final parentId = pRow['parent_folder_id'] as String?;
          final workId = pRow['work_id'] as String;
          final proposedPosition = pRow['proposed_position'] as int?;
          final workErr = _workVisibilityError(workId);
          if (workErr != null) {
            throw AuthorReviewException('DOCUMENT_MISSING', workErr);
          }
          if (parentId != null) {
            final parentErr = _nodeVisibilityError(
              workId: workId,
              nodeId: parentId,
              expectedKind: 'folder',
            );
            if (parentErr != null) {
              throw AuthorReviewException('PARENT_FOLDER_MISSING', parentErr);
            }
          }
          // If previously created and undone, reuse the same formal document ID (Astra H6)
          // ONLY after verifying the actual node's work, kind, current parent/ancestors,
          // title, untouched revision/SHA, and absence of drafts.
          final expectedTitle =
              (vRow['preserved_proposed_title'] as String?)?.substring(1) ??
              (pRow['preserved_proposed_title'] as String?)?.substring(1) ??
              '新規文書';
          final existingCreatedId = stateSummary.createdDocumentId;
          if (existingCreatedId != null) {
            final reuseErr = _reusableCreatedDocumentError(
              docId: existingCreatedId,
              expectedWorkId: workId,
              expectedParentId: parentId,
              expectedTitle: expectedTitle,
              expectedBodySha256: proposedSha,
            );
            if (reuseErr != null) {
              throw AuthorReviewException('CREATE_CONFLICT', reuseErr);
            }
          } else if (proposedPosition != null) {
            final posErr = _proposedPositionError(
              workId: workId,
              parentFolderId: parentId,
              proposedPosition: proposedPosition,
            );
            if (posErr != null) {
              throw AuthorReviewException('POSITION_OUT_OF_RANGE', posErr);
            }
          }
          validatedPlans.add(
            _PreparedApplyPlan(
              requestId: reqId,
              payloadSha: payloadSha,
              changeSetId: csId,
              proposalId: pid,
              proposalVersion: curVer,
              workId: workId,
              isCreateDocument: true,
              targetDocumentId: existingCreatedId,
              parentFolderId: parentId,
              proposedPosition: proposedPosition,
              proposedTitle: expectedTitle,
              resultBody: proposedBody,
              resultBodySha256: proposedSha,
              beforeRevision: null,
              beforeBody: null,
              beforeBodyIsNull: true,
              beforeRefSnapshot: null,
              transformedReferences: const [],
              transformedDecorationPayload: null,
              selectedHunksJson: null,
              operation: 'apply',
              reuseExistingCreatedId: existingCreatedId != null,
            ),
          );
        } else {
          final docId = pRow['target_document_id'] as String;
          if (!seenTargetDocs.add(docId)) {
            throw AuthorReviewException(
              'DUPLICATE_DOCUMENT_IN_BATCH',
              '同一文書（$docId）に対する複数の提案を一度に適用することはできません。1件ずつ適用してください。',
            );
          }
          if (vRow['base_source_kind'] == 'draft') {
            throw const AuthorReviewException(
              'DRAFT_BASE_UNSUPPORTED',
              '下書き基準の提案は自動適用できません。',
            );
          }
          final visErr = _nodeVisibilityError(
            workId: pRow['work_id'] as String,
            nodeId: docId,
            expectedKind: 'document',
          );
          if (visErr != null) {
            throw AuthorReviewException('DOCUMENT_MISSING', visErr);
          }

          final draftCount =
              _db.select('SELECT COUNT(*) AS c FROM drafts WHERE doc=?', [
                    docId,
                  ]).single['c']
                  as int;
          if (draftCount > 0) {
            throw const AuthorReviewException(
              'DRAFT_CONFLICT',
              '対象文書に未確定の下書きが存在するため適用を停止しました。',
            );
          }

          final docRow = store.document(docId);
          final liveRev = docRow['rev'] as int;
          final liveBodyRaw = docRow['body'] as String?;
          final liveBodyIsNull = liveBodyRaw == null;
          final liveBody = liveBodyRaw ?? '';
          final liveBodySha = sha256OfUtf8(liveBody);

          final baseIsNull = (vRow['base_body_is_null'] as int? ?? 0) != 0;
          final baseSha = vRow['base_body_sha256'] as String?;
          final baseRev = vRow['base_committed_revision'] as int?;

          if (baseIsNull != liveBodyIsNull) {
            throw const AuthorReviewException(
              'BODY_CONFLICT',
              '現在本文のNULL状態が提案基準と一致しません。',
            );
          }
          if (baseSha != null && liveBodySha != baseSha) {
            throw const AuthorReviewException(
              'BODY_CONFLICT',
              '現在本文が提案基準から変更されています（自動上書き禁止）。',
            );
          }
          if (stateSummary.state == AuthorProposalState.pending &&
              baseRev != null &&
              liveRev != baseRev) {
            throw AuthorReviewException(
              'BODY_CONFLICT',
              '現在リビジョン（rev $liveRev）が提案基準（rev $baseRev）と一致しません。',
            );
          }

          final guiSnap = guiSnapshots[docId];
          if (guiSnap != null && guiSnap.isOpen) {
            final guiErrors = _checkGuiSnapshotConflicts(
              guiSnap,
              currentDbRevision: liveRev,
              currentDbBody: liveBody,
              currentDbBodyIsNull: liveBodyIsNull,
            );
            if (guiErrors.isNotEmpty) {
              throw AuthorReviewException(
                guiSnap.composing ? 'IME_COMPOSING' : 'GUI_CONFLICT',
                guiErrors.first,
              );
            }
          }

          final pre = precomputed[pid]!;
          if (pre.diff.baseBodySha256 != liveBodySha) {
            throw const AuthorReviewException(
              'BODY_CONFLICT',
              'プレビュー後に本文が変更されました。差分を再確認してください。',
            );
          }

          // Re-verify reference transform against live references inside lock.
          final liveRefs = store.references.revision(docId, liveRev);
          final verifiedBuild = buildPartialApplyResult(
            diff: pre.diff,
            selectedHunkIds: {for (final h in pre.build.selectedHunks) h.hunkId},
            baseReferences: liveRefs,
          );

          final beforeRefSnap = _captureRevisionReferencesSnapshot(
            docId,
            liveRev,
          );
          final transformedDecoPayload = transformLegacyDecorationPayload(
            payload: beforeRefSnap.decorationPayload,
            selectedHunks: verifiedBuild.selectedHunks,
            resultBody: verifiedBuild.resultBody,
          );

          validatedPlans.add(
            _PreparedApplyPlan(
              requestId: reqId,
              payloadSha: payloadSha,
              changeSetId: csId,
              proposalId: pid,
              proposalVersion: curVer,
              workId: pRow['work_id'] as String,
              isCreateDocument: false,
              targetDocumentId: docId,
              parentFolderId: null,
              proposedPosition: null,
              proposedTitle: null,
              resultBody: verifiedBuild.resultBody,
              resultBodySha256: verifiedBuild.resultBodySha256,
              beforeRevision: liveRev,
              beforeBody: liveBody,
              beforeBodyIsNull: liveBodyIsNull,
              beforeRefSnapshot: beforeRefSnap,
              transformedReferences: verifiedBuild.transformedReferences,
              transformedDecorationPayload: transformedDecoPayload,
              selectedHunksJson: verifiedBuild.selectedHunksJson,
              operation: verifiedBuild.isFullApply ? 'apply' : 'partial_apply',
              reuseExistingCreatedId: false,
            ),
          );
        }
      }

      // Phase 2: Execute all writes inside this single transaction.
      for (final plan in validatedPlans) {
        final now = timestamp();
        final eventId = newId();
        final nextSeq = _nextEventSeqInTx();

        if (plan.isCreateDocument) {
          final String formalDocId;
          if (plan.reuseExistingCreatedId) {
            formalDocId = plan.targetDocumentId!;
            _db.execute('UPDATE nodes SET deleted=0 WHERE id=?', [formalDocId]);
          } else {
            formalDocId = store.insertNode(
              plan.workId,
              plan.parentFolderId,
              plan.proposedTitle!,
              false,
              body: plan.resultBody,
              created: now,
              position: plan.proposedPosition,
            );
          }
          final afterNode = _captureNodeStateJson(formalDocId);
          _storeAuthorBlobInTx(plan.resultBody, plan.resultBodySha256, now);

          _db.execute(
            '''
            INSERT INTO author_proposal_events(
              id, seq, batch_id, request_id, payload_sha256, occurred_at,
              operation, change_set_id, proposal_id, proposal_version,
              target_document_id, selected_hunks_json,
              before_revision, after_revision,
              before_body_sha256, before_body_is_null,
              after_body_sha256, after_body_is_null,
              before_references_json, after_references_json,
              before_node_state_json, after_node_state_json,
              target_event_id, outcome, conflict_code, reason, detail_json
            ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            ''',
            [
              eventId,
              nextSeq,
              batchId,
              plan.requestId,
              plan.payloadSha,
              now,
              'apply',
              plan.changeSetId,
              plan.proposalId,
              plan.proposalVersion,
              formalDocId,
              null,
              null,
              0,
              null,
              1,
              plan.resultBodySha256,
              0,
              null,
              null,
              null,
              afterNode,
              null,
              'success',
              null,
              reason,
              jsonEncode({'kind': 'create_document'}),
            ],
          );

          _upsertProposalStateInTx(
            proposalId: plan.proposalId,
            changeSetId: plan.changeSetId,
            state: AuthorProposalState.appliedUnconfirmed,
            lastEffectiveEventId: eventId,
            lastAppliedEventId: eventId,
            createdDocumentId: formalDocId,
            selectedHunksJson: null,
            updatedAt: now,
          );

          results.add(
            AuthorActionResult(
              eventId: eventId,
              operation: 'apply',
              proposalId: plan.proposalId,
              targetDocumentId: formalDocId,
              state: AuthorProposalState.appliedUnconfirmed,
              replayed: false,
              createdDocumentId: plan.reuseExistingCreatedId
                  ? null
                  : formalDocId,
              restoredDocumentId: plan.reuseExistingCreatedId
                  ? formalDocId
                  : null,
            ),
          );
        } else {
          final docId = plan.targetDocumentId!;
          final beforeRev = plan.beforeRevision!;
          final nextRev = beforeRev + 1;

          _db.execute('INSERT INTO revisions VALUES(?,?,?,?)', [
            docId,
            nextRev,
            plan.resultBody,
            now,
          ]);
          store.references.writeRevision(
            docId,
            nextRev,
            plan.transformedReferences,
          );
          // Carry forward transformed & validated legacy revision_decoration payload if present.
          final legacyDecoPayload = plan.transformedDecorationPayload;
          if (legacyDecoPayload != null) {
            _db.execute(
              'INSERT INTO revision_decoration(doc,rev,payload) VALUES(?,?,?)',
              [docId, nextRev, legacyDecoPayload],
            );
          }
          _db.execute('UPDATE documents SET head=? WHERE id=? AND head=?', [
            nextRev,
            docId,
            beforeRev,
          ]);
          if (_db.updatedRows != 1) {
            throw const AuthorReviewException(
              'BODY_CONFLICT',
              '正式リビジョンの更新中に競合が発生しました。',
            );
          }

          final beforeSha = sha256OfUtf8(plan.beforeBody!);
          _storeAuthorBlobInTx(plan.beforeBody!, beforeSha, now);
          _storeAuthorBlobInTx(plan.resultBody, plan.resultBodySha256, now);

          final afterRefSnap = _captureRevisionReferencesSnapshot(
            docId,
            nextRev,
          );

          _db.execute(
            '''
            INSERT INTO author_proposal_events(
              id, seq, batch_id, request_id, payload_sha256, occurred_at,
              operation, change_set_id, proposal_id, proposal_version,
              target_document_id, selected_hunks_json,
              before_revision, after_revision,
              before_body_sha256, before_body_is_null,
              after_body_sha256, after_body_is_null,
              before_references_json, after_references_json,
              before_node_state_json, after_node_state_json,
              target_event_id, outcome, conflict_code, reason, detail_json
            ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            ''',
            [
              eventId,
              nextSeq,
              batchId,
              plan.requestId,
              plan.payloadSha,
              now,
              plan.operation,
              plan.changeSetId,
              plan.proposalId,
              plan.proposalVersion,
              docId,
              plan.selectedHunksJson,
              beforeRev,
              nextRev,
              beforeSha,
              plan.beforeBodyIsNull ? 1 : 0,
              plan.resultBodySha256,
              0,
              plan.beforeRefSnapshot!.toCanonicalJson(),
              afterRefSnap.toCanonicalJson(),
              null,
              null,
              null,
              'success',
              null,
              reason,
              jsonEncode({'kind': 'edit_document'}),
            ],
          );

          _upsertProposalStateInTx(
            proposalId: plan.proposalId,
            changeSetId: plan.changeSetId,
            state: AuthorProposalState.appliedUnconfirmed,
            lastEffectiveEventId: eventId,
            lastAppliedEventId: eventId,
            createdDocumentId: null,
            selectedHunksJson: plan.selectedHunksJson,
            updatedAt: now,
          );

          results.add(
            AuthorActionResult(
              eventId: eventId,
              operation: plan.operation,
              proposalId: plan.proposalId,
              targetDocumentId: docId,
              state: AuthorProposalState.appliedUnconfirmed,
              replayed: false,
              adoptedVersion: (
                revision: nextRev,
                body: plan.resultBody,
                references: store.references.revision(docId, nextRev),
              ),
            ),
          );
        }
      }

      onBeforeCommit?.call();
      return results;
    });
  }

  /// Rejects a proposal while keeping the submitted AI proposal intact.
  AuthorActionResult rejectProposal({
    required String proposalId,
    required String requestId,
    String? expectedEffectiveEventId,
    String? reason,
  }) {
    _ensureAuthorSchemaMigrated();
    return store.runAuthorTransaction(() {
      final pRow = _db
          .select('SELECT * FROM ai_proposals WHERE id=?', [proposalId])
          .firstOrNull;
      if (pRow == null) {
        throw AuthorReviewException('NOT_FOUND', '提案が見つかりません: $proposalId');
      }
      final csId = pRow['change_set_id'] as String;
      final csRow = _db
          .select('SELECT * FROM ai_change_sets WHERE id=?', [csId])
          .single;
      if (csRow['status'] != 'submitted') {
        throw const AuthorReviewException(
          'NOT_SUBMITTED',
          '作業中（drafting）の変更セットは不採用にできません。',
        );
      }

      final curVer = pRow['current_version'] as int;
      final payloadSha = _canonicalHash({
        'op': 'reject',
        'proposal_id': proposalId,
        'proposal_version': curVer,
        'reason': reason,
      });
      final replayed = _checkIdempotencyInTx(requestId, payloadSha);
      if (replayed != null) return replayed;

      final events = _loadEventsForProposal(proposalId);
      final stateSummary = _verifyAndReconstructState(csId, proposalId, events);
      if (expectedEffectiveEventId != null &&
          expectedEffectiveEventId != stateSummary.lastEffectiveEventId) {
        throw const AuthorReviewException(
          'STALE_EFFECTIVE_EVENT',
          '直前の作者判断状態が更新されています。画面を更新してください。',
        );
      }
      // Strictly disallow Reject while applied (even after an Undo conflict, Astra C1).
      if (stateSummary.state != AuthorProposalState.pending &&
          stateSummary.state != AuthorProposalState.undoneUnconfirmed) {
        throw AuthorReviewException(
          'INVALID_TRANSITION',
          '現在の状態（${stateSummary.state.labelJa}）からは不採用にできません。適用済みの場合は先に取消（Undo）してください。',
        );
      }

      final now = timestamp();
      final eventId = newId();
      final nextSeq = _nextEventSeqInTx();
      _db.execute(
        '''
        INSERT INTO author_proposal_events(
          id, seq, batch_id, request_id, payload_sha256, occurred_at,
          operation, change_set_id, proposal_id, proposal_version,
          target_document_id, selected_hunks_json,
          before_revision, after_revision,
          before_body_sha256, before_body_is_null,
          after_body_sha256, after_body_is_null,
          before_references_json, after_references_json,
          before_node_state_json, after_node_state_json,
          target_event_id, outcome, conflict_code, reason, detail_json
        ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ''',
        [
          eventId,
          nextSeq,
          null,
          requestId,
          payloadSha,
          now,
          'reject',
          csId,
          proposalId,
          curVer,
          pRow['target_document_id'] ?? stateSummary.createdDocumentId,
          null,
          null,
          null,
          null,
          0,
          null,
          0,
          null,
          null,
          null,
          null,
          null,
          'success',
          null,
          reason,
          null,
        ],
      );

      _upsertProposalStateInTx(
        proposalId: proposalId,
        changeSetId: csId,
        state: AuthorProposalState.rejectedUnconfirmed,
        lastEffectiveEventId: eventId,
        lastAppliedEventId: stateSummary.lastAppliedEventId,
        createdDocumentId: stateSummary.createdDocumentId,
        selectedHunksJson: null,
        updatedAt: now,
      );

      return AuthorActionResult(
        eventId: eventId,
        operation: 'reject',
        proposalId: proposalId,
        targetDocumentId:
            (pRow['target_document_id'] as String?) ??
            stateSummary.createdDocumentId,
        state: AuthorProposalState.rejectedUnconfirmed,
        replayed: false,
      );
    });
  }

  /// Persistent author Undo: restores the exact pre-apply manuscript,
  /// references (all columns including `target_project`/`target_warning`), and
  /// legacy decoration payload as a new committed revision, or trashes a
  /// newly created document if untouched and unreferenced.
  AuthorActionResult undoProposal({
    required String proposalId,
    required String requestId,
    required String targetEventId,
    Map<String, GuiDocumentSnapshot> guiSnapshots = const {},
    String? reason,
    void Function()? onBeforeCommit,
  }) {
    _ensureAuthorSchemaMigrated();
    return store.runAuthorTransaction(() {
      final pRow = _db
          .select('SELECT * FROM ai_proposals WHERE id=?', [proposalId])
          .firstOrNull;
      if (pRow == null) {
        throw AuthorReviewException('NOT_FOUND', '提案が見つかりません: $proposalId');
      }
      final csId = pRow['change_set_id'] as String;
      final curVer = pRow['current_version'] as int;

      final payloadSha = _canonicalHash({
        'op': 'undo',
        'proposal_id': proposalId,
        'target_event_id': targetEventId,
        'reason': reason,
      });
      final replayed = _checkIdempotencyInTx(requestId, payloadSha);
      if (replayed != null) return replayed;

      final events = _loadEventsForProposal(proposalId);
      final stateSummary = _verifyAndReconstructState(csId, proposalId, events);
      if (stateSummary.state != AuthorProposalState.appliedUnconfirmed) {
        throw AuthorReviewException(
          'INVALID_TRANSITION',
          '現在の状態（${stateSummary.state.labelJa}）では取消（Undo）できません。確定済みの場合は先に確定を取り消してください。',
        );
      }
      if (stateSummary.lastAppliedEventId != targetEventId) {
        throw const AuthorReviewException(
          'STALE_EFFECTIVE_EVENT',
          '取消対象の適用イベントが最新の有効適用と一致しません。',
        );
      }

      final appliedEvent = events.firstWhere((e) => e.id == targetEventId);
      final now = timestamp();
      final eventId = newId();
      final nextSeq = _nextEventSeqInTx();

      if (pRow['kind'] == 'create_document') {
        final docId = appliedEvent.targetDocumentId!;
        final visErr = _nodeVisibilityError(
          workId: pRow['work_id'] as String,
          nodeId: docId,
          expectedKind: 'document',
        );
        if (visErr != null) {
          throw AuthorReviewException('UNDO_NODE_CONFLICT', visErr);
        }
        final nodeRow = _db.select(
          'SELECT *, char(1)||name AS preserved_name FROM nodes WHERE id=?',
          [docId],
        ).single;
        final actualNodeName = (nodeRow['preserved_name'] as String).substring(1);
        // Verify node name/parent unchanged, head==0, body untouched, no drafts, no backlinks (Astra H6).
        if (appliedEvent.afterNodeStateJson != null) {
          final expectedNode =
              jsonDecode(appliedEvent.afterNodeStateJson!)
                  as Map<String, Object?>;
          if (actualNodeName != expectedNode['name'] ||
              nodeRow['parent'] != expectedNode['parent']) {
            throw const AuthorReviewException(
              'UNDO_NODE_CONFLICT',
              '適用後に新規文書のタイトルまたは配置先フォルダが変更されているため、安全のため取消を停止しました。',
            );
          }
        }
        final docRow = store.document(docId);
        final liveRev = docRow['rev'] as int;
        final liveBody = (docRow['body'] as String?) ?? '';
        if (liveRev != 0 ||
            sha256OfUtf8(liveBody) != appliedEvent.afterBodySha256) {
          throw const AuthorReviewException(
            'UNDO_BODY_CONFLICT',
            '適用後に新規文書の本文が編集されているため、安全のため取消を停止しました。',
          );
        }
        final draftCount =
            _db.select('SELECT COUNT(*) AS c FROM drafts WHERE doc=?', [
                  docId,
                ]).single['c']
                as int;
        if (draftCount > 0) {
          throw const AuthorReviewException(
            'DRAFT_CONFLICT',
            '新規文書に未確定の下書きがあるため取消を停止しました。',
          );
        }
        final guiSnap = guiSnapshots[docId];
        if (guiSnap != null && guiSnap.isOpen) {
          final guiErrors = _checkGuiSnapshotConflicts(
            guiSnap,
            currentDbRevision: liveRev,
            currentDbBody: liveBody,
            currentDbBodyIsNull: docRow['body'] == null,
          );
          if (guiErrors.isNotEmpty) {
            throw AuthorReviewException(
              guiSnap.composing ? 'IME_COMPOSING' : 'GUI_CONFLICT',
              guiErrors.first,
            );
          }
        }
        // Check backlinks in current store and registered projectScope (both committed and draft).
        if (store.backlinkCountTo(docId) > 0) {
          throw const AuthorReviewException(
            'BACKLINK_CONFLICT',
            '他の文書からこの新規文書への内部リンクが存在するため、取消を停止しました。',
          );
        }
        final selfRefs =
            _db.select(
                  'SELECT COUNT(*) AS c FROM revision_reference WHERE doc=?',
                  [docId],
                ).single['c']
                as int;
        if (selfRefs > 0) {
          throw const AuthorReviewException(
            'UNDO_BODY_CONFLICT',
            '新規文書内にアンカーまたは内部リンクが追加されているため取消を停止しました。',
          );
        }
        final draftBacklinks =
            _db.select(
                  'SELECT COUNT(*) AS c FROM draft_reference WHERE target_doc=?',
                  [docId],
                ).single['c']
                as int;
        if (draftBacklinks > 0) {
          throw const AuthorReviewException(
            'BACKLINK_CONFLICT',
            '他文書の下書きからこの新規文書への参照が存在するため、取消を停止しました。',
          );
        }
        if (store.project != null && store.projectScope != null) {
          for (final other in store.projectScope!.stores) {
            if (identical(other, store)) continue;
            final crossDraftLinks =
                other.db.select(
                      'SELECT COUNT(*) AS c FROM draft_reference WHERE target_doc=? AND target_project=?',
                      [docId, store.project],
                    ).single['c']
                    as int;
            if (crossDraftLinks > 0) {
              throw const AuthorReviewException(
                'BACKLINK_CONFLICT',
                '他プロジェクトの下書きからこの新規文書への参照が存在するため、取消を停止しました。',
              );
            }
          }
        }

        final beforeNode = _captureNodeStateJson(docId);
        _db.execute('UPDATE nodes SET deleted=1 WHERE id=?', [docId]);
        final afterNode = _captureNodeStateJson(docId);

        _db.execute(
          '''
          INSERT INTO author_proposal_events(
            id, seq, batch_id, request_id, payload_sha256, occurred_at,
            operation, change_set_id, proposal_id, proposal_version,
            target_document_id, selected_hunks_json,
            before_revision, after_revision,
            before_body_sha256, before_body_is_null,
            after_body_sha256, after_body_is_null,
            before_references_json, after_references_json,
            before_node_state_json, after_node_state_json,
            target_event_id, outcome, conflict_code, reason, detail_json
          ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
          ''',
          [
            eventId,
            nextSeq,
            null,
            requestId,
            payloadSha,
            now,
            'undo',
            csId,
            proposalId,
            curVer,
            docId,
            null,
            0,
            0,
            appliedEvent.afterBodySha256,
            0,
            appliedEvent.afterBodySha256,
            0,
            null,
            null,
            beforeNode,
            afterNode,
            targetEventId,
            'success',
            null,
            reason,
            jsonEncode({'kind': 'create_document'}),
          ],
        );

        _upsertProposalStateInTx(
          proposalId: proposalId,
          changeSetId: csId,
          state: AuthorProposalState.undoneUnconfirmed,
          lastEffectiveEventId: eventId,
          lastAppliedEventId: targetEventId,
          createdDocumentId: docId,
          selectedHunksJson: null,
          updatedAt: now,
        );
        onBeforeCommit?.call();

        return AuthorActionResult(
          eventId: eventId,
          operation: 'undo',
          proposalId: proposalId,
          targetDocumentId: docId,
          state: AuthorProposalState.undoneUnconfirmed,
          replayed: false,
          trashedDocumentId: docId,
        );
      }

      // Existing document Undo
      final docId = appliedEvent.targetDocumentId!;
      final visErr = _nodeVisibilityError(
        workId: pRow['work_id'] as String,
        nodeId: docId,
        expectedKind: 'document',
      );
      if (visErr != null) {
        throw AuthorReviewException('DOCUMENT_MISSING', visErr);
      }
      final draftCount =
          _db.select('SELECT COUNT(*) AS c FROM drafts WHERE doc=?', [
                docId,
              ]).single['c']
              as int;
      if (draftCount > 0) {
        throw const AuthorReviewException(
          'DRAFT_CONFLICT',
          '対象文書に未確定の下書きがあるため取消を停止しました。',
        );
      }

      final docRow = store.document(docId);
      final liveRev = docRow['rev'] as int;
      final liveBodyRaw = docRow['body'] as String?;
      final liveBodyIsNull = liveBodyRaw == null;
      final liveBody = liveBodyRaw ?? '';
      final liveBodySha = sha256OfUtf8(liveBody);

      if (liveRev != appliedEvent.afterRevision ||
          liveBodyIsNull != appliedEvent.afterBodyIsNull ||
          liveBodySha != appliedEvent.afterBodySha256) {
        throw const AuthorReviewException(
          'UNDO_BODY_CONFLICT',
          '適用後に原稿が手動で編集されているため、無条件の上書きを避けて取消を停止しました。',
        );
      }
      final liveRefSnap = _captureRevisionReferencesSnapshot(docId, liveRev);
      if (appliedEvent.afterReferencesJson != null &&
          !_matchesExpectedAfterReferencesSnapshot(
            liveRefSnap: liveRefSnap,
            expectedReferencesJson: appliedEvent.afterReferencesJson!,
            event: appliedEvent,
            liveBody: liveBody,
          )) {
        throw const AuthorReviewException(
          'UNDO_BODY_CONFLICT',
          '適用後に参照・アンカー・装飾が変更されているため取消を停止しました。',
        );
      }

      final guiSnap = guiSnapshots[docId];
      if (guiSnap != null && guiSnap.isOpen) {
        final guiErrors = _checkGuiSnapshotConflicts(
          guiSnap,
          currentDbRevision: liveRev,
          currentDbBody: liveBody,
          currentDbBodyIsNull: liveBodyIsNull,
        );
        if (guiErrors.isNotEmpty) {
          throw AuthorReviewException(
            guiSnap.composing ? 'IME_COMPOSING' : 'GUI_CONFLICT',
            guiErrors.first,
          );
        }
      }

      final restoredBody = appliedEvent.beforeBodyIsNull
          ? null
          : _loadAuthorBlob(appliedEvent.beforeBodySha256!);
      final restoredRefSnap = _ReferenceRevisionSnapshot.fromCanonicalJson(
        appliedEvent.beforeReferencesJson!,
      );
      final nextRev = liveRev + 1;

      _db.execute('INSERT INTO revisions VALUES(?,?,?,?)', [
        docId,
        nextRev,
        restoredBody,
        now,
      ]);
      _restoreRevisionReferencesSnapshotInTx(docId, nextRev, restoredRefSnap);
      _db.execute('UPDATE documents SET head=? WHERE id=? AND head=?', [
        nextRev,
        docId,
        liveRev,
      ]);
      if (_db.updatedRows != 1) {
        throw const AuthorReviewException(
          'UNDO_BODY_CONFLICT',
          '取消リビジョンの発行中に競合が発生しました。',
        );
      }

      _db.execute(
        '''
        INSERT INTO author_proposal_events(
          id, seq, batch_id, request_id, payload_sha256, occurred_at,
          operation, change_set_id, proposal_id, proposal_version,
          target_document_id, selected_hunks_json,
          before_revision, after_revision,
          before_body_sha256, before_body_is_null,
          after_body_sha256, after_body_is_null,
          before_references_json, after_references_json,
          before_node_state_json, after_node_state_json,
          target_event_id, outcome, conflict_code, reason, detail_json
        ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ''',
        [
          eventId,
          nextSeq,
          null,
          requestId,
          payloadSha,
          now,
          'undo',
          csId,
          proposalId,
          curVer,
          docId,
          appliedEvent.selectedHunksJson,
          liveRev,
          nextRev,
          appliedEvent.afterBodySha256,
          appliedEvent.afterBodyIsNull ? 1 : 0,
          appliedEvent.beforeBodySha256,
          appliedEvent.beforeBodyIsNull ? 1 : 0,
          appliedEvent.afterReferencesJson,
          appliedEvent.beforeReferencesJson,
          null,
          null,
          targetEventId,
          'success',
          null,
          reason,
          jsonEncode({'kind': 'edit_document'}),
        ],
      );

      _upsertProposalStateInTx(
        proposalId: proposalId,
        changeSetId: csId,
        state: AuthorProposalState.undoneUnconfirmed,
        lastEffectiveEventId: eventId,
        lastAppliedEventId: targetEventId,
        createdDocumentId: null,
        selectedHunksJson: appliedEvent.selectedHunksJson,
        updatedAt: now,
      );
      onBeforeCommit?.call();

      return AuthorActionResult(
        eventId: eventId,
        operation: 'undo',
        proposalId: proposalId,
        targetDocumentId: docId,
        state: AuthorProposalState.undoneUnconfirmed,
        replayed: false,
        adoptedVersion: (
          revision: nextRev,
          body: restoredBody,
          references: store.references.revision(docId, nextRev),
        ),
      );
    });
  }

  /// Persistent author Redo: re-applies ONLY the exact selection and result
  /// undone by the latest effective Undo event (`targetEventId`).
  AuthorActionResult redoProposal({
    required String proposalId,
    required String requestId,
    required String targetEventId,
    Map<String, GuiDocumentSnapshot> guiSnapshots = const {},
    String? reason,
    void Function()? onBeforeCommit,
  }) {
    _ensureAuthorSchemaMigrated();
    return store.runAuthorTransaction(() {
      final pRow = _db
          .select('SELECT * FROM ai_proposals WHERE id=?', [proposalId])
          .firstOrNull;
      if (pRow == null) {
        throw AuthorReviewException('NOT_FOUND', '提案が見つかりません: $proposalId');
      }
      final csId = pRow['change_set_id'] as String;
      final curVer = pRow['current_version'] as int;

      final payloadSha = _canonicalHash({
        'op': 'redo',
        'proposal_id': proposalId,
        'target_event_id': targetEventId,
        'reason': reason,
      });
      final replayed = _checkIdempotencyInTx(requestId, payloadSha);
      if (replayed != null) return replayed;

      final events = _loadEventsForProposal(proposalId);
      final stateSummary = _verifyAndReconstructState(csId, proposalId, events);
      // Enforce Astra C1: Redo is valid ONLY from undone_unconfirmed targeting
      // the latest effective Undo event. Stale Redo after a new Apply is blocked.
      if (stateSummary.state != AuthorProposalState.undoneUnconfirmed ||
          stateSummary.lastEffectiveEventId != targetEventId) {
        throw const AuthorReviewException(
          'INVALID_TRANSITION',
          '再適用（Redo）できるのは直近の有効な取消（Undo）だけです。別の操作が既に行われています。',
        );
      }

      final undoEvent = events.firstWhere((e) => e.id == targetEventId);
      if (undoEvent.operation != 'undo' || undoEvent.targetEventId == null) {
        throw const AuthorReviewException(
          'INVALID_TRANSITION',
          '再適用対象が有効な取消イベントではありません。',
        );
      }
      final origApplyEvent = events.firstWhere(
        (e) => e.id == undoEvent.targetEventId,
      );

      final now = timestamp();
      final eventId = newId();
      final nextSeq = _nextEventSeqInTx();

      if (pRow['kind'] == 'create_document') {
        final docId = origApplyEvent.targetDocumentId!;
        final expectedWorkId = pRow['work_id'] as String;
        final nodeRow = _db.select(
          'SELECT *, char(1)||name AS preserved_name FROM nodes WHERE id=?',
          [docId],
        ).firstOrNull;
        if (nodeRow == null ||
            nodeRow['deleted'] != 1 ||
            nodeRow['work'] != expectedWorkId ||
            nodeRow['kind'] != 'document') {
          throw const AuthorReviewException(
            'REDO_CONFLICT',
            '復元対象の新規文書の所属作品・種別または取消状態（deleted=1）が一致しません。',
          );
        }
        final actualWorkId = nodeRow['work'] as String;
        final actualNodeName = (nodeRow['preserved_name'] as String).substring(1);
        final workErr = _workVisibilityError(actualWorkId);
        if (workErr != null) {
          throw AuthorReviewException('REDO_CONFLICT', workErr);
        }
        final parentId = nodeRow['parent'] as String?;
        if (origApplyEvent.afterNodeStateJson != null) {
          final expectedNode =
              jsonDecode(origApplyEvent.afterNodeStateJson!)
                  as Map<String, Object?>;
          if (nodeRow['parent'] != expectedNode['parent'] ||
              actualNodeName != expectedNode['name']) {
            throw const AuthorReviewException(
              'REDO_CONFLICT',
              '復元対象の新規文書の配置先フォルダまたはタイトルが変更されているため再適用できません。',
            );
          }
        }
        if (parentId != null) {
          final parentErr = _nodeVisibilityError(
            workId: actualWorkId,
            nodeId: parentId,
            expectedKind: 'folder',
          );
          if (parentErr != null) {
            throw AuthorReviewException('PARENT_FOLDER_MISSING', parentErr);
          }
        }
        final draftCount =
            _db.select('SELECT COUNT(*) AS c FROM drafts WHERE doc=?', [
                  docId,
                ]).single['c']
                as int;
        if (draftCount > 0) {
          throw const AuthorReviewException(
            'DRAFT_CONFLICT',
            '復元対象の新規文書に未確定の下書きがあるため再適用できません。',
          );
        }
        final docRow = store.document(docId);
        if (docRow['rev'] != 0 ||
            sha256OfUtf8((docRow['body'] as String?) ?? '') !=
                origApplyEvent.afterBodySha256) {
          throw const AuthorReviewException(
            'REDO_CONFLICT',
            '新規文書の内容が変更されているため再適用できません。',
          );
        }

        final beforeNode = _captureNodeStateJson(docId);
        _db.execute('UPDATE nodes SET deleted=0 WHERE id=?', [docId]);
        final afterNode = _captureNodeStateJson(docId);

        _db.execute(
          '''
          INSERT INTO author_proposal_events(
            id, seq, batch_id, request_id, payload_sha256, occurred_at,
            operation, change_set_id, proposal_id, proposal_version,
            target_document_id, selected_hunks_json,
            before_revision, after_revision,
            before_body_sha256, before_body_is_null,
            after_body_sha256, after_body_is_null,
            before_references_json, after_references_json,
            before_node_state_json, after_node_state_json,
            target_event_id, outcome, conflict_code, reason, detail_json
          ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
          ''',
          [
            eventId,
            nextSeq,
            null,
            requestId,
            payloadSha,
            now,
            'redo',
            csId,
            proposalId,
            curVer,
            docId,
            null,
            0,
            0,
            origApplyEvent.afterBodySha256,
            0,
            origApplyEvent.afterBodySha256,
            0,
            null,
            null,
            beforeNode,
            afterNode,
            targetEventId,
            'success',
            null,
            reason,
            jsonEncode({'kind': 'create_document'}),
          ],
        );

        _upsertProposalStateInTx(
          proposalId: proposalId,
          changeSetId: csId,
          state: AuthorProposalState.appliedUnconfirmed,
          lastEffectiveEventId: eventId,
          lastAppliedEventId: eventId,
          createdDocumentId: docId,
          selectedHunksJson: null,
          updatedAt: now,
        );
        onBeforeCommit?.call();

        return AuthorActionResult(
          eventId: eventId,
          operation: 'redo',
          proposalId: proposalId,
          targetDocumentId: docId,
          state: AuthorProposalState.appliedUnconfirmed,
          replayed: false,
          restoredDocumentId: docId,
        );
      }

      // Existing document Redo
      final docId = origApplyEvent.targetDocumentId!;
      final visErr = _nodeVisibilityError(
        workId: pRow['work_id'] as String,
        nodeId: docId,
        expectedKind: 'document',
      );
      if (visErr != null) {
        throw AuthorReviewException('DOCUMENT_MISSING', visErr);
      }
      final draftCount =
          _db.select('SELECT COUNT(*) AS c FROM drafts WHERE doc=?', [
                docId,
              ]).single['c']
              as int;
      if (draftCount > 0) {
        throw const AuthorReviewException(
          'DRAFT_CONFLICT',
          '対象文書に未確定の下書きがあるため再適用を停止しました。',
        );
      }

      final docRow = store.document(docId);
      final liveRev = docRow['rev'] as int;
      final liveBodyRaw = docRow['body'] as String?;
      final liveBodyIsNull = liveBodyRaw == null;
      final liveBody = liveBodyRaw ?? '';
      final liveBodySha = sha256OfUtf8(liveBody);

      if (liveRev != undoEvent.afterRevision ||
          liveBodyIsNull != undoEvent.afterBodyIsNull ||
          liveBodySha != undoEvent.afterBodySha256) {
        throw const AuthorReviewException(
          'REDO_CONFLICT',
          '取消後に原稿が手動で編集されているため、安全のため再適用を停止しました。',
        );
      }
      final liveRefSnap = _captureRevisionReferencesSnapshot(docId, liveRev);
      if (undoEvent.afterReferencesJson != null &&
          !_matchesExpectedAfterReferencesSnapshot(
            liveRefSnap: liveRefSnap,
            expectedReferencesJson: undoEvent.afterReferencesJson!,
            event: undoEvent,
            liveBody: liveBody,
          )) {
        throw const AuthorReviewException(
          'REDO_CONFLICT',
          '取消後に参照・アンカー・装飾が変更されているため再適用を停止しました。',
        );
      }

      final guiSnap = guiSnapshots[docId];
      if (guiSnap != null && guiSnap.isOpen) {
        final guiErrors = _checkGuiSnapshotConflicts(
          guiSnap,
          currentDbRevision: liveRev,
          currentDbBody: liveBody,
          currentDbBodyIsNull: liveBodyIsNull,
        );
        if (guiErrors.isNotEmpty) {
          throw AuthorReviewException(
            guiSnap.composing ? 'IME_COMPOSING' : 'GUI_CONFLICT',
            guiErrors.first,
          );
        }
      }

      final redoBody = origApplyEvent.afterBodyIsNull
          ? null
          : _loadAuthorBlob(origApplyEvent.afterBodySha256!);
      final rawRedoRefSnap = _ReferenceRevisionSnapshot.fromCanonicalJson(
        origApplyEvent.afterReferencesJson!,
      );
      final normalizedRedoDeco = redoBody == null
          ? rawRedoRefSnap.decorationPayload
          : normalizeHistoricalAiDecorationPayload(
              payload: rawRedoRefSnap.decorationPayload,
              resultBody: redoBody,
              operation: origApplyEvent.operation,
              beforeReferencesJson: origApplyEvent.beforeReferencesJson,
              selectedHunksJson: origApplyEvent.selectedHunksJson,
              beforeBodySha256: origApplyEvent.beforeBodySha256,
              afterBodySha256: origApplyEvent.afterBodySha256,
            );
      final redoRefSnap = _ReferenceRevisionSnapshot(
        references: rawRedoRefSnap.references,
        decorationPayload: normalizedRedoDeco,
      );
      final nextRev = liveRev + 1;

      _db.execute('INSERT INTO revisions VALUES(?,?,?,?)', [
        docId,
        nextRev,
        redoBody,
        now,
      ]);
      _restoreRevisionReferencesSnapshotInTx(docId, nextRev, redoRefSnap);
      _db.execute('UPDATE documents SET head=? WHERE id=? AND head=?', [
        nextRev,
        docId,
        liveRev,
      ]);
      if (_db.updatedRows != 1) {
        throw const AuthorReviewException(
          'REDO_CONFLICT',
          '再適用リビジョンの発行中に競合が発生しました。',
        );
      }

      final afterRedoRefSnap = _captureRevisionReferencesSnapshot(
        docId,
        nextRev,
      );

      _db.execute(
        '''
        INSERT INTO author_proposal_events(
          id, seq, batch_id, request_id, payload_sha256, occurred_at,
          operation, change_set_id, proposal_id, proposal_version,
          target_document_id, selected_hunks_json,
          before_revision, after_revision,
          before_body_sha256, before_body_is_null,
          after_body_sha256, after_body_is_null,
          before_references_json, after_references_json,
          before_node_state_json, after_node_state_json,
          target_event_id, outcome, conflict_code, reason, detail_json
        ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ''',
        [
          eventId,
          nextSeq,
          null,
          requestId,
          payloadSha,
          now,
          'redo',
          csId,
          proposalId,
          curVer,
          docId,
          origApplyEvent.selectedHunksJson,
          liveRev,
          nextRev,
          undoEvent.afterBodySha256,
          undoEvent.afterBodyIsNull ? 1 : 0,
          origApplyEvent.afterBodySha256,
          origApplyEvent.afterBodyIsNull ? 1 : 0,
          undoEvent.afterReferencesJson,
          afterRedoRefSnap.toCanonicalJson(),
          null,
          null,
          targetEventId,
          'success',
          null,
          reason,
          jsonEncode({'kind': 'edit_document'}),
        ],
      );

      _upsertProposalStateInTx(
        proposalId: proposalId,
        changeSetId: csId,
        state: AuthorProposalState.appliedUnconfirmed,
        lastEffectiveEventId: eventId,
        lastAppliedEventId: eventId,
        createdDocumentId: null,
        selectedHunksJson: origApplyEvent.selectedHunksJson,
        updatedAt: now,
      );
      onBeforeCommit?.call();

      return AuthorActionResult(
        eventId: eventId,
        operation: 'redo',
        proposalId: proposalId,
        targetDocumentId: docId,
        state: AuthorProposalState.appliedUnconfirmed,
        replayed: false,
        adoptedVersion: (
          revision: nextRev,
          body: redoBody,
          references: store.references.revision(docId, nextRev),
        ),
      );
    });
  }

  /// Confirms the latest unconfirmed Apply or Reject decision without deleting
  /// any historical events.
  AuthorActionResult confirmDecision({
    required String proposalId,
    required String requestId,
    required String targetEventId,
    String? reason,
  }) {
    _ensureAuthorSchemaMigrated();
    return store.runAuthorTransaction(() {
      final pRow = _db
          .select('SELECT * FROM ai_proposals WHERE id=?', [proposalId])
          .firstOrNull;
      if (pRow == null) {
        throw AuthorReviewException('NOT_FOUND', '提案が見つかりません: $proposalId');
      }
      final csId = pRow['change_set_id'] as String;
      final curVer = pRow['current_version'] as int;

      final payloadSha = _canonicalHash({
        'op': 'confirm',
        'proposal_id': proposalId,
        'target_event_id': targetEventId,
        'reason': reason,
      });
      final replayed = _checkIdempotencyInTx(requestId, payloadSha);
      if (replayed != null) return replayed;

      final events = _loadEventsForProposal(proposalId);
      final stateSummary = _verifyAndReconstructState(csId, proposalId, events);
      if (stateSummary.lastEffectiveEventId != targetEventId) {
        throw const AuthorReviewException(
          'STALE_EFFECTIVE_EVENT',
          '確定対象の判断イベントが最新状態と一致しません。',
        );
      }

      final AuthorProposalState nextState;
      if (stateSummary.state == AuthorProposalState.appliedUnconfirmed) {
        nextState = AuthorProposalState.appliedConfirmed;
      } else if (stateSummary.state ==
          AuthorProposalState.rejectedUnconfirmed) {
        nextState = AuthorProposalState.rejectedConfirmed;
      } else {
        throw AuthorReviewException(
          'INVALID_TRANSITION',
          '現在の状態（${stateSummary.state.labelJa}）は確定できません。',
        );
      }

      final targetEvent = events.firstWhere((e) => e.id == targetEventId);
      final now = timestamp();
      final eventId = newId();
      final nextSeq = _nextEventSeqInTx();

      _db.execute(
        '''
        INSERT INTO author_proposal_events(
          id, seq, batch_id, request_id, payload_sha256, occurred_at,
          operation, change_set_id, proposal_id, proposal_version,
          target_document_id, selected_hunks_json,
          before_revision, after_revision,
          before_body_sha256, before_body_is_null,
          after_body_sha256, after_body_is_null,
          before_references_json, after_references_json,
          before_node_state_json, after_node_state_json,
          target_event_id, outcome, conflict_code, reason, detail_json
        ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ''',
        [
          eventId,
          nextSeq,
          null,
          requestId,
          payloadSha,
          now,
          'confirm',
          csId,
          proposalId,
          curVer,
          targetEvent.targetDocumentId,
          targetEvent.selectedHunksJson,
          targetEvent.beforeRevision,
          targetEvent.afterRevision,
          targetEvent.beforeBodySha256,
          targetEvent.beforeBodyIsNull ? 1 : 0,
          targetEvent.afterBodySha256,
          targetEvent.afterBodyIsNull ? 1 : 0,
          null,
          null,
          null,
          null,
          targetEventId,
          'success',
          null,
          reason,
          jsonEncode({'confirmed_state': nextState.wireName}),
        ],
      );

      _upsertProposalStateInTx(
        proposalId: proposalId,
        changeSetId: csId,
        state: nextState,
        lastEffectiveEventId: eventId,
        lastAppliedEventId: stateSummary.lastAppliedEventId,
        createdDocumentId: stateSummary.createdDocumentId,
        selectedHunksJson: stateSummary.selectedHunksJson,
        updatedAt: now,
      );

      return AuthorActionResult(
        eventId: eventId,
        operation: 'confirm',
        proposalId: proposalId,
        targetDocumentId: targetEvent.targetDocumentId,
        state: nextState,
        replayed: false,
      );
    });
  }

  /// Appends an `unconfirm` event to return a confirmed decision back to
  /// unconfirmed state while keeping the original `confirm` event immutable.
  AuthorActionResult unconfirmDecision({
    required String proposalId,
    required String requestId,
    required String targetEventId,
    String? reason,
  }) {
    _ensureAuthorSchemaMigrated();
    return store.runAuthorTransaction(() {
      final pRow = _db
          .select('SELECT * FROM ai_proposals WHERE id=?', [proposalId])
          .firstOrNull;
      if (pRow == null) {
        throw AuthorReviewException('NOT_FOUND', '提案が見つかりません: $proposalId');
      }
      final csId = pRow['change_set_id'] as String;
      final curVer = pRow['current_version'] as int;

      final payloadSha = _canonicalHash({
        'op': 'unconfirm',
        'proposal_id': proposalId,
        'target_event_id': targetEventId,
        'reason': reason,
      });
      final replayed = _checkIdempotencyInTx(requestId, payloadSha);
      if (replayed != null) return replayed;

      final events = _loadEventsForProposal(proposalId);
      final stateSummary = _verifyAndReconstructState(csId, proposalId, events);
      if (stateSummary.lastEffectiveEventId != targetEventId) {
        throw const AuthorReviewException(
          'STALE_EFFECTIVE_EVENT',
          '確定取消の対象イベントが最新状態と一致しません。',
        );
      }

      final AuthorProposalState nextState;
      if (stateSummary.state == AuthorProposalState.appliedConfirmed) {
        nextState = AuthorProposalState.appliedUnconfirmed;
      } else if (stateSummary.state == AuthorProposalState.rejectedConfirmed) {
        nextState = AuthorProposalState.rejectedUnconfirmed;
      } else {
        throw AuthorReviewException(
          'INVALID_TRANSITION',
          '現在の状態（${stateSummary.state.labelJa}）は確定取消できません。',
        );
      }

      final now = timestamp();
      final eventId = newId();
      final nextSeq = _nextEventSeqInTx();

      _db.execute(
        '''
        INSERT INTO author_proposal_events(
          id, seq, batch_id, request_id, payload_sha256, occurred_at,
          operation, change_set_id, proposal_id, proposal_version,
          target_document_id, selected_hunks_json,
          before_revision, after_revision,
          before_body_sha256, before_body_is_null,
          after_body_sha256, after_body_is_null,
          before_references_json, after_references_json,
          before_node_state_json, after_node_state_json,
          target_event_id, outcome, conflict_code, reason, detail_json
        ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ''',
        [
          eventId,
          nextSeq,
          null,
          requestId,
          payloadSha,
          now,
          'unconfirm',
          csId,
          proposalId,
          curVer,
          pRow['target_document_id'] ?? stateSummary.createdDocumentId,
          stateSummary.selectedHunksJson,
          null,
          null,
          null,
          0,
          null,
          0,
          null,
          null,
          null,
          null,
          targetEventId,
          'success',
          null,
          reason,
          jsonEncode({'restored_state': nextState.wireName}),
        ],
      );

      _upsertProposalStateInTx(
        proposalId: proposalId,
        changeSetId: csId,
        state: nextState,
        lastEffectiveEventId: eventId,
        lastAppliedEventId: stateSummary.lastAppliedEventId,
        createdDocumentId: stateSummary.createdDocumentId,
        selectedHunksJson: stateSummary.selectedHunksJson,
        updatedAt: now,
      );

      return AuthorActionResult(
        eventId: eventId,
        operation: 'unconfirm',
        proposalId: proposalId,
        targetDocumentId:
            (pRow['target_document_id'] as String?) ??
            stateSummary.createdDocumentId,
        state: nextState,
        replayed: false,
      );
    });
  }

  /// Records a `conflict_blocked` audit event in an isolated transaction AFTER
  /// any manuscript transaction has been rolled back (Astra C3).
  /// Never alters the effective author state (Astra C1).
  void recordConflictBlocked({
    required String proposalId,
    required String conflictCode,
    required String message,
  }) {
    if (!hasAuthorReviewSchema) return;
    store.runAuthorTransaction(() {
      final pRow = _db
          .select('SELECT * FROM ai_proposals WHERE id=?', [proposalId])
          .firstOrNull;
      if (pRow == null) return;
      final csId = pRow['change_set_id'] as String;
      final curVer = pRow['current_version'] as int;
      final events = _loadEventsForProposal(proposalId);
      final stateSummary = _verifyAndReconstructState(csId, proposalId, events);

      final now = timestamp();
      final eventId = newId();
      final reqId = 'conflict-$eventId';
      final nextSeq = _nextEventSeqInTx();
      final payloadSha = _canonicalHash({
        'op': 'conflict_blocked',
        'proposal_id': proposalId,
        'conflict_code': conflictCode,
        'message': message,
      });

      _db.execute(
        '''
        INSERT INTO author_proposal_events(
          id, seq, batch_id, request_id, payload_sha256, occurred_at,
          operation, change_set_id, proposal_id, proposal_version,
          target_document_id, selected_hunks_json,
          before_revision, after_revision,
          before_body_sha256, before_body_is_null,
          after_body_sha256, after_body_is_null,
          before_references_json, after_references_json,
          before_node_state_json, after_node_state_json,
          target_event_id, outcome, conflict_code, reason, detail_json
        ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ''',
        [
          eventId,
          nextSeq,
          null,
          reqId,
          payloadSha,
          now,
          'conflict_blocked',
          csId,
          proposalId,
          curVer,
          pRow['target_document_id'] ?? stateSummary.createdDocumentId,
          null,
          null,
          null,
          null,
          0,
          null,
          0,
          null,
          null,
          null,
          null,
          stateSummary.lastEffectiveEventId,
          'conflict',
          conflictCode,
          message,
          null,
        ],
      );

      _upsertProposalStateInTx(
        proposalId: proposalId,
        changeSetId: csId,
        state: stateSummary.state,
        lastEffectiveEventId: stateSummary.lastEffectiveEventId,
        lastAppliedEventId: stateSummary.lastAppliedEventId,
        lastConflictEventId: eventId,
        lastConflictCode: conflictCode,
        createdDocumentId: stateSummary.createdDocumentId,
        selectedHunksJson: stateSummary.selectedHunksJson,
        updatedAt: now,
      );
    });
  }

  /// Verifies that every proposal's event log replays cleanly and matches its
  /// `author_proposal_states` projection (Astra H7).
  void verifyAllAuthorHistories() {
    if (!hasAuthorReviewSchema) return;
    final proposals = _db.select(
      'SELECT id, change_set_id FROM ai_proposals ORDER BY id',
    );
    for (final p in proposals) {
      final pid = p['id'] as String;
      final csId = p['change_set_id'] as String;
      final events = _loadEventsForProposal(pid);
      _verifyAndReconstructState(csId, pid, events);
    }
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  void _ensureAuthorSchemaMigrated() {
    if (!hasAuthorReviewSchema) {
      migrateAuthorReviewSchema();
    }
  }

  int? _currentEditorTicket() {
    if (!isEditorProject) return null;
    final rows = _db.select('SELECT ticket FROM editor_state WHERE slot=1');
    return rows.isEmpty ? null : rows.single['ticket'] as int;
  }

  String? _currentEditorOriginSeal() {
    if (!isEditorProject) return null;
    final rows = _db.select(
      'SELECT origin_seal FROM editor_state WHERE slot=1',
    );
    return rows.isEmpty ? null : rows.single['origin_seal'] as String;
  }

  List<String> _checkGuiSnapshotConflicts(
    GuiDocumentSnapshot snap, {
    required int? currentDbRevision,
    required String? currentDbBody,
    required bool currentDbBodyIsNull,
  }) {
    final errors = <String>[];
    if (snap.composing) {
      errors.add('IMEで日本語変換中です。変換を確定してから実行してください。');
    }
    if (snap.saving) {
      errors.add('保存処理が実行中です。完了してから再試行してください。');
    }
    if (snap.failed) {
      errors.add('対象文書で保存エラーが発生しています。エラーを解消してから実行してください。');
    }
    if (snap.hasRecoveredDraft) {
      errors.add('対象文書に未確定の復旧下書きがあります。保存または破棄してから実行してください。');
    }
    if (snap.dirty) {
      errors.add('対象文書に未保存の編集内容があります。現在の原稿を保持するか、保存後に再確認してください。');
    }
    if (currentDbRevision != null && snap.baseRevision != currentDbRevision) {
      errors.add(
        'エディタの基準リビジョン（rev ${snap.baseRevision}）がDB最新（rev $currentDbRevision）と一致しません。',
      );
    }
    if (currentDbBody != null &&
        (snap.bodyIsNull != currentDbBodyIsNull || snap.body != currentDbBody)) {
      errors.add('エディタ上の本文とDB確定本文が一致しません。');
    }
    if (currentDbRevision != null) {
      final dbRefs = store.references.revision(
        snap.documentId,
        currentDbRevision,
      );
      if (dbRefs.length != snap.references.length ||
          Iterable<int>.generate(
            dbRefs.length,
          ).any((i) => dbRefs[i] != snap.references[i])) {
        errors.add('エディタ上の参照・アンカー情報がDB確定状態と一致しません。');
      }
    }
    return errors;
  }

  String _loadAiBlob(String sha) {
    final row = _db.select(
      'SELECT char(1)||body AS body FROM ai_content_blobs WHERE sha256=?',
      [sha],
    ).firstOrNull;
    if (row == null) {
      throw AuthorReviewException(
        'DIGEST_MISMATCH',
        'AI本文blobが見つかりません: $sha',
      );
    }
    return (row['body'] as String).substring(1);
  }

  String _loadAuthorBlob(String sha) {
    final row = _db.select(
      'SELECT char(1)||body AS body FROM author_content_blobs WHERE sha256=?',
      [sha],
    ).firstOrNull;
    if (row == null) {
      throw AuthorReviewException(
        'HISTORY_INCONSISTENT',
        '作者スナップショットblobが見つかりません: $sha',
      );
    }
    final text = (row['body'] as String).substring(1);
    if (sha256OfUtf8(text) != sha) {
      throw AuthorReviewException(
        'HISTORY_INCONSISTENT',
        '作者スナップショットblobのSHA-256が一致しません: $sha',
      );
    }
    return text;
  }

  void _storeAuthorBlobInTx(String body, String sha, String now) {
    final existing = _db.select(
      'SELECT sha256 FROM author_content_blobs WHERE sha256=?',
      [sha],
    );
    if (existing.isNotEmpty) return;
    _db.execute(
      'INSERT INTO author_content_blobs(sha256, utf16_length, body_fingerprint, body, created_at) VALUES(?,?,?,?,?)',
      [sha, body.length, sha.substring(0, 16), body, now],
    );
  }

  int _nextEventSeqInTx() {
    final maxSeq =
        _db.select(
              'SELECT coalesce(max(seq), 0) AS m FROM author_proposal_events',
            ).single['m']
            as int;
    return maxSeq + 1;
  }

  AuthorActionResult? _checkIdempotencyInTx(
    String requestId,
    String payloadSha,
  ) {
    final existing = _db.select(
      'SELECT * FROM author_proposal_events WHERE request_id=?',
      [requestId],
    ).firstOrNull;
    if (existing == null) return null;
    if (existing['payload_sha256'] != payloadSha) {
      throw const AuthorReviewException(
        'IDEMPOTENCY_CONFLICT',
        '同一の要求IDが異なる操作内容で再利用されました。',
      );
    }
    final pid = existing['proposal_id'] as String;
    final csId = existing['change_set_id'] as String;
    // Always verify event-log / projection consistency before returning a replay
    // so tampered projections (including updated_at) are never silently replayed.
    final events = _loadEventsForProposal(pid);
    final verifiedState = _verifyAndReconstructState(csId, pid, events);
    return AuthorActionResult(
      eventId: existing['id'] as String,
      operation: existing['operation'] as String,
      proposalId: pid,
      targetDocumentId: existing['target_document_id'] as String?,
      state: verifiedState.state,
      replayed: true,
    );
  }

  List<AuthorProposalEventRecord> _loadEventsForProposal(String proposalId) {
    if (!hasAuthorReviewSchema) return const [];
    final rows = _db.select(
      'SELECT * FROM author_proposal_events WHERE proposal_id=? ORDER BY seq ASC, id ASC',
      [proposalId],
    );
    return [
      for (final r in rows)
        AuthorProposalEventRecord(
          id: r['id'] as String,
          seq: r['seq'] as int,
          batchId: r['batch_id'] as String?,
          requestId: r['request_id'] as String,
          payloadSha256: r['payload_sha256'] as String,
          occurredAt: r['occurred_at'] as String,
          operation: r['operation'] as String,
          changeSetId: r['change_set_id'] as String,
          proposalId: r['proposal_id'] as String,
          proposalVersion: r['proposal_version'] as int,
          targetDocumentId: r['target_document_id'] as String?,
          selectedHunksJson: r['selected_hunks_json'] as String?,
          beforeRevision: r['before_revision'] as int?,
          afterRevision: r['after_revision'] as int?,
          beforeBodySha256: r['before_body_sha256'] as String?,
          beforeBodyIsNull: (r['before_body_is_null'] as int? ?? 0) != 0,
          afterBodySha256: r['after_body_sha256'] as String?,
          afterBodyIsNull: (r['after_body_is_null'] as int? ?? 0) != 0,
          beforeReferencesJson: r['before_references_json'] as String?,
          afterReferencesJson: r['after_references_json'] as String?,
          beforeNodeStateJson: r['before_node_state_json'] as String?,
          afterNodeStateJson: r['after_node_state_json'] as String?,
          targetEventId: r['target_event_id'] as String?,
          outcome: r['outcome'] as String,
          conflictCode: r['conflict_code'] as String?,
          reason: r['reason'] as String?,
          detailJson: r['detail_json'] as String?,
        ),
    ];
  }

  AuthorProposalStateSummary _loadReconstructedStateReadOnly(
    String changeSetId,
    String proposalId,
  ) {
    if (!hasAuthorReviewSchema) {
      return AuthorProposalStateSummary(
        proposalId: proposalId,
        changeSetId: changeSetId,
        state: AuthorProposalState.pending,
        lastEffectiveEventId: null,
        lastAppliedEventId: null,
        lastConflictEventId: null,
        lastConflictCode: null,
        createdDocumentId: null,
        selectedHunksJson: null,
        updatedAt: null,
        hasActiveConflict: false,
      );
    }
    try {
      final events = _loadEventsForProposal(proposalId);
      return _verifyAndReconstructState(changeSetId, proposalId, events);
    } on AuthorReviewException catch (e) {
      return AuthorProposalStateSummary(
        proposalId: proposalId,
        changeSetId: changeSetId,
        state: AuthorProposalState.pending,
        lastEffectiveEventId: null,
        lastAppliedEventId: null,
        lastConflictEventId: null,
        lastConflictCode: e.code,
        createdDocumentId: null,
        selectedHunksJson: null,
        updatedAt: null,
        hasActiveConflict: true,
      );
    }
  }

  /// Deterministically replays all events for [proposalId], verifies every
  /// transition and reference invariant, and checks agreement with
  /// `author_proposal_states` (Astra H7).
  AuthorProposalStateSummary _verifyAndReconstructState(
    String changeSetId,
    String proposalId,
    List<AuthorProposalEventRecord> events,
  ) {
    var state = AuthorProposalState.pending;
    String? lastEffectiveEventId;
    String? lastAppliedEventId;
    String? lastConflictEventId;
    String? lastConflictCode;
    String? createdDocId;
    String? selectedHunksJson;
    String? updatedAt;
    var hasActiveConflict = false;
    final seenIds = <String, AuthorProposalEventRecord>{};

    for (final ev in events) {
      if (ev.changeSetId != changeSetId || ev.proposalId != proposalId) {
        throw AuthorReviewException(
          'HISTORY_INCONSISTENT',
          'イベント ${ev.id} の所属変更セットまたは提案IDが一致しません。',
        );
      }
      if (ev.targetEventId != null && !seenIds.containsKey(ev.targetEventId)) {
        throw AuthorReviewException(
          'HISTORY_INCONSISTENT',
          'イベント ${ev.id} が存在しないまたは後続のイベント ${ev.targetEventId} を参照しています。',
        );
      }

      if (ev.operation == 'conflict_blocked') {
        if (ev.outcome != 'conflict') {
          throw AuthorReviewException(
            'HISTORY_INCONSISTENT',
            'conflict_blocked イベント ${ev.id} の outcome が不正です。',
          );
        }
        lastConflictEventId = ev.id;
        lastConflictCode = ev.conflictCode;
        hasActiveConflict = true;
        updatedAt = ev.occurredAt;
        seenIds[ev.id] = ev;
        continue;
      }

      if (ev.outcome != 'success') {
        seenIds[ev.id] = ev;
        continue;
      }

      // Canonical rule (Astra High 1): any successful author operation clears
      // the active conflict state so event replay and `author_proposal_states`
      // projection share a single authoritative specification, while past
      // `conflict_blocked` events remain immutable in `author_proposal_events`.
      hasActiveConflict = false;
      lastConflictEventId = null;
      lastConflictCode = null;
      switch (ev.operation) {
        case 'apply':
        case 'partial_apply':
          if (state != AuthorProposalState.pending &&
              state != AuthorProposalState.undoneUnconfirmed &&
              state != AuthorProposalState.rejectedUnconfirmed) {
            throw AuthorReviewException(
              'HISTORY_INCONSISTENT',
              'イベント ${ev.id} (${ev.operation}) が不正な状態 ${state.wireName} から実行されています。',
            );
          }
          state = AuthorProposalState.appliedUnconfirmed;
          lastEffectiveEventId = ev.id;
          lastAppliedEventId = ev.id;
          selectedHunksJson = ev.selectedHunksJson;
          if (ev.detailJson != null &&
              ev.detailJson!.contains('"create_document"')) {
            createdDocId = ev.targetDocumentId;
          }
        case 'reject':
          if (state != AuthorProposalState.pending &&
              state != AuthorProposalState.undoneUnconfirmed) {
            throw AuthorReviewException(
              'HISTORY_INCONSISTENT',
              'イベント ${ev.id} (reject) が不正な状態 ${state.wireName} から実行されています。',
            );
          }
          state = AuthorProposalState.rejectedUnconfirmed;
          lastEffectiveEventId = ev.id;
          selectedHunksJson = null;
        case 'undo':
          if (state != AuthorProposalState.appliedUnconfirmed ||
              ev.targetEventId != lastAppliedEventId) {
            throw AuthorReviewException(
              'HISTORY_INCONSISTENT',
              'イベント ${ev.id} (undo) の状態または対象イベントが整合しません。',
            );
          }
          state = AuthorProposalState.undoneUnconfirmed;
          lastEffectiveEventId = ev.id;
        case 'redo':
          if (state != AuthorProposalState.undoneUnconfirmed ||
              ev.targetEventId != lastEffectiveEventId) {
            throw AuthorReviewException(
              'HISTORY_INCONSISTENT',
              'イベント ${ev.id} (redo) の状態または対象イベントが整合しません。',
            );
          }
          state = AuthorProposalState.appliedUnconfirmed;
          lastEffectiveEventId = ev.id;
          lastAppliedEventId = ev.id;
          selectedHunksJson = ev.selectedHunksJson;
        case 'confirm':
          if (ev.targetEventId != lastEffectiveEventId) {
            throw AuthorReviewException(
              'HISTORY_INCONSISTENT',
              'イベント ${ev.id} (confirm) の対象イベントが最新と一致しません。',
            );
          }
          if (state == AuthorProposalState.appliedUnconfirmed) {
            state = AuthorProposalState.appliedConfirmed;
          } else if (state == AuthorProposalState.rejectedUnconfirmed) {
            state = AuthorProposalState.rejectedConfirmed;
          } else {
            throw AuthorReviewException(
              'HISTORY_INCONSISTENT',
              'イベント ${ev.id} (confirm) が不正な状態 ${state.wireName} から実行されています。',
            );
          }
          lastEffectiveEventId = ev.id;
        case 'unconfirm':
          if (ev.targetEventId != lastEffectiveEventId) {
            throw AuthorReviewException(
              'HISTORY_INCONSISTENT',
              'イベント ${ev.id} (unconfirm) の対象イベントが最新と一致しません。',
            );
          }
          if (state == AuthorProposalState.appliedConfirmed) {
            state = AuthorProposalState.appliedUnconfirmed;
          } else if (state == AuthorProposalState.rejectedConfirmed) {
            state = AuthorProposalState.rejectedUnconfirmed;
          } else {
            throw AuthorReviewException(
              'HISTORY_INCONSISTENT',
              'イベント ${ev.id} (unconfirm) が不正な状態 ${state.wireName} から実行されています。',
            );
          }
          lastEffectiveEventId = ev.id;
        default:
          throw AuthorReviewException(
            'HISTORY_INCONSISTENT',
            '未知の操作種別です: ${ev.operation}',
          );
      }
      updatedAt = ev.occurredAt;
      seenIds[ev.id] = ev;
    }

    if (hasAuthorReviewSchema) {
      final stored = _db.select(
        'SELECT * FROM author_proposal_states WHERE proposal_id=?',
        [proposalId],
      ).firstOrNull;
      if (events.isEmpty) {
        if (stored != null && stored['state'] != 'pending') {
          throw AuthorReviewException(
            'HISTORY_INCONSISTENT',
            'イベント0件の提案 $proposalId に非pendingの状態行が存在します。',
          );
        }
      } else {
        if (stored == null ||
            stored['change_set_id'] != changeSetId ||
            stored['state'] != state.wireName ||
            stored['last_effective_event_id'] != lastEffectiveEventId ||
            stored['last_applied_event_id'] != lastAppliedEventId ||
            stored['last_conflict_event_id'] != lastConflictEventId ||
            stored['last_conflict_code'] != lastConflictCode ||
            stored['created_document_id'] != createdDocId ||
            stored['selected_hunks_json'] != selectedHunksJson ||
            stored['updated_at'] != updatedAt) {
          throw AuthorReviewException(
            'HISTORY_INCONSISTENT',
            '提案 $proposalId の状態投影テーブルがイベント履歴の再構築結果と一致しません。',
          );
        }
      }
    }

    return AuthorProposalStateSummary(
      proposalId: proposalId,
      changeSetId: changeSetId,
      state: state,
      lastEffectiveEventId: lastEffectiveEventId,
      lastAppliedEventId: lastAppliedEventId,
      lastConflictEventId: lastConflictEventId,
      lastConflictCode: lastConflictCode,
      createdDocumentId: createdDocId,
      selectedHunksJson: selectedHunksJson,
      updatedAt: updatedAt,
      hasActiveConflict: hasActiveConflict,
    );
  }

  void _upsertProposalStateInTx({
    required String proposalId,
    required String changeSetId,
    required AuthorProposalState state,
    required String? lastEffectiveEventId,
    required String? lastAppliedEventId,
    String? lastConflictEventId,
    String? lastConflictCode,
    required String? createdDocumentId,
    required String? selectedHunksJson,
    required String updatedAt,
  }) {
    _db.execute(
      '''
      INSERT INTO author_proposal_states(
        proposal_id, change_set_id, state,
        last_effective_event_id, last_applied_event_id,
        last_conflict_event_id, last_conflict_code,
        created_document_id, selected_hunks_json, updated_at
      ) VALUES(?,?,?,?,?,?,?,?,?,?)
      ON CONFLICT(proposal_id) DO UPDATE SET
        state=excluded.state,
        last_effective_event_id=excluded.last_effective_event_id,
        last_applied_event_id=excluded.last_applied_event_id,
        last_conflict_event_id=excluded.last_conflict_event_id,
        last_conflict_code=excluded.last_conflict_code,
        created_document_id=excluded.created_document_id,
        selected_hunks_json=excluded.selected_hunks_json,
        updated_at=excluded.updated_at
      ''',
      [
        proposalId,
        changeSetId,
        state.wireName,
        lastEffectiveEventId,
        lastAppliedEventId,
        lastConflictEventId,
        lastConflictCode,
        createdDocumentId,
        selectedHunksJson,
        updatedAt,
      ],
    );
  }

  String _captureNodeStateJson(String docId) {
    final r = _db.select(
      'SELECT *, char(1)||name AS preserved_name FROM nodes WHERE id=?',
      [docId],
    ).single;
    return jsonEncode({
      'id': r['id'],
      'work': r['work'],
      'parent': r['parent'],
      'name': (r['preserved_name'] as String).substring(1),
      'kind': r['kind'],
      'position': r['position'],
      'deleted': r['deleted'],
    });
  }

  String? _workVisibilityError(String workId) {
    final row = _db.select('SELECT id, deleted FROM works WHERE id=?', [
      workId,
    ]).firstOrNull;
    if (row == null) return '対象作品が存在しません。';
    if (row['deleted'] != 0) return '対象作品がごみ箱へ移動されているため操作できません。';
    return null;
  }

  /// Common ancestor-aware visibility validator shared by GUI preview and
  /// SQLite write transactions (Astra High 2).
  String? _nodeVisibilityError({
    required String workId,
    required String nodeId,
    required String expectedKind,
  }) {
    final workErr = _workVisibilityError(workId);
    if (workErr != null) return workErr;

    final node = _db.select(
      'SELECT id, work, parent, kind, deleted FROM nodes WHERE id=?',
      [nodeId],
    ).firstOrNull;
    if (node == null) {
      return expectedKind == 'folder'
          ? '対象フォルダが存在しません。'
          : '対象文書が存在しません。';
    }
    if (node['work'] != workId || node['kind'] != expectedKind) {
      return '対象ノードの所属作品または種別が一致しません。';
    }
    if (node['deleted'] != 0) {
      return expectedKind == 'folder'
          ? '対象フォルダがごみ箱へ移動されています。'
          : '対象文書がごみ箱へ移動されています。';
    }

    final seen = <String>{nodeId};
    var parentId = node['parent'] as String?;
    while (parentId != null) {
      if (!seen.add(parentId)) {
        return 'フォルダの親子関係に循環が検出されました。';
      }
      final ancestor = _db.select(
        'SELECT id, work, parent, kind, deleted FROM nodes WHERE id=?',
        [parentId],
      ).firstOrNull;
      if (ancestor == null ||
          ancestor['work'] != workId ||
          ancestor['kind'] != 'folder') {
        return '祖先フォルダの整合性が不正です。';
      }
      if (ancestor['deleted'] != 0) {
        return '親または祖先フォルダがごみ箱へ移動されているため操作できません。';
      }
      parentId = ancestor['parent'] as String?;
    }
    return null;
  }

  String? _reusableCreatedDocumentError({
    required String docId,
    required String expectedWorkId,
    required String? expectedParentId,
    required String expectedTitle,
    required String expectedBodySha256,
  }) {
    final nodeRow = _db.select(
      'SELECT *, char(1)||name AS preserved_name FROM nodes WHERE id=?',
      [docId],
    ).firstOrNull;
    if (nodeRow == null || nodeRow['deleted'] != 1) {
      return '以前作成された文書の復元状態（deleted=1）が一致しません。';
    }
    if (nodeRow['work'] != expectedWorkId || nodeRow['kind'] != 'document') {
      return '以前作成された文書の所属作品または種別が提案と一致しません。';
    }
    final actualWorkId = nodeRow['work'] as String;
    final actualTitle = (nodeRow['preserved_name'] as String).substring(1);
    final workErr = _workVisibilityError(actualWorkId);
    if (workErr != null) return workErr;

    final actualParentId = nodeRow['parent'] as String?;
    if (actualParentId != expectedParentId) {
      return '以前作成された文書の配置先フォルダが提案時の配置先から変更されているため再適用できません。';
    }
    if (actualParentId != null) {
      final parentErr = _nodeVisibilityError(
        workId: actualWorkId,
        nodeId: actualParentId,
        expectedKind: 'folder',
      );
      if (parentErr != null) return parentErr;
    }
    if (actualTitle != expectedTitle) {
      return '以前作成された文書のタイトルが変更されているため再適用できません。';
    }
    final docRow = store.document(docId);
    final liveRev = docRow['rev'] as int;
    final liveBody = (docRow['body'] as String?) ?? '';
    if (liveRev != 0 || sha256OfUtf8(liveBody) != expectedBodySha256) {
      return '以前作成された文書の本文が編集されているため、安全のため再適用を停止しました。';
    }
    final draftCount =
        _db.select('SELECT COUNT(*) AS c FROM drafts WHERE doc=?', [
              docId,
            ]).single['c']
            as int;
    if (draftCount > 0) {
      return '以前作成された文書に未確定の下書きがあるため再適用できません。';
    }
    return null;
  }

  String? _proposedPositionError({
    required String workId,
    required String? parentFolderId,
    required int proposedPosition,
  }) {
    final visibleCount =
        _db.select(
              'SELECT COUNT(*) AS c FROM nodes WHERE work=? AND parent IS ? AND deleted=0',
              [workId, parentFolderId],
            ).single['c']
            as int;
    if (proposedPosition < 0 || proposedPosition > visibleCount) {
      return '指定された配置位置（$proposedPosition）が現在のフォルダ内件数（0〜$visibleCount）の範囲外です。無言で末尾配置せず停止しました。';
    }
    return null;
  }

  bool _matchesExpectedAfterReferencesSnapshot({
    required _ReferenceRevisionSnapshot liveRefSnap,
    required String expectedReferencesJson,
    required AuthorProposalEventRecord event,
    required String liveBody,
  }) {
    if (liveRefSnap.toCanonicalJson() == expectedReferencesJson) {
      return true;
    }
    final expectedSnap = _ReferenceRevisionSnapshot.fromCanonicalJson(
      expectedReferencesJson,
    );
    if (jsonEncode(liveRefSnap.references) !=
        jsonEncode(expectedSnap.references)) {
      return false;
    }
    final normalizedExpectedDeco = normalizeHistoricalAiDecorationPayload(
      payload: expectedSnap.decorationPayload,
      resultBody: liveBody,
      operation: event.operation,
      beforeReferencesJson: event.beforeReferencesJson,
      selectedHunksJson: event.selectedHunksJson,
      beforeBodySha256: event.beforeBodySha256,
      afterBodySha256: event.afterBodySha256,
    );
    return liveRefSnap.decorationPayload == normalizedExpectedDeco;
  }

  _ReferenceRevisionSnapshot _captureRevisionReferencesSnapshot(
    String docId,
    int rev,
  ) {
    final rows = _db.select(
      'SELECT *, char(1)||name AS preserved_name, char(1)||quote AS preserved_quote FROM revision_reference WHERE doc=? AND rev=? ORDER BY id',
      [docId, rev],
    );
    final refs = <Map<String, Object?>>[
      for (final r in rows)
        {
          'id': r['id'],
          'name': r['preserved_name'] == null
              ? null
              : (r['preserved_name'] as String).substring(1),
          'target_doc': r['target_doc'],
          'target_anchor': r['target_anchor'],
          'start': r['start'],
          'end': r['end'],
          'quote': (r['preserved_quote'] as String).substring(1),
          'status': r['status'],
          if (isEditorProject) 'target_project': r['target_project'],
          if (isEditorProject) 'target_warning': r['target_warning'],
        },
    ];
    final deco = _db.select(
      'SELECT char(1)||payload AS preserved_payload FROM revision_decoration WHERE doc=? AND rev=?',
      [docId, rev],
    ).firstOrNull;
    return _ReferenceRevisionSnapshot(
      references: refs,
      decorationPayload: (deco?['preserved_payload'] as String?)?.substring(1),
    );
  }

  void _restoreRevisionReferencesSnapshotInTx(
    String docId,
    int rev,
    _ReferenceRevisionSnapshot snap,
  ) {
    if (snap.references.isNotEmpty) {
      final sql = isEditorProject
          ? '''INSERT INTO revision_reference(
                 doc,rev,id,name,target_doc,target_anchor,start,end,quote,status,target_project,target_warning
               ) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)'''
          : '''INSERT INTO revision_reference(
                 doc,rev,id,name,target_doc,target_anchor,start,end,quote,status
               ) VALUES(?,?,?,?,?,?,?,?,?,?)''';
      final stmt = _db.prepare(sql);
      try {
        for (final r in snap.references) {
          stmt.execute([
            docId,
            rev,
            r['id'],
            r['name'],
            r['target_doc'],
            r['target_anchor'],
            r['start'],
            r['end'],
            r['quote'],
            r['status'],
            if (isEditorProject) r['target_project'],
            if (isEditorProject) r['target_warning'],
          ]);
        }
      } finally {
        stmt.close();
      }
    }
    if (snap.decorationPayload != null) {
      final revRow = _db
          .select(
            'SELECT char(1)||body AS b FROM revisions WHERE doc=? AND rev=?',
            [docId, rev],
          )
          .firstOrNull;
      final targetBody = (revRow?['b'] as String?)?.substring(1);
      final validatedDeco = targetBody == null
          ? snap.decorationPayload
          : validateLegacyDecorationPayload(
              payload: snap.decorationPayload,
              body: targetBody,
            );
      _db.execute(
        'INSERT INTO revision_decoration(doc,rev,payload) VALUES(?,?,?)',
        [docId, rev, validatedDeco],
      );
    }
  }

  bool _verifySubmittedDigestInTx(Row cs, List<Row> proposals) {
    final stored = cs['submitted_digest'] as String?;
    if (stored == null || stored.isEmpty) return false;
    final entries = <Map<String, Object?>>[];
    for (final p in proposals) {
      final pid = p['id'] as String;
      final curVer = p['current_version'] as int;
      final vRows = _db.select(
        'SELECT * FROM ai_proposal_versions WHERE proposal_id=? AND version=?',
        [pid, curVer],
      );
      if (vRows.length != 1) return false;
      final v = vRows.single;
      final baseSha = v['base_body_sha256'] as String?;
      if (baseSha != null) {
        try {
          if (sha256OfUtf8(_loadAiBlob(baseSha)) != baseSha) return false;
        } catch (_) {
          return false;
        }
      }
      final propSha = v['proposed_body_sha256'] as String;
      try {
        if (sha256OfUtf8(_loadAiBlob(propSha)) != propSha) return false;
      } catch (_) {
        return false;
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
    // Match Stage 23 SqliteProposalStore._computeSubmittedDigestInTx exact
    // insertion-order JSON serialization.
    final recomputed = sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'digest_version': 1,
              'change_set_id': cs['id'],
              'work_id': cs['work_id'],
              'project_id': cs['project_id'],
              'generation': cs['generation'],
              'proposals': entries,
            }),
          ),
        )
        .toString();
    return recomputed == stored;
  }

  static ReviewNotice _classifyPreviewNotice(String msg) {
    const exact = <String, String>{
      '対象作品が存在しません。': 'work_missing',
      '対象作品がごみ箱へ移動されているため操作できません。': 'work_trashed',
      '対象フォルダが存在しません。': 'folder_missing',
      '対象文書が存在しません。': 'doc_missing',
      '対象ノードの所属作品または種別が一致しません。': 'node_work_kind_mismatch',
      '対象フォルダがごみ箱へ移動されています。': 'folder_trashed',
      '対象文書がごみ箱へ移動されています。': 'doc_trashed',
      'フォルダの親子関係に循環が検出されました。': 'folder_cycle',
      '祖先フォルダの整合性が不正です。': 'ancestor_invalid',
      '親または祖先フォルダがごみ箱へ移動されているため操作できません。': 'ancestor_trashed',
      '以前作成された文書の復元状態（deleted=1）が一致しません。': 'reuse_deleted_mismatch',
      '以前作成された文書の所属作品または種別が提案と一致しません。': 'reuse_work_kind_mismatch',
      '以前作成された文書の配置先フォルダが提案時の配置先から変更されているため再適用できません。':
          'reuse_parent_changed',
      '以前作成された文書のタイトルが変更されているため再適用できません。': 'reuse_title_changed',
      '以前作成された文書の本文が編集されているため、安全のため再適用を停止しました。': 'reuse_body_changed',
      '以前作成された文書に未確定の下書きがあるため再適用できません。': 'reuse_draft_exists',
      'IMEで日本語変換中です。変換を確定してから実行してください。': 'gui_composing',
      '保存処理が実行中です。完了してから再試行してください。': 'gui_saving',
      '対象文書で保存エラーが発生しています。エラーを解消してから実行してください。': 'gui_save_failed',
      '対象文書に未確定の復旧下書きがあります。保存または破棄してから実行してください。': 'gui_recovered_draft',
      '対象文書に未保存の編集内容があります。現在の原稿を保持するか、保存後に再確認してください。': 'gui_dirty',
      'エディタ上の本文とDB確定本文が一致しません。': 'gui_body_mismatch',
      'エディタ上の参照・アンカー情報がDB確定状態と一致しません。': 'gui_refs_mismatch',
    };
    if (exact[msg] case final code?) {
      return ReviewNotice(code, msg);
    }
    final posMatch = RegExp(
      r'^指定された配置位置（(-?\d+)）が現在のフォルダ内件数（0〜(\d+)）の範囲外です。',
    ).firstMatch(msg);
    if (posMatch != null) {
      return ReviewNotice('position_out_of_range', msg, {
        'position': posMatch.group(1)!,
        'maxCount': posMatch.group(2)!,
      });
    }
    final guiRevMatch = RegExp(
      r'^エディタの基準リビジョン（rev (\d+)）がDB最新（rev (\d+)）と一致しません。$',
    ).firstMatch(msg);
    if (guiRevMatch != null) {
      return ReviewNotice('gui_rev_mismatch', msg, {
        'editorRev': guiRevMatch.group(1)!,
        'dbRev': guiRevMatch.group(2)!,
      });
    }
    final tokenMatch = RegExp(r'安全上限（(\d+) トークン）').firstMatch(msg);
    if (tokenMatch != null) {
      return ReviewNotice('diff_tokens_exceeded', msg, {
        'limit': tokenMatch.group(1)!,
      });
    }
    final stepMatch = RegExp(r'安全上限（(\d+) ステップ）').firstMatch(msg);
    if (stepMatch != null) {
      return ReviewNotice('diff_steps_exceeded', msg, {
        'limit': stepMatch.group(1)!,
      });
    }
    if (RegExp(r'^イベント (.+) の所属変更セットまたは提案IDが一致しません。$').firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_event_scope_mismatch', msg, {
        'eventId': m.group(1)!,
      });
    }
    if (RegExp(
          r'^イベント (.+) が存在しないまたは後続のイベント (.+) を参照しています。$',
        ).firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_event_target_missing', msg, {
        'eventId': m.group(1)!,
        'targetEventId': m.group(2)!,
      });
    }
    if (RegExp(r'^conflict_blocked イベント (.+) の outcome が不正です。$').firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_conflict_outcome_invalid', msg, {
        'eventId': m.group(1)!,
      });
    }
    if (RegExp(
          r'^イベント (.+) \(([^)]+)\) が不正な状態 ([^\s]+) から実行されています。$',
        ).firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_invalid_transition', msg, {
        'eventId': m.group(1)!,
        'operation': m.group(2)!,
        'state': m.group(3)!,
      });
    }
    if (RegExp(r'^イベント (.+) \(undo\) の状態または対象イベントが整合しません。$').firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_undo_mismatch', msg, {
        'eventId': m.group(1)!,
      });
    }
    if (RegExp(r'^イベント (.+) \(redo\) の状態または対象イベントが整合しません。$').firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_redo_mismatch', msg, {
        'eventId': m.group(1)!,
      });
    }
    if (RegExp(
          r'^イベント (.+) \(confirm\) の対象イベントが最新と一致しません。$',
        ).firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_confirm_target_mismatch', msg, {
        'eventId': m.group(1)!,
      });
    }
    if (RegExp(
          r'^イベント (.+) \(unconfirm\) の対象イベントが最新と一致しません。$',
        ).firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_unconfirm_target_mismatch', msg, {
        'eventId': m.group(1)!,
      });
    }
    if (RegExp(r'^未知の操作種別です: (.+)$').firstMatch(msg) case final m?) {
      return ReviewNotice('history_unknown_operation', msg, {
        'operation': m.group(1)!,
      });
    }
    if (RegExp(r'^イベント0件の提案 (.+) に非pendingの状態行が存在します。$').firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_non_pending_without_events', msg, {
        'proposalId': m.group(1)!,
      });
    }
    if (RegExp(
          r'^提案 (.+) の状態投影テーブルがイベント履歴の再構築結果と一致しません。$',
        ).firstMatch(msg)
        case final m?) {
      return ReviewNotice('history_projection_mismatch', msg, {
        'proposalId': m.group(1)!,
      });
    }
    return ReviewNotice('raw', msg);
  }

  static String _summarizeChangeSetAuthorState({
    required String status,
    required bool digestValid,
    required int total,
    required Map<AuthorProposalState, int> counts,
    required bool hasConflict,
  }) {
    if (status != 'submitted') return '作業中（適用不可）';
    if (!digestValid) return 'ダイジェスト不一致（操作停止）';
    if (hasConflict) return '競合あり（確認が必要）';
    if (total == 0) return '提案なし';
    final confirmed =
        (counts[AuthorProposalState.appliedConfirmed] ?? 0) +
        (counts[AuthorProposalState.rejectedConfirmed] ?? 0);
    if (confirmed == total) return '全件確定済み';
    final pending = counts[AuthorProposalState.pending] ?? 0;
    if (pending == total) return '未判断';
    return '処理中（確定 $confirmed/$total）';
  }

  static String _canonicalHash(Object? value) {
    Object? normalize(Object? v) {
      if (v is Map) {
        final keys = v.keys.map((k) => k.toString()).toList()..sort();
        return {for (final k in keys) k: normalize(v[k])};
      }
      if (v is List) {
        return [for (final e in v) normalize(e)];
      }
      return v;
    }

    return sha256.convert(utf8.encode(jsonEncode(normalize(value)))).toString();
  }
}

class _PreparedApplyPlan {
  const _PreparedApplyPlan({
    required this.requestId,
    required this.payloadSha,
    required this.changeSetId,
    required this.proposalId,
    required this.proposalVersion,
    required this.workId,
    required this.isCreateDocument,
    required this.targetDocumentId,
    required this.parentFolderId,
    required this.proposedPosition,
    required this.proposedTitle,
    required this.resultBody,
    required this.resultBodySha256,
    required this.beforeRevision,
    required this.beforeBody,
    required this.beforeBodyIsNull,
    required this.beforeRefSnapshot,
    required this.transformedReferences,
    required this.transformedDecorationPayload,
    required this.selectedHunksJson,
    required this.operation,
    required this.reuseExistingCreatedId,
  });

  final String requestId;
  final String payloadSha;
  final String changeSetId;
  final String proposalId;
  final int proposalVersion;
  final String workId;
  final bool isCreateDocument;
  final String? targetDocumentId;
  final String? parentFolderId;
  final int? proposedPosition;
  final String? proposedTitle;
  final String resultBody;
  final String resultBodySha256;
  final int? beforeRevision;
  final String? beforeBody;
  final bool beforeBodyIsNull;
  final _ReferenceRevisionSnapshot? beforeRefSnapshot;
  final List<ManuscriptReference> transformedReferences;
  final String? transformedDecorationPayload;
  final String? selectedHunksJson;
  final String operation;
  final bool reuseExistingCreatedId;
}

class _ReferenceRevisionSnapshot {
  const _ReferenceRevisionSnapshot({
    required this.references,
    required this.decorationPayload,
  });

  final List<Map<String, Object?>> references;
  final String? decorationPayload;

  String toCanonicalJson() => jsonEncode({
    'references': references,
    'decoration_payload': decorationPayload,
  });

  static _ReferenceRevisionSnapshot fromCanonicalJson(String raw) {
    final decoded = jsonDecode(raw) as Map<String, Object?>;
    final list = (decoded['references'] as List)
        .map((e) => Map<String, Object?>.from(e as Map))
        .toList();
    return _ReferenceRevisionSnapshot(
      references: list,
      decorationPayload: decoded['decoration_payload'] as String?,
    );
  }
}
