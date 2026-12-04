import 'dart:convert';

// The bundled Material library is available in the pinned offline Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_l10n.dart';
import 'author_diff.dart';
import 'author_review_preview.dart';
import 'author_review_service.dart';
import 'store.dart';

typedef GuiSnapshotsProvider = Map<String, GuiDocumentSnapshot> Function();
typedef AuthorCommitHandler = void Function(List<AuthorActionResult> results);

/// Author-only GUI screen for reviewing AI change sets, inspecting diffs,
/// selecting hunks for partial adoption, applying, undoing, redoing,
/// rejecting, confirming, and viewing persistent author decision history.
class AuthorReviewScreen extends StatefulWidget {
  const AuthorReviewScreen({
    required this.store,
    required this.captureGuiSnapshots,
    required this.onAuthorCommitted,
    this.workId,
    super.key,
  });

  final Store store;
  final String? workId;
  final GuiSnapshotsProvider captureGuiSnapshots;
  final AuthorCommitHandler onAuthorCommitted;

  @override
  State<AuthorReviewScreen> createState() => _AuthorReviewScreenState();
}

class _AuthorReviewScreenState extends State<AuthorReviewScreen>
    with SingleTickerProviderStateMixin {
  late final AuthorReviewService _service = AuthorReviewService(widget.store);
  late final TabController _tabController = TabController(
    length: 3,
    vsync: this,
  );

  List<AuthorChangeSetListItem> _changeSets = const [];
  String? _selectedChangeSetId;
  AuthorChangeSetDetail? _changeSetDetail;
  String? _selectedProposalId;
  AuthorProposalPreview? _preview;
  Set<String> _selectedHunkIds = {};
  int? _rangeAnchorIndex;
  String? _highlightedHunkId;
  int _previewJumpNonce = 0;
  bool _busy = false;
  String? _bannerMessage;
  bool _bannerIsError = false;

  @override
  void initState() {
    super.initState();
    _reloadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _reloadAll({bool preserveSelection = true}) {
    final sets = _service.listChangeSets(workId: widget.workId);
    String? nextCsId = preserveSelection ? _selectedChangeSetId : null;
    if (nextCsId == null || !sets.any((e) => e.changeSetId == nextCsId)) {
      nextCsId =
          sets.where((e) => e.isSubmitted).firstOrNull?.changeSetId ??
          sets.firstOrNull?.changeSetId;
    }

    AuthorChangeSetDetail? detail;
    String? nextProposalId = preserveSelection ? _selectedProposalId : null;
    if (nextCsId != null) {
      detail = _service.inspectChangeSet(nextCsId);
      if (nextProposalId == null ||
          !detail.proposals.any((e) => e.proposalId == nextProposalId)) {
        nextProposalId = detail.proposals.firstOrNull?.proposalId;
      }
    } else {
      nextProposalId = null;
    }

    setState(() {
      _changeSets = sets;
      _selectedChangeSetId = nextCsId;
      _changeSetDetail = detail;
      _selectedProposalId = nextProposalId;
      _rangeAnchorIndex = null;
    });

    if (nextProposalId != null) {
      _refreshPreview(nextProposalId, resetHunks: !preserveSelection);
    } else {
      setState(() {
        _preview = null;
        _selectedHunkIds = {};
      });
    }
  }

  void _refreshPreview(String proposalId, {bool resetHunks = true}) {
    final snapshots = widget.captureGuiSnapshots();
    final proposal = _changeSetDetail?.proposals
        .where((e) => e.proposalId == proposalId)
        .firstOrNull;
    final targetDocId = proposal?.targetDocumentId;
    final snap = targetDocId == null ? null : snapshots[targetDocId];

    final initialPreview = _service.previewProposal(
      proposalId,
      selectedHunkIds: resetHunks ? null : _selectedHunkIds,
      guiSnapshot: snap,
    );

    Set<String> nextSelected;
    if (resetHunks) {
      // Restore previously selected hunk IDs if recorded, otherwise select all.
      final savedIds = _extractSavedHunkIds(
        initialPreview.proposal.authorState.selectedHunksJson,
      );
      final validIds = {
        if (initialPreview.diff != null)
          for (final h in initialPreview.diff!.hunks) h.hunkId,
      };
      if (savedIds != null &&
          savedIds.isNotEmpty &&
          savedIds.every(validIds.contains)) {
        nextSelected = savedIds;
      } else {
        nextSelected = validIds;
      }
    } else {
      nextSelected = _selectedHunkIds;
    }

    final finalPreview =
        resetHunks &&
            initialPreview.diff != null &&
            nextSelected.length != initialPreview.diff!.hunks.length &&
            nextSelected.isNotEmpty
        ? _service.previewProposal(
            proposalId,
            selectedHunkIds: nextSelected,
            guiSnapshot: snap,
          )
        : initialPreview;

    setState(() {
      _preview = finalPreview;
      _selectedHunkIds = nextSelected;
    });
  }

  Set<String>? _extractSavedHunkIds(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return null;
    try {
      final decoded = jsonDecode(rawJson) as Map<String, Object?>;
      final list = decoded['selected_hunks'] as List?;
      if (list == null) return null;
      return {
        for (final item in list)
          if (item is Map && item['hunk_id'] is String)
            item['hunk_id'] as String,
      };
    } catch (_) {
      return null;
    }
  }

  void _selectChangeSet(String csId) {
    final detail = _service.inspectChangeSet(csId);
    final firstProp = detail.proposals.firstOrNull?.proposalId;
    setState(() {
      _selectedChangeSetId = csId;
      _changeSetDetail = detail;
      _selectedProposalId = firstProp;
      _rangeAnchorIndex = null;
      _highlightedHunkId = null;
      _bannerMessage = null;
    });
    if (firstProp != null) {
      _refreshPreview(firstProp, resetHunks: true);
    } else {
      setState(() {
        _preview = null;
        _selectedHunkIds = {};
      });
    }
  }

  void _selectProposal(String proposalId) {
    setState(() {
      _selectedProposalId = proposalId;
      _rangeAnchorIndex = null;
      _highlightedHunkId = null;
      _bannerMessage = null;
    });
    _refreshPreview(proposalId, resetHunks: true);
  }

  void _jumpToHunkInPreview(AuthorDiffHunk hunk) {
    setState(() {
      _highlightedHunkId = hunk.hunkId;
      _previewJumpNonce++;
    });
    _tabController.animateTo(1);
  }

  PreviewHunkRange? _resolveHighlightRange(AuthorProposalPreview preview) {
    final hunkId = _highlightedHunkId;
    if (hunkId == null) return null;
    final build = preview.buildResult;
    if (build != null) {
      return build.hunkRanges[hunkId];
    }
    final diff = preview.diff;
    if (diff != null) {
      return computeUnselectedPreviewHunkRanges(diff)[hunkId];
    }
    return null;
  }

  void _toggleHunk(AuthorDiffHunk hunk, bool selected) {
    final next = {..._selectedHunkIds};
    if (selected) {
      next.add(hunk.hunkId);
    } else {
      next.remove(hunk.hunkId);
    }
    setState(() {
      _selectedHunkIds = next;
      _rangeAnchorIndex = hunk.index;
    });
    if (_selectedProposalId != null) {
      _refreshPreview(_selectedProposalId!, resetHunks: false);
    }
  }

  void _selectRangeTo(AuthorDiffHunk hunk) {
    final diff = _preview?.diff;
    if (diff == null) return;
    final anchor = _rangeAnchorIndex ?? 0;
    final low = anchor < hunk.index ? anchor : hunk.index;
    final high = anchor > hunk.index ? anchor : hunk.index;
    final next = {..._selectedHunkIds};
    for (final h in diff.hunks) {
      if (h.index >= low && h.index <= high) {
        next.add(h.hunkId);
      }
    }
    setState(() {
      _selectedHunkIds = next;
      _rangeAnchorIndex = hunk.index;
    });
    if (_selectedProposalId != null) {
      _refreshPreview(_selectedProposalId!, resetHunks: false);
    }
  }

  void _selectAllHunks(bool selectAll) {
    final diff = _preview?.diff;
    if (diff == null) return;
    setState(() {
      _selectedHunkIds = selectAll
          ? {for (final h in diff.hunks) h.hunkId}
          : {};
    });
    if (_selectedProposalId != null) {
      _refreshPreview(_selectedProposalId!, resetHunks: false);
    }
  }

  Future<void> _runAuthorAction(
    Future<List<AuthorActionResult>> Function() action, {
    required String successMessage,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _bannerMessage = null;
      _bannerIsError = false;
    });
    try {
      final results = await action();
      widget.onAuthorCommitted(results);
      _reloadAll(preserveSelection: true);
      if (mounted) {
        setState(() {
          _bannerMessage = successMessage;
          _bannerIsError = false;
        });
      }
    } on AuthorReviewException catch (e) {
      // Record conflict audit event outside the rolled-back transaction if applicable.
      if (_selectedProposalId != null &&
          (e.code.contains('CONFLICT') || e.code == 'IME_COMPOSING')) {
        try {
          _service.recordConflictBlocked(
            proposalId: _selectedProposalId!,
            conflictCode: e.code,
            message: e.message,
          );
        } catch (_) {}
      }
      _reloadAll(preserveSelection: true);
      if (mounted) {
        setState(() {
          _bannerMessage = e.message;
          _bannerIsError = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _bannerMessage = l10nOf(context).reviewOperationError('$e');
          _bannerIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmDialog({
    required String title,
    required String content,
    required String confirmLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10nOf(ctx).commonCancelAction),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<String?> _askReasonDialog(String title, String hint) async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (ctx) {
          final l10n = l10nOf(ctx);
          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: l10n.reviewReasonOptional,
                hintText: hint,
              ),
              maxLines: 3,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.commonCancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, controller.text.trim()),
                child: Text(l10n.commonExecute),
              ),
            ],
          );
        },
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _onApply({required bool fullApply}) async {
    final l10n = l10nOf(context);
    final preview = _preview;
    if (preview == null) return;
    final proposal = preview.proposal;

    if (preview.warningNotices.isNotEmpty ||
        preview.exchangeCapacityNotice != null) {
      final notes = [
        for (final n in preview.warningNotices) _localizeNotice(l10n, n),
        if (preview.exchangeCapacityNotice case final cap?)
          _localizeNotice(l10n, cap),
      ].join('\n');
      final ok = await _confirmDialog(
        title: fullApply
            ? l10n.reviewConfirmFullApplyTitle
            : l10n.reviewConfirmPartialApplyTitle,
        content: l10n.reviewConfirmApplyBody(notes),
        confirmLabel: l10n.reviewConfirmApplyButton,
      );
      if (!ok) return;
    }

    final selectedIds = proposal.isCreateDocument
        ? null
        : fullApply
        ? {
            for (final h in preview.diff?.hunks ?? const <AuthorDiffHunk>[])
              h.hunkId,
          }
        : _selectedHunkIds;

    await _runAuthorAction(
      () async => [
        _service.applyProposal(
          proposalId: proposal.proposalId,
          requestId: 'gui-apply-${newId()}',
          expectedEffectiveEventId: proposal.authorState.lastEffectiveEventId,
          selectedHunkIds: selectedIds,
          guiSnapshots: widget.captureGuiSnapshots(),
        ),
      ],
      successMessage: proposal.isCreateDocument
          ? l10n.reviewCreateDocSuccess(proposal.displayTitle)
          : fullApply
          ? l10n.reviewFullApplySuccess(proposal.displayTitle)
          : l10n.reviewPartialApplySuccess(
              selectedIds?.length ?? 0,
              proposal.displayTitle,
            ),
    );
  }

  Future<void> _onBatchApply() async {
    final l10n = l10nOf(context);
    final detail = _changeSetDetail;
    if (detail == null || !detail.item.isSubmitted) return;
    final pendingProposals = [
      for (final p in detail.proposals)
        if (p.authorState.state == AuthorProposalState.pending ||
            p.authorState.state == AuthorProposalState.undoneUnconfirmed)
          p,
    ];
    if (pendingProposals.isEmpty) return;
    final ok = await _confirmDialog(
      title: l10n.reviewBatchApplyTitle,
      content: l10n.reviewBatchApplyBody(pendingProposals.length),
      confirmLabel: l10n.reviewBatchApplyConfirm,
    );
    if (!ok) return;

    await _runAuthorAction(
      () async => _service.applyChangeSetBatch(
        proposalIds: [for (final p in pendingProposals) p.proposalId],
        requestIdPrefix: 'gui-batch-${newId()}',
        expectedEffectiveEventIds: {
          for (final p in pendingProposals)
            p.proposalId: p.authorState.lastEffectiveEventId,
        },
        guiSnapshots: widget.captureGuiSnapshots(),
      ),
      successMessage: l10n.reviewBatchApplySuccess(pendingProposals.length),
    );
  }

  Future<void> _onReject() async {
    final l10n = l10nOf(context);
    final proposal = _preview?.proposal;
    if (proposal == null) return;
    final reason = await _askReasonDialog(
      l10n.reviewRejectTitle,
      l10n.reviewRejectHint,
    );
    if (reason == null) return;

    await _runAuthorAction(
      () async => [
        _service.rejectProposal(
          proposalId: proposal.proposalId,
          requestId: 'gui-reject-${newId()}',
          expectedEffectiveEventId: proposal.authorState.lastEffectiveEventId,
          reason: reason.isEmpty ? null : reason,
        ),
      ],
      successMessage: l10n.reviewRejectSuccess(proposal.displayTitle),
    );
  }

  Future<void> _onUndo() async {
    final l10n = l10nOf(context);
    final proposal = _preview?.proposal;
    final targetEventId = proposal?.authorState.lastAppliedEventId;
    if (proposal == null || targetEventId == null) return;

    await _runAuthorAction(
      () async => [
        _service.undoProposal(
          proposalId: proposal.proposalId,
          requestId: 'gui-undo-${newId()}',
          targetEventId: targetEventId,
          guiSnapshots: widget.captureGuiSnapshots(),
        ),
      ],
      successMessage: l10n.reviewUndoSuccess(proposal.displayTitle),
    );
  }

  Future<void> _onRedo() async {
    final l10n = l10nOf(context);
    final proposal = _preview?.proposal;
    final targetEventId = proposal?.authorState.lastEffectiveEventId;
    if (proposal == null || targetEventId == null) return;

    await _runAuthorAction(
      () async => [
        _service.redoProposal(
          proposalId: proposal.proposalId,
          requestId: 'gui-redo-${newId()}',
          targetEventId: targetEventId,
          guiSnapshots: widget.captureGuiSnapshots(),
        ),
      ],
      successMessage: l10n.reviewRedoSuccess(proposal.displayTitle),
    );
  }

  Future<void> _onConfirm() async {
    final l10n = l10nOf(context);
    final proposal = _preview?.proposal;
    final targetEventId = proposal?.authorState.lastEffectiveEventId;
    if (proposal == null || targetEventId == null) return;

    await _runAuthorAction(
      () async => [
        _service.confirmDecision(
          proposalId: proposal.proposalId,
          requestId: 'gui-confirm-${newId()}',
          targetEventId: targetEventId,
        ),
      ],
      successMessage: l10n.reviewConfirmDecisionSuccess(proposal.displayTitle),
    );
  }

  Future<void> _onUnconfirm() async {
    final l10n = l10nOf(context);
    final proposal = _preview?.proposal;
    final targetEventId = proposal?.authorState.lastEffectiveEventId;
    if (proposal == null || targetEventId == null) return;
    final ok = await _confirmDialog(
      title: l10n.reviewUnconfirmTitle,
      content: l10n.reviewUnconfirmBody,
      confirmLabel: l10n.reviewUnconfirmConfirm,
    );
    if (!ok) return;

    await _runAuthorAction(
      () async => [
        _service.unconfirmDecision(
          proposalId: proposal.proposalId,
          requestId: 'gui-unconfirm-${newId()}',
          targetEventId: targetEventId,
        ),
      ],
      successMessage: l10n.reviewUnconfirmSuccess,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reviewScreenTitle),
        actions: [
          IconButton(
            tooltip: l10n.reviewRefreshTooltip,
            onPressed: _busy ? null : () => _reloadAll(preserveSelection: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_bannerMessage != null)
            MaterialBanner(
              backgroundColor: _bannerIsError
                  ? scheme.errorContainer
                  : scheme.secondaryContainer,
              content: Text(
                _bannerMessage!,
                style: TextStyle(
                  color: _bannerIsError
                      ? scheme.onErrorContainer
                      : scheme.onSecondaryContainer,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => setState(() => _bannerMessage = null),
                  child: Text(l10n.commonClose),
                ),
              ],
            ),
          Expanded(
            child: _changeSets.isEmpty
                ? Center(child: Text(l10n.reviewEmptyMessage))
                : LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < 680) {
                        return Column(
                          children: [
                            SizedBox(
                              height: (constraints.maxHeight * 0.30).clamp(
                                150.0,
                                240.0,
                              ),
                              child: _buildLeftPane(l10n, scheme),
                            ),
                            const Divider(height: 1),
                            Expanded(child: _buildRightPane(l10n, scheme)),
                          ],
                        );
                      }
                      final leftWidth = constraints.maxWidth < 900
                          ? (constraints.maxWidth * 0.36).clamp(240.0, 320.0)
                          : 340.0;
                      return Row(
                        children: [
                          SizedBox(
                            width: leftWidth,
                            child: _buildLeftPane(l10n, scheme),
                          ),
                          const VerticalDivider(width: 1),
                          Expanded(child: _buildRightPane(l10n, scheme)),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftPane(AppLocalizations l10n, ColorScheme scheme) {
    final detail = _changeSetDetail;
    final pendingCount =
        detail?.proposals
            .where(
              (p) =>
                  p.authorState.state == AuthorProposalState.pending ||
                  p.authorState.state == AuthorProposalState.undoneUnconfirmed,
            )
            .length ??
        0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Text(
            l10n.reviewChangeSetListHeader(_changeSets.length),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _changeSets.length,
            itemBuilder: (context, index) {
              final cs = _changeSets[index];
              final selected = cs.changeSetId == _selectedChangeSetId;
              return ListTile(
                dense: true,
                selected: selected,
                selectedTileColor: scheme.primaryContainer.withValues(
                  alpha: 0.45,
                ),
                onTap: _busy ? null : () => _selectChangeSet(cs.changeSetId),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        cs.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (!cs.isSubmitted)
                      Chip(
                        label: Text(
                          l10n.reviewChangeSetDrafting,
                          style: const TextStyle(fontSize: 10),
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      ),
                    if (cs.hasConflict)
                      Icon(Icons.warning_amber, size: 16, color: scheme.error),
                  ],
                ),
                subtitle: Text(
                  '${cs.workName} · ${cs.agentName}\n'
                  '${l10n.reviewChangeSetMeta(cs.createProposalCount, cs.editProposalCount, _changeSetSummaryLabel(l10n, cs))}'
                  '${cs.submittedAt != null ? l10n.reviewSubmittedAt(_shortTime(cs.submittedAt!)) : ''}'
                  '${cs.lastAuthorActionAt != null ? l10n.reviewLastActionAt(_shortTime(cs.lastAuthorActionAt!)) : ''}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.reviewProposalListHeader(detail?.proposals.length ?? 0),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (detail != null &&
                  detail.item.isSubmitted &&
                  detail.item.submittedDigestValid &&
                  pendingCount > 1)
                FilledButton.tonal(
                  onPressed: _busy ? null : _onBatchApply,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(l10n.reviewBatchApplyButton(pendingCount)),
                ),
            ],
          ),
        ),
        Expanded(
          child: detail == null
              ? const SizedBox.shrink()
              : ListView.builder(
                  itemCount: detail.proposals.length,
                  itemBuilder: (context, index) {
                    final p = detail.proposals[index];
                    final selected = p.proposalId == _selectedProposalId;
                    return ListTile(
                      dense: true,
                      selected: selected,
                      selectedTileColor: scheme.secondaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      onTap: _busy ? null : () => _selectProposal(p.proposalId),
                      leading: Icon(
                        p.isCreateDocument
                            ? Icons.note_add_outlined
                            : Icons.edit_document,
                        size: 18,
                      ),
                      title: Text(
                        p.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${p.isCreateDocument ? l10n.reviewKindCreateDoc : l10n.reviewKindEditDoc} · ${_proposalStateLabel(l10n, p.authorState.state)}'
                        '${p.authorState.hasActiveConflict ? l10n.reviewConflictTag : ''}',
                        style: TextStyle(
                          fontSize: 11,
                          color: p.authorState.hasActiveConflict
                              ? scheme.error
                              : null,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildRightPane(AppLocalizations l10n, ColorScheme scheme) {
    final preview = _preview;
    if (preview == null) {
      return Center(child: Text(l10n.reviewSelectProposalPrompt));
    }
    final proposal = preview.proposal;
    final state = proposal.authorState.state;
    final isSubmitted = _changeSetDetail?.item.isSubmitted ?? false;
    final canApply =
        isSubmitted &&
        !preview.hasConflicts &&
        (state == AuthorProposalState.pending ||
            state == AuthorProposalState.undoneUnconfirmed ||
            state == AuthorProposalState.rejectedUnconfirmed);
    final canReject =
        isSubmitted &&
        (state == AuthorProposalState.pending ||
            state == AuthorProposalState.undoneUnconfirmed);
    final canUndo = state == AuthorProposalState.appliedUnconfirmed;
    final canRedo =
        state == AuthorProposalState.undoneUnconfirmed &&
        proposal.events.isNotEmpty &&
        proposal.events.lastWhere((e) => e.outcome == 'success').operation ==
            'undo';
    final canConfirm =
        state == AuthorProposalState.appliedUnconfirmed ||
        state == AuthorProposalState.rejectedUnconfirmed;
    final canUnconfirm =
        state == AuthorProposalState.appliedConfirmed ||
        state == AuthorProposalState.rejectedConfirmed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 160),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      proposal.displayTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  Chip(label: Text(_proposalStateLabel(l10n, state))),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                l10n.reviewRationale(proposal.rationale),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  if (proposal.isCreateDocument)
                    Text(
                      l10n.reviewPlacement(
                        proposal.parentFolderName ?? l10n.commonWorkRoot,
                        proposal.proposedPosition != null
                            ? '#${proposal.proposedPosition}'
                            : l10n.reviewPositionTail,
                      ),
                      style: const TextStyle(fontSize: 12),
                    )
                  else ...[
                    Text(
                      l10n.reviewRevisionCompare(
                        '${proposal.baseCommittedRevision ?? '-'}',
                        '${preview.currentDbRevision ?? '-'}',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (proposal.baseBodySha256 != null)
                      Text(
                        l10n.reviewBaseSha(
                          proposal.baseBodySha256!.substring(0, 12),
                        ),
                        style: const TextStyle(fontSize: 12),
                      ),
                  ],
                  Text(
                    l10n.reviewProposedSha(
                      proposal.proposedBodySha256.substring(0, 12),
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              if (preview.conflictNotices.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    l10n.reviewConflictBanner(
                      preview.conflictNotices
                          .map((n) => _localizeNotice(l10n, n))
                          .join('\n'),
                    ),
                    style: TextStyle(
                      color: scheme.onErrorContainer,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
              if (preview.warningNotices.isNotEmpty ||
                  preview.exchangeCapacityNotice != null) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    [
                      for (final n in preview.warningNotices)
                        _localizeNotice(l10n, n),
                      if (preview.exchangeCapacityNotice case final cap?)
                        _localizeNotice(l10n, cap),
                    ].join('\n'),
                    style: TextStyle(
                      color: scheme.onTertiaryContainer,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        ),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: l10n.reviewTabDiff),
            Tab(text: l10n.reviewTabPreview),
            Tab(text: l10n.reviewTabHistory),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildDiffTab(l10n, preview, scheme),
              _buildPreviewTab(l10n, preview, scheme),
              _buildHistoryTab(l10n, proposal),
            ],
          ),
        ),
        const Divider(height: 1),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 112),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!proposal.isCreateDocument &&
                  preview.diff != null &&
                  preview.diff!.hunks.isNotEmpty)
                FilledButton.icon(
                  onPressed:
                      _busy ||
                          !canApply ||
                          _selectedHunkIds.isEmpty ||
                          (!preview.diff!.partialApplySupported &&
                              _selectedHunkIds.length !=
                                  preview.diff!.hunks.length)
                      ? null
                      : () => _onApply(
                          fullApply:
                              _selectedHunkIds.length ==
                              preview.diff!.hunks.length,
                        ),
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(
                    _selectedHunkIds.length == preview.diff!.hunks.length
                        ? l10n.reviewApplyAllButton
                        : l10n.reviewApplySelectedButton(
                            _selectedHunkIds.length,
                            preview.diff!.hunks.length,
                          ),
                  ),
                ),
              if (proposal.isCreateDocument)
                FilledButton.icon(
                  onPressed: _busy || !canApply
                      ? null
                      : () => _onApply(fullApply: true),
                  icon: const Icon(Icons.note_add),
                  label: Text(l10n.reviewRegisterNewDocButton),
                ),
              if (!proposal.isCreateDocument &&
                  preview.diff != null &&
                  preview.diff!.hunks.isNotEmpty &&
                  _selectedHunkIds.length != preview.diff!.hunks.length)
                OutlinedButton(
                  onPressed: _busy || !canApply
                      ? null
                      : () => _onApply(fullApply: true),
                  child: Text(l10n.reviewApplyAllButton),
                ),
              OutlinedButton.icon(
                onPressed: _busy || !canReject ? null : _onReject,
                icon: const Icon(Icons.block),
                label: Text(l10n.reviewRejectButton),
              ),
              OutlinedButton.icon(
                onPressed: _busy || !canUndo ? null : _onUndo,
                icon: const Icon(Icons.undo),
                label: Text(l10n.reviewUndoButton),
              ),
              OutlinedButton.icon(
                onPressed: _busy || !canRedo ? null : _onRedo,
                icon: const Icon(Icons.redo),
                label: Text(l10n.reviewRedoButton),
              ),
              FilledButton.tonalIcon(
                onPressed: _busy || !canConfirm ? null : _onConfirm,
                icon: const Icon(Icons.verified_outlined),
                label: Text(l10n.reviewConfirmButton),
              ),
              if (canUnconfirm)
                TextButton.icon(
                  onPressed: _busy ? null : _onUnconfirm,
                  icon: const Icon(Icons.history),
                  label: Text(l10n.reviewUnconfirmButton),
                ),
            ],
          ),
        ),
        ),
      ],
    );
  }

  Widget _buildDiffTab(
    AppLocalizations l10n,
    AuthorProposalPreview preview,
    ColorScheme scheme,
  ) {
    if (preview.proposal.isCreateDocument) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.reviewNewDocTitle(preview.proposal.proposedTitle ?? ''),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            SelectableText(preview.proposedBody),
          ],
        ),
      );
    }

    final diff = preview.diff;
    if (diff == null || !diff.hasChanges) {
      return Center(child: Text(l10n.reviewNoDiff));
    }

    final unselectedCount = diff.hunks.length - _selectedHunkIds.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: _busy || !diff.partialApplySupported
                    ? null
                    : () => _selectAllHunks(true),
                child: Text(l10n.reviewSelectAllHunks),
              ),
              TextButton(
                onPressed: _busy || !diff.partialApplySupported
                    ? null
                    : () => _selectAllHunks(false),
                child: Text(l10n.reviewClearAllHunks),
              ),
              Text(
                l10n.reviewSelectionSummary(
                  _selectedHunkIds.length,
                  diff.hunks.length,
                  unselectedCount,
                ),
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            key: const ValueKey('diff-hunks-list'),
            padding: const EdgeInsets.all(12),
            itemCount: diff.hunks.length,
            itemBuilder: (context, index) {
              final hunk = diff.hunks[index];
              final isSelected = _selectedHunkIds.contains(hunk.hunkId);
              final kindLabel = switch (hunk.kind) {
                DiffHunkKind.insert => l10n.reviewHunkKindInsert,
                DiffHunkKind.delete => l10n.reviewHunkKindDelete,
                DiffHunkKind.replace => l10n.reviewHunkKindReplace,
              };
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Checkbox(
                            key: ValueKey('hunk-checkbox-${hunk.index}'),
                            value: isSelected,
                            onChanged: _busy || !diff.partialApplySupported
                                ? null
                                : (v) => _toggleHunk(hunk, v ?? false),
                          ),
                          Text(
                            l10n.reviewHunkHeader(
                              hunk.baseLineEnd,
                              kindLabel,
                              hunk.index + 1,
                              hunk.baseLineStart,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (diff.partialApplySupported &&
                              _rangeAnchorIndex != null &&
                              _rangeAnchorIndex != hunk.index)
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _selectRangeTo(hunk),
                              child: Text(l10n.reviewSelectRangeToHere),
                            ),
                          TextButton.icon(
                            key: ValueKey('hunk-jump-${hunk.index}'),
                            onPressed: _busy
                                ? null
                                : () => _jumpToHunkInPreview(hunk),
                            icon: const Icon(Icons.my_location, size: 16),
                            label: Text(l10n.reviewJumpToPreview),
                          ),
                          Chip(
                            label: Text(
                              isSelected
                                  ? l10n.reviewChipAdopted
                                  : l10n.reviewChipKeepOriginal,
                              style: const TextStyle(fontSize: 11),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      if (hunk.contextBefore.isNotEmpty)
                        Text(
                          hunk.contextBefore.trimRight(),
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (hunk.baseText.isNotEmpty)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.all(6),
                          color: Colors.red.withValues(alpha: 0.12),
                          child: SelectableText(
                            '- ${_visualizeNewlines(hunk.baseText)}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      if (hunk.proposedText.isNotEmpty)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.all(6),
                          color: Colors.green.withValues(alpha: 0.12),
                          child: SelectableText(
                            '+ ${_visualizeNewlines(hunk.proposedText)}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      if (hunk.inlineSegments.isNotEmpty &&
                          hunk.kind == DiffHunkKind.replace) ...[
                        const SizedBox(height: 4),
                        RichText(
                          text: TextSpan(
                            style: DefaultTextStyle.of(
                              context,
                            ).style.copyWith(fontSize: 12),
                            children: [
                              TextSpan(
                                text: l10n.reviewInlineDiffPrefix,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              for (final seg in hunk.inlineSegments)
                                TextSpan(
                                  text: seg.text,
                                  style: switch (seg.kind) {
                                    InlineSegmentKind.equal => null,
                                    InlineSegmentKind.delete => TextStyle(
                                      backgroundColor: Colors.red.withValues(
                                        alpha: 0.22,
                                      ),
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                    InlineSegmentKind.insert => TextStyle(
                                      backgroundColor: Colors.green.withValues(
                                        alpha: 0.25,
                                      ),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (hunk.contextAfter.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            hunk.contextAfter.trimLeft(),
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewTab(
    AppLocalizations l10n,
    AuthorProposalPreview preview,
    ColorScheme scheme,
  ) {
    final build = preview.buildResult;
    if (preview.proposal.isCreateDocument) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.reviewNewDocTitle(preview.proposal.proposedTitle ?? ''),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: AuthorReviewPreview(
                key: ValueKey(
                  'author-review-preview-create-${preview.proposal.proposalId}',
                ),
                body: preview.proposedBody,
              ),
            ),
          ],
        ),
      );
    }

    final activeRange = _resolveHighlightRange(preview);
    if (build == null) {
      final diff = preview.diff;
      if (diff == null) {
        return Center(child: Text(l10n.reviewSelectAtLeastOne));
      }
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.reviewAllUnselectedNotice,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: AuthorReviewPreview(
                key: ValueKey(
                  'author-review-preview-${preview.proposal.proposalId}',
                ),
                body: diff.baseBody,
                highlightRange: activeRange,
                jumpNonce: _previewJumpNonce,
                onClearHighlight: () =>
                    setState(() => _highlightedHunkId = null),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.reviewPreviewSummary(
              build.selectedHunks.length,
              build.resultBodySha256.substring(0, 12),
              build.unselectedHunks.length,
            ),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (build.referenceImpacts.isNotEmpty) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 140),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.reviewRefImpactsHeader(
                        build.referenceImpacts.length,
                      ),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    for (final item in build.referenceImpacts)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          item.kind == ReferenceImpactKind.needsReview ||
                                  item.kind == ReferenceImpactKind.rangeLost
                              ? Icons.warning_amber
                              : Icons.check_circle_outline,
                          color:
                              item.kind == ReferenceImpactKind.needsReview ||
                                  item.kind == ReferenceImpactKind.rangeLost
                              ? scheme.error
                              : scheme.primary,
                        ),
                        title: Text(
                          l10n.reviewRefImpactTitle(
                            item.isLink
                                ? l10n.refInternalLinkList
                                : l10n.refAnchorNameLabel,
                            item.name ?? item.beforeRange.anchor,
                          ),
                        ),
                        subtitle: Text(
                          _localizeReferenceImpactReason(l10n, item),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Divider(),
          ],
          Text(
            l10n.reviewResultBodyHeader,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: AuthorReviewPreview(
              key: ValueKey(
                'author-review-preview-${preview.proposal.proposalId}',
              ),
              body: build.resultBody,
              highlightRange: activeRange,
              jumpNonce: _previewJumpNonce,
              onClearHighlight: () => setState(() => _highlightedHunkId = null),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(
    AppLocalizations l10n,
    AuthorProposalDetail proposal,
  ) {
    if (proposal.events.isEmpty) {
      return Center(child: Text(l10n.reviewHistoryEmpty));
    }
    final reversed = proposal.events.reversed.toList();
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: reversed.length,
      itemBuilder: (context, index) {
        final ev = reversed[index];
        return Card(
          child: ListTile(
            dense: true,
            title: Text(
              '#${ev.seq} ${_operationLabel(l10n, ev.operation)}（${ev.outcome}）',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${l10n.reviewHistoryTime(_shortTime(ev.occurredAt))}'
              '${ev.beforeRevision != null || ev.afterRevision != null ? ' · rev ${ev.beforeRevision ?? '-'} → ${ev.afterRevision ?? '-'}' : ''}'
              '${ev.conflictCode != null ? l10n.reviewHistoryConflictCode(ev.conflictCode!) : ''}'
              '${ev.reason != null && ev.reason!.isNotEmpty ? l10n.reviewHistoryMemo(ev.reason!) : ''}',
            ),
          ),
        );
      },
    );
  }

  static String _proposalStateLabel(
    AppLocalizations l10n,
    AuthorProposalState state,
  ) => switch (state) {
    AuthorProposalState.pending => l10n.proposalStatePending,
    AuthorProposalState.appliedUnconfirmed =>
      l10n.proposalStateAppliedUnconfirmed,
    AuthorProposalState.undoneUnconfirmed =>
      l10n.proposalStateUndoneUnconfirmed,
    AuthorProposalState.rejectedUnconfirmed =>
      l10n.proposalStateRejectedUnconfirmed,
    AuthorProposalState.appliedConfirmed => l10n.proposalStateAppliedConfirmed,
    AuthorProposalState.rejectedConfirmed =>
      l10n.proposalStateRejectedConfirmed,
  };

  static String _changeSetSummaryLabel(
    AppLocalizations l10n,
    AuthorChangeSetListItem cs,
  ) {
    if (!cs.isSubmitted) return l10n.csSummaryDraftingNotApplicable;
    if (!cs.submittedDigestValid) return l10n.csSummaryDigestMismatch;
    if (cs.hasConflict) return l10n.csSummaryHasConflict;
    if (cs.totalProposalCount == 0) return l10n.csSummaryNoProposals;
    if (cs.confirmedProposalCount == cs.totalProposalCount) {
      return l10n.csSummaryAllConfirmed;
    }
    if (cs.pendingProposalCount == cs.totalProposalCount) {
      return l10n.csSummaryPending;
    }
    return l10n.csSummaryInProgress(
      cs.confirmedProposalCount,
      cs.totalProposalCount,
    );
  }

  static String _localizeReferenceImpactReason(
    AppLocalizations l10n,
    ReferenceImpactItem item,
  ) => switch (item.reasonKind) {
    ReferenceImpactReasonKind.preexistingRangeLost =>
      l10n.refImpactPreexistingRangeLost,
    ReferenceImpactReasonKind.preexistingNeedsReview =>
      l10n.refImpactPreexistingNeedsReview,
    ReferenceImpactReasonKind.fullyCovered => l10n.refImpactFullyCovered,
    ReferenceImpactReasonKind.overlapped => l10n.refImpactOverlapped,
    ReferenceImpactReasonKind.boundaryInvalid => l10n.refImpactBoundaryInvalid,
    ReferenceImpactReasonKind.maintainedNoShift =>
      l10n.refImpactMaintainedNoShift,
    ReferenceImpactReasonKind.maintainedShifted =>
      l10n.refImpactMaintainedShifted(item.shift),
    null => item.reason,
  };

  static String _localizeNotice(AppLocalizations l10n, ReviewNotice notice) =>
      switch (notice.code) {
        'drafting' => l10n.reviewNoticeDrafting,
        'digest_invalid' => l10n.reviewNoticeDigestInvalid,
        'history_inconsistent' => l10n.reviewNoticeHistoryInconsistent(
          notice.params['childNotice'] is ReviewNotice
              ? _localizeNotice(
                  l10n,
                  notice.params['childNotice'] as ReviewNotice,
                )
              : '${notice.params['detail'] ?? ''}',
        ),
        'proposed_blob_mismatch' => l10n.reviewNoticeProposedBlobMismatch,
        'base_blob_mismatch' => l10n.reviewNoticeBaseBlobMismatch,
        'ticket_advanced' => l10n.reviewNoticeTicketAdvanced(
          '${notice.params['baseTicket'] ?? ''}',
          '${notice.params['liveTicket'] ?? ''}',
        ),
        'parent_folder_invalid' => l10n.reviewNoticeParentFolderInvalid(
          notice.params['childNotice'] is ReviewNotice
              ? _localizeNotice(
                  l10n,
                  notice.params['childNotice'] as ReviewNotice,
                )
              : '${notice.params['detail'] ?? ''}',
        ),
        'create_already_registered' => l10n.reviewNoticeCreateAlreadyRegistered,
        'draft_base_blocked' => l10n.reviewNoticeDraftBaseBlocked,
        'db_draft_exists' => l10n.reviewNoticeDbDraftExists(
          notice.params['count'] ?? 0,
        ),
        'null_mismatch' => l10n.reviewNoticeNullMismatch,
        'body_changed' => l10n.reviewNoticeBodyChanged,
        'revision_mismatch' => l10n.reviewNoticeRevisionMismatch(
          '${notice.params['baseRev'] ?? ''}',
          '${notice.params['currentRev'] ?? ''}',
        ),
        'ref_warnings' => l10n.reviewNoticeRefWarnings(
          notice.params['count'] ?? 0,
        ),
        'notation_impact' => l10n.reviewNoticeNotationImpact(
          notice.params['invalidCount'] ?? 0,
          notice.params['lostCount'] ?? 0,
        ),
        'capacity_exceed' => l10n.reviewNoticeCapacityExceed(
          '${notice.params['mib'] ?? ''}',
        ),
        'capacity_warn' => l10n.reviewNoticeCapacityWarn(
          '${notice.params['mib'] ?? ''}',
        ),
        'work_missing' => l10n.reviewNoticeWorkMissing,
        'work_trashed' => l10n.reviewNoticeWorkTrashed,
        'folder_missing' => l10n.reviewNoticeFolderMissing,
        'doc_missing' => l10n.reviewNoticeDocMissing,
        'node_work_kind_mismatch' => l10n.reviewNoticeNodeWorkKindMismatch,
        'folder_trashed' => l10n.reviewNoticeFolderTrashed,
        'doc_trashed' => l10n.reviewNoticeDocTrashed,
        'folder_cycle' => l10n.reviewNoticeFolderCycle,
        'ancestor_invalid' => l10n.reviewNoticeAncestorInvalid,
        'ancestor_trashed' => l10n.reviewNoticeAncestorTrashed,
        'reuse_deleted_mismatch' => l10n.reviewNoticeReuseDeletedMismatch,
        'reuse_work_kind_mismatch' => l10n.reviewNoticeReuseWorkKindMismatch,
        'reuse_parent_changed' => l10n.reviewNoticeReuseParentChanged,
        'reuse_title_changed' => l10n.reviewNoticeReuseTitleChanged,
        'reuse_body_changed' => l10n.reviewNoticeReuseBodyChanged,
        'reuse_draft_exists' => l10n.reviewNoticeReuseDraftExists,
        'position_out_of_range' => l10n.reviewNoticePositionOutOfRange(
          '${notice.params['maxCount'] ?? ''}',
          '${notice.params['position'] ?? ''}',
        ),
        'gui_composing' => l10n.reviewNoticeGuiComposing,
        'gui_saving' => l10n.reviewNoticeGuiSaving,
        'gui_save_failed' => l10n.reviewNoticeGuiSaveFailed,
        'gui_recovered_draft' => l10n.reviewNoticeGuiRecoveredDraft,
        'gui_dirty' => l10n.reviewNoticeGuiDirty,
        'gui_rev_mismatch' => l10n.reviewNoticeGuiRevMismatch(
          '${notice.params['dbRev'] ?? ''}',
          '${notice.params['editorRev'] ?? ''}',
        ),
        'gui_body_mismatch' => l10n.reviewNoticeGuiBodyMismatch,
        'gui_refs_mismatch' => l10n.reviewNoticeGuiRefsMismatch,
        'diff_tokens_exceeded' => l10n.reviewNoticeDiffTokensExceeded(
          '${notice.params['limit'] ?? ''}',
        ),
        'diff_steps_exceeded' => l10n.reviewNoticeDiffStepsExceeded(
          '${notice.params['limit'] ?? ''}',
        ),
        'history_event_scope_mismatch' => l10n.historyDiagEventScopeMismatch(
          '${notice.params['eventId'] ?? ''}',
        ),
        'history_event_target_missing' => l10n.historyDiagEventTargetMissing(
          '${notice.params['eventId'] ?? ''}',
          '${notice.params['targetEventId'] ?? ''}',
        ),
        'history_conflict_outcome_invalid' =>
          l10n.historyDiagConflictOutcomeInvalid(
            '${notice.params['eventId'] ?? ''}',
          ),
        'history_invalid_transition' => l10n.historyDiagInvalidTransition(
          '${notice.params['eventId'] ?? ''}',
          '${notice.params['operation'] ?? ''}',
          '${notice.params['state'] ?? ''}',
        ),
        'history_undo_mismatch' => l10n.historyDiagUndoMismatch(
          '${notice.params['eventId'] ?? ''}',
        ),
        'history_redo_mismatch' => l10n.historyDiagRedoMismatch(
          '${notice.params['eventId'] ?? ''}',
        ),
        'history_confirm_target_mismatch' =>
          l10n.historyDiagConfirmTargetMismatch(
            '${notice.params['eventId'] ?? ''}',
          ),
        'history_unconfirm_target_mismatch' =>
          l10n.historyDiagUnconfirmTargetMismatch(
            '${notice.params['eventId'] ?? ''}',
          ),
        'history_unknown_operation' => l10n.historyDiagUnknownOperation(
          '${notice.params['operation'] ?? ''}',
        ),
        'history_non_pending_without_events' =>
          l10n.historyDiagNonPendingWithoutEvents(
            '${notice.params['proposalId'] ?? ''}',
          ),
        'history_projection_mismatch' => l10n.historyDiagProjectionMismatch(
          '${notice.params['proposalId'] ?? ''}',
        ),
        'NO_CHANGES' => l10n.partialApplyErrNoChanges,
        'EMPTY_SELECTION' => l10n.partialApplyErrEmptySelection,
        'UNKNOWN_HUNK_ID' => l10n.partialApplyErrUnknownHunkId(
          '${notice.params['hunkId'] ?? ''}',
        ),
        'PARTIAL_APPLY_UNSUPPORTED' => l10n.partialApplyErrUnsupported,
        'INVALID_HUNK_RANGE' => l10n.partialApplyErrInvalidHunkRange,
        'GRAPHEME_BOUNDARY_VIOLATION' => l10n.partialApplyErrGraphemeBoundary,
        'CRLF_FUSION_BLOCKED' => l10n.partialApplyErrCrlfFusion,
        'FULL_APPLY_MISMATCH' => l10n.partialApplyErrFullApplyMismatch,
        'RESULT_GRAPHEME_FUSION' => l10n.partialApplyErrResultGraphemeFusion,
        _ => notice.messageJa,
      };

  static String _operationLabel(AppLocalizations l10n, String op) => switch (op) {
    'apply' => l10n.opApply,
    'partial_apply' => l10n.opPartialApply,
    'reject' => l10n.opReject,
    'undo' => l10n.opUndo,
    'redo' => l10n.opRedo,
    'confirm' => l10n.opConfirm,
    'unconfirm' => l10n.opUnconfirm,
    'conflict_blocked' => l10n.opConflictBlocked,
    _ => op,
  };

  static String _shortTime(String iso) =>
      iso.length >= 19 ? iso.substring(0, 19).replaceFirst('T', ' ') : iso;

  static String _visualizeNewlines(String text) => text
      .replaceAll('\r\n', '↵[CRLF]\n')
      .replaceAll('\r', '↵[CR]\n');
}
