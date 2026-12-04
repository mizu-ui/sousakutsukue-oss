import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import 'app_l10n.dart';
import 'author_review_service.dart';
import 'manuscript_decoration.dart';
import 'manuscript_reference.dart';
import 'notation_text_controller.dart';

import 'store.dart';

typedef _EditingSnapshot = ({
  TextEditingValue value,
  List<ManuscriptReference> references,
  ManuscriptEdit? navigationInverse,
});

typedef TrackedManuscriptEdit = ({
  ManuscriptEdit operation,
  TextRange composingBefore,
});

enum EditorStatusKind {
  saved,
  saving,
  draftRestoredUnsaved,
  draftConflicted,
  aiProposalSynced,
  saveFailedKeptDraft,
  saveConflictKeptDraft,
  draftSavedUnsaved,
  draftWriteFailed,
  saveAndDraftFailed,
  composingUnsaved,
}

typedef ManuscriptChanged = void Function(
  Manuscript manuscript,
  TextEditingValue before,
  TextEditingValue after,
  List<ManuscriptEdit>? edits,
  bool recordPosition,
);

class Manuscript extends ChangeNotifier {
  Manuscript(this.store, this.id, {String? recovery}) {
    final saved = store.document(id);
    base = saved['rev'] as int;
    baseline = saved['body'] as String?;
    final pending = store.pendingDraft(id, base, recovery: recovery);
    key = newId();
    if (pending != null) {
      recoveredDraft = (pending['id'] as String, pending['updated'] as String);
      base = pending['base'] as int;
      _conflicted = base != saved['rev'];
      if (_conflicted) baseline = null;
      failed = _conflicted;
      status = _conflicted ? '以前の版の下書き・元原稿との競合あり' : '下書きを復元・未保存';
      statusKind = _conflicted
          ? EditorStatusKind.draftConflicted
          : EditorStatusKind.draftRestoredUnsaved;
    }
    controller = NotationTextController(
      text: pending?['body'] as String? ?? baseline ?? '',
    );
    _observedValue = controller.value;
    _references = List.unmodifiable(
      pending == null
          ? store.references.revision(id, base)
          : store.references.draft(pending['id'] as String),
    );
    controller.addListener(_onValue);
    dirty = pending != null;
  }

  final Store store;
  final String id;
  final focus = FocusNode();
  late final NotationTextController controller;
  late final String key;
  ManuscriptChanged? onBodyChanged;
  String? _compositionStartText;
  (String, List<ManuscriptEdit>)? _navigationEdits;
  (String, String)? recoveredDraft;
  late int base;
  late TextEditingValue _observedValue;
  late List<ManuscriptReference> _references;
  List<ManuscriptReference> get references => _references;
  String? _countedText;
  int _characterCount = 0;

  int get characterCount {
    final text = controller.text;
    if (!identical(_countedText, text)) {
      _countedText = text;
      _characterCount = text.runes.length;
    }
    return _characterCount;
  }

  final _undoStack = <_EditingSnapshot>[];
  final _redoStack = <_EditingSnapshot>[];
  ({String text, List<ManuscriptReference> references})? _expectedRangeUpdate;
  bool _restoringHistory = false;
  _EditingSnapshot? _compositionOrigin;
  String? baseline;
  bool dirty = false;
  bool saving = false;
  bool failed = false;
  bool _conflicted = false;
  String status = '保存済み';
  EditorStatusKind statusKind = EditorStatusKind.saved;
  String? _statusDetail;
  String? _statusSecondaryDetail;

  String localizedStatus(AppLocalizations l10n) => switch (statusKind) {
    EditorStatusKind.saved => l10n.statusSaved,
    EditorStatusKind.saving => l10n.statusSaving,
    EditorStatusKind.draftRestoredUnsaved => l10n.statusDraftRestoredUnsaved,
    EditorStatusKind.draftConflicted => l10n.statusDraftConflicted,
    EditorStatusKind.aiProposalSynced => l10n.statusAiProposalSynced,
    EditorStatusKind.saveFailedKeptDraft => l10n.statusSaveFailedKeptDraft(
      _statusDetail ?? '',
    ),
    EditorStatusKind.saveConflictKeptDraft => l10n.statusSaveConflictKeptDraft,
    EditorStatusKind.draftSavedUnsaved => l10n.statusDraftSavedUnsaved,
    EditorStatusKind.draftWriteFailed => l10n.statusDraftWriteFailed(
      _statusDetail ?? '',
    ),
    EditorStatusKind.saveAndDraftFailed => l10n.statusSaveAndDraftFailed(
      _statusSecondaryDetail ?? '',
      _statusDetail ?? '',
    ),
    EditorStatusKind.composingUnsaved => l10n.statusComposingUnsaved,
  };
  Timer? _timer;
  Timer? _revealTimer;
  AnchoredRange? revealedRange;
  int revealCount = 0;

  void reveal(AnchoredRange? range) {
    _revealTimer?.cancel();
    revealCount++;
    revealedRange = range;
    notifyListeners();
    if (range != null) {
      _revealTimer = Timer(const Duration(seconds: 4), () {
        revealedRange = null;
        notifyListeners();
      });
    }
  }

  bool get composing => _isComposing(controller.value);

  void _onValue() {
    final previous = _observedValue;
    final current = controller.value;
    final textChanged = previous.text != current.text;
    final wasComposing = _isComposing(previous);
    final isComposing = _isComposing(current);
    final exact = _navigationEdits;
    final operations = exact?.$1 == current.text ? exact?.$2 : null;
    final before = (
      value: previous,
      references: _references,
      navigationInverse:
          !wasComposing &&
              !isComposing &&
              textChanged &&
              operations?.length == 1
          ? _inverseEdit(previous.text, operations!.single)
          : null,
    );
    final compositionChanged = wasComposing != isComposing;
    if (!wasComposing && isComposing) {
      _compositionOrigin = before;
      _compositionStartText = previous.text;
    }
    final known = _expectedRangeUpdate;
    _observedValue = current;
    if (known != null && known.text == current.text) {
      _expectedRangeUpdate = null;
    }
    final nextReferences = known != null && known.text == current.text
        ? known.references
        : textChanged
        ? _reviewReferences(_references)
        : _references;
    final refsChanged = !listEquals(nextReferences, _references);
    final changed = textChanged || refsChanged;
    if (changed) {
      if (textChanged) {
        _revealTimer?.cancel();
        revealedRange = null;
      }
      if (!_restoringHistory) {
        final origin = _compositionOrigin;
        if (origin != null) {
          _remember(_undoStack, origin);
          _compositionOrigin = null;
        } else if (!wasComposing) {
          _remember(_undoStack, before);
        }
        _redoStack.clear();
      }
      if (refsChanged) _references = List.unmodifiable(nextReferences);
      dirty = true;
      if (!saving) keep();
    }
    if (textChanged || compositionChanged) {
      onBodyChanged?.call(
        this,
        previous,
        current,
        operations,
        !isComposing &&
            (_compositionStartText ?? previous.text) != current.text,
      );
    }
    if (wasComposing && !isComposing) {
      _compositionOrigin = null;
      _compositionStartText = null;
    }
    if (!changed && compositionChanged) notifyListeners();
    if (changed || compositionChanged) _scheduleSave();
  }

  static bool _isComposing(TextEditingValue value) =>
      value.composing.isValid && !value.composing.isCollapsed;

  /// Applies changes only when the input source reports the replaced ranges.
  void applyTrackedInput(
    TextEditingValue expected,
    List<TrackedManuscriptEdit> edits,
    VoidCallback apply,
  ) {
    if (edits.isEmpty) {
      apply();
      return;
    }
    if (_references.isEmpty) {
      _withNavigationEdits(expected, edits, apply);
      return;
    }
    var body = controller.text;
    var references = _references;
    for (final (:operation, :composingBefore) in edits) {
      final (:start, :end, :inserted) = operation;
      if (start < 0 || start > end || end > body.length) {
        applyUncertainInput(expected, apply);
        return;
      }
      final next = body.replaceRange(start, end, inserted);
      final transform = rangeTransform(
        body,
        next,
        operation,
        composingStart: composingBefore.start,
        composingEnd: composingBefore.end,
      );
      references = [
        for (final item in references)
          withReferenceRange(item, transform(item.range)),
      ];
      body = next;
    }
    if (body != expected.text) {
      applyUncertainInput(expected, apply);
      return;
    }
    _withNavigationEdits(
      expected,
      edits,
      () => _applyRangeUpdate(expected.text, apply, references),
    );
  }

  void _withNavigationEdits(
    TextEditingValue expected,
    List<TrackedManuscriptEdit> edits,
    VoidCallback apply,
  ) {
    if (onBodyChanged == null) {
      apply();
      return;
    }
    _navigationEdits = (
      expected.text,
      [for (final edit in edits) edit.operation],
    );
    try {
      apply();
    } finally {
      _navigationEdits = null;
    }
  }

  List<ManuscriptReference> _reviewReferences(
    List<ManuscriptReference> items, {
    TextRange? affected,
  }) => [
    for (final item in items)
      if (affected == null ||
          (item.range.start < affected.end && affected.start < item.range.end))
        withReferenceRange(item, reviewRange(item.range))
      else
        item,
  ];

  void applyUncertainInput(
    TextEditingValue expected,
    VoidCallback apply, {
    TextRange? affected,
  }) => _applyRangeUpdate(
    expected.text,
    apply,
    _reviewReferences(_references, affected: affected),
  );

  void _applyRangeUpdate(
    String text,
    VoidCallback apply,
    List<ManuscriptReference> references,
  ) {
    _expectedRangeUpdate = (text: text, references: references);
    try {
      apply();
      // An explicit replacement can leave Flutter's complete value unchanged.
      if (_expectedRangeUpdate != null && controller.text == text) _onValue();
    } finally {
      _expectedRangeUpdate = null;
    }
  }

  ManuscriptReference? reference(String id) =>
      _references.where((item) => item.id == id).firstOrNull;

  void setReference({
    String? id,
    String? name,
    ReferenceTarget? target,
    TextRange? selection,
  }) {
    if (composing) throw StateError('入力の変換を確定してください。');
    if ((name == null) == (target == null) ||
        (name != null && name.trim().isEmpty)) {
      throw StateError('有効なアンカー名またはリンク先を指定してください。');
    }
    final existing = id == null ? null : reference(id);
    if (id != null && existing == null) throw StateError('参照情報が見つかりません。');
    if (existing != null && (existing.target == null) != (target == null)) {
      throw StateError('参照情報の種類は変更できません。');
    }
    final body = controller.text;
    late final AnchoredRange range;
    if (selection != null) {
      final edges = graphemeBoundaries(body);
      if (selection.start >= selection.end ||
          !edges.contains(selection.start) ||
          !edges.contains(selection.end)) {
        throw StateError('書記素の境界に沿って本文の範囲を選択してください。');
      }
      range = (
        start: selection.start,
        end: selection.end,
        anchor: body.substring(selection.start, selection.end),
        status: DecorationStatus.active,
      );
    } else if (existing != null) {
      range = existing.range;
    } else {
      throw StateError('本文の範囲を選択してください。');
    }
    final item = (id: id ?? newId(), name: name, target: target, range: range);
    _applyRangeUpdate(body, () {}, [
      for (final other in _references)
        if (other.id == item.id) item else other,
      if (existing == null) item,
    ]);
  }

  void removeReference(String id) {
    if (composing) return;
    _applyRangeUpdate(
      controller.text,
      () {},
      _references.where((item) => item.id != id).toList(),
    );
  }

  bool get canUndo => _undoStack.isNotEmpty && !composing;
  bool get canRedo => _redoStack.isNotEmpty && !composing;

  void undoEdit() => _restoreFrom(_undoStack, _redoStack);
  void redoEdit() => _restoreFrom(_redoStack, _undoStack);

  void adoptCommittedVersion(
    ManuscriptVersion version, {
    int Function(int)? mapOffset,
  }) {
    if (version.revision == base) return;
    final previous = controller.value;
    _remember(_undoStack, (
      value: previous,
      references: _references,
      navigationInverse: null,
    ));
    _redoStack.clear();
    _timer?.cancel();
    _revealTimer?.cancel();
    revealedRange = null;
    baseline = version.body;
    base = version.revision;
    _references = List.unmodifiable(version.references);
    final selection = previous.selection;
    _observedValue = TextEditingValue(
      text: baseline ?? '',
      selection: mapOffset == null || !selection.isValid
          ? const TextSelection.collapsed(offset: 0)
          : TextSelection(
              baseOffset: mapOffset(selection.baseOffset),
              extentOffset: mapOffset(selection.extentOffset),
              affinity: selection.affinity,
              isDirectional: selection.isDirectional,
            ),
    );
    controller.removeListener(_onValue);
    try {
      controller.value = _observedValue;
    } finally {
      controller.addListener(_onValue);
    }
    if (previous.text != _observedValue.text) {
      onBodyChanged?.call(this, previous, _observedValue, null, true);
    }
    _show('保存済み', kind: EditorStatusKind.saved);
  }

  /// Captures the live editor state for pre-apply conflict validation.
  GuiDocumentSnapshot captureGuiSnapshot() => GuiDocumentSnapshot(
    documentId: id,
    isOpen: true,
    composing: composing,
    saving: saving,
    dirty: dirty,
    failed: failed,
    hasRecoveredDraft: recoveredDraft != null,
    baseRevision: base,
    body: controller.text,
    bodyIsNull: controller.text.isEmpty && baseline == null,
    references: _references,
  );

  /// Synchronizes this editor surface after an author-approved AI review
  /// Apply/Undo/Redo commit. Clears the local text Undo/Redo stack so standard
  /// Ctrl+Z cannot bypass the persistent author decision log and silently
  /// autosave pre-apply text.
  void adoptAuthorReviewVersion(ManuscriptVersion version) {
    final previous = controller.value;
    _undoStack.clear();
    _redoStack.clear();
    _compositionOrigin = null;
    _compositionStartText = null;
    _timer?.cancel();
    _revealTimer?.cancel();
    revealedRange = null;
    recoveredDraft = null;
    baseline = version.body;
    base = version.revision;
    _references = List.unmodifiable(version.references);
    dirty = false;
    failed = false;
    _conflicted = false;
    _observedValue = TextEditingValue(
      text: baseline ?? '',
      selection: const TextSelection.collapsed(offset: 0),
    );
    controller.removeListener(_onValue);
    try {
      controller.value = _observedValue;
    } finally {
      controller.addListener(_onValue);
    }
    if (previous.text != _observedValue.text) {
      onBodyChanged?.call(this, previous, _observedValue, null, true);
    }
    _show('AI変更案を同期済み', kind: EditorStatusKind.aiProposalSynced);
  }

  void _restoreFrom(List<_EditingSnapshot> from, List<_EditingSnapshot> to) {
    if (from.isEmpty || composing) return;
    final snapshot = from.removeLast();
    final inverse = snapshot.navigationInverse;
    _remember(to, (
      value: controller.value,
      references: _references,
      navigationInverse: inverse == null
          ? null
          : _inverseEdit(controller.text, inverse),
    ));
    if (inverse != null) _navigationEdits = (snapshot.value.text, [inverse]);
    _restoringHistory = true;
    try {
      _applyRangeUpdate(
        snapshot.value.text,
        () => controller.value = snapshot.value,
        snapshot.references,
      );
    } finally {
      _restoringHistory = false;
      _navigationEdits = null;
    }
  }

  static ManuscriptEdit? _inverseEdit(String before, ManuscriptEdit edit) {
    final width = edit.end - edit.start;
    if (edit.start < 0 ||
        edit.end > before.length ||
        width < 0 ||
        width > 4096 ||
        edit.inserted.length > 4096)
      return null;
    return (
      start: edit.start,
      end: edit.start + edit.inserted.length,
      inserted: before.substring(edit.start, edit.end),
    );
  }

  static void _remember(List<_EditingSnapshot> stack, _EditingSnapshot entry) {
    const maximumSnapshots = 60;
    const maximumCodeUnits = 4000000;
    stack.add(entry);
    var units = 0;
    var retainFrom = stack.length - 1;
    while (retainFrom > 0 && stack.length - retainFrom < maximumSnapshots) {
      units += stack[retainFrom].value.text.length;
      if (units + stack[retainFrom - 1].value.text.length > maximumCodeUnits) {
        break;
      }
      retainFrom--;
    }
    stack.removeRange(0, retainFrom);
  }

  void _scheduleSave() {
    _timer?.cancel();
    if (dirty && !saving && !composing && !_conflicted) {
      _timer = Timer(const Duration(seconds: 2), save);
    }
  }

  bool keep({Object? saveFailure}) {
    if (!dirty || saving) return true;
    try {
      store.keepDraft(
        key,
        id,
        base,
        controller.text,
        manuscriptReferences: _references,
      );
      if (saveFailure != null) {
        _show(
          '保存失敗・下書き保持: $saveFailure',
          kind: EditorStatusKind.saveFailedKeptDraft,
          detail: '$saveFailure',
          error: true,
        );
      } else if (_conflicted) {
        _show(
          '保存競合・下書き保持',
          kind: EditorStatusKind.saveConflictKeptDraft,
          error: true,
        );
      } else {
        _show('下書き保存済み・未保存', kind: EditorStatusKind.draftSavedUnsaved);
      }
      return true;
    } catch (error) {
      _show(
        saveFailure == null
            ? '下書き書込み失敗: $error'
            : '保存失敗: $saveFailure／下書き書込み失敗: $error',
        kind: saveFailure == null
            ? EditorStatusKind.draftWriteFailed
            : EditorStatusKind.saveAndDraftFailed,
        detail: saveFailure == null ? '$error' : '$saveFailure',
        secondaryDetail: saveFailure == null ? null : '$error',
        error: true,
      );
      return false;
    }
  }

  bool save() {
    if (saving) return false;
    _timer?.cancel();
    if (!dirty) return true;
    if (composing) {
      _show(
        '未保存・変換を確定してから保存してください。',
        kind: EditorStatusKind.composingUnsaved,
      );
      return false;
    }
    final snapshot = controller.text;
    final snapshotReferences = _references;
    saving = true;
    _show('保存中', kind: EditorStatusKind.saving);
    Object? failure;
    try {
      base = store.save(
        key,
        id,
        base,
        snapshot.isEmpty && baseline == null ? null : snapshot,
        recoveredDraft: recoveredDraft,
        manuscriptReferences: snapshotReferences,
      );
      recoveredDraft = null;
      if (snapshot.isNotEmpty || baseline != null) baseline = snapshot;
      dirty =
          controller.text != snapshot ||
          !listEquals(_references, snapshotReferences);
      _conflicted = false;
    } catch (error) {
      failure = error;
      _conflicted = error is SaveConflict;
    } finally {
      saving = false;
    }
    if (dirty) {
      keep(saveFailure: failure);
      if (failure == null) _scheduleSave();
    } else {
      _show('保存済み', kind: EditorStatusKind.saved);
    }
    return failure == null;
  }

  void _show(
    String message, {
    required EditorStatusKind kind,
    String? detail,
    String? secondaryDetail,
    bool error = false,
  }) {
    status = message;
    statusKind = kind;
    _statusDetail = detail;
    _statusSecondaryDetail = secondaryDetail;
    failed = error;
    notifyListeners();
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    _timer?.cancel();
    controller.dispose();
    focus.dispose();
    super.dispose();
  }
}
