import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, TapDragUpDetails, kPrimaryMouseButton;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_l10n.dart';
import 'document_find.dart';
import 'editor.dart';
import 'ime_reconversion_channel.dart';
import 'manuscript_decoration.dart';
import 'manuscript_line_numbers.dart';
import 'manuscript_reference.dart';
import 'manuscript_search.dart';
import 'manuscript_viewport.dart';
import 'notation_paint_host.dart';
import 'reference_tools.dart';

class ManuscriptField extends StatefulWidget {
  const ManuscriptField({
    required this.manuscript,
    required this.readOnly,
    required this.onOpenLink,
    this.initialScroll = 0,
    this.rememberScroll,
    super.key,
  });

  final Manuscript manuscript;
  final bool readOnly;
  final ValueChanged<ManuscriptReference> onOpenLink;
  final double initialScroll;
  final ValueChanged<double>? rememberScroll;

  @override
  State<ManuscriptField> createState() => ManuscriptFieldState();
}

class ManuscriptFieldState extends State<ManuscriptField>
    implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final editableTextKey = GlobalKey<EditableTextState>();
  late final ScrollController _scrollController = ScrollController(
    initialScrollOffset: widget.initialScroll,
    keepScrollOffset: widget.rememberScroll == null,
  )..addListener(() => widget.rememberScroll?.call(_scrollController.offset));

  late final gestures = _LinkGestures(this);
  (int, Offset, String)? pendingLink;
  final _findKey = GlobalKey<DocumentFindBarState>();
  bool _finding = false;
  DocumentSearchMarks? _findHit;
  double? _beforeFind;
  bool _wasEmpty = false;
  int _seenReveal = 0;
  AnchoredRange? _seenRevealedRange;
  List<ManuscriptReference> _seenReferences = const [];
  String? _lastReconversionSelection;

  @override
  void initState() {
    super.initState();
    _syncManuscriptSnapshot(widget.manuscript);
    widget.manuscript.addListener(_onManuscriptChanged);
    widget.manuscript.controller.addListener(_syncReconversionContext);
    widget.manuscript.focus.addListener(_syncReconversionContext);
    _syncReconversionContext();
    if (widget.initialScroll != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) clampManuscriptScroll(_scrollController);
      });
    }
  }

  void _syncReconversionContext() {
    final manuscript = widget.manuscript;
    final next = (!widget.readOnly && manuscript.focus.hasFocus)
        ? ImeReconversionChannel.eligibleSelectionText(
            manuscript.controller.value,
          )
        : null;
    if (next == _lastReconversionSelection) return;
    _lastReconversionSelection = next;
    if (next != null) {
      unawaited(ImeReconversionChannel.setContext(next));
    } else {
      unawaited(ImeReconversionChannel.clearContext());
    }
  }

  void _syncManuscriptSnapshot(Manuscript manuscript) {
    _wasEmpty = manuscript.controller.text.isEmpty;
    _seenReveal = manuscript.revealCount;
    _seenRevealedRange = manuscript.revealedRange;
    _seenReferences = manuscript.references;
  }

  void _onManuscriptChanged() {
    if (!mounted) return;
    final manuscript = widget.manuscript;
    final isEmpty = manuscript.controller.text.isEmpty;
    final revealChanged = manuscript.revealCount != _seenReveal;
    final rangeChanged = manuscript.revealedRange != _seenRevealedRange;
    final refsChanged = !identical(manuscript.references, _seenReferences);
    if (isEmpty != _wasEmpty || revealChanged || rangeChanged || refsChanged) {
      _syncManuscriptSnapshot(manuscript);
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(ManuscriptField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.manuscript != widget.manuscript) {
      oldWidget.manuscript.removeListener(_onManuscriptChanged);
      oldWidget.manuscript.controller.removeListener(_syncReconversionContext);
      oldWidget.manuscript.focus.removeListener(_syncReconversionContext);
      _syncManuscriptSnapshot(widget.manuscript);
      widget.manuscript.addListener(_onManuscriptChanged);
      widget.manuscript.controller.addListener(_syncReconversionContext);
      widget.manuscript.focus.addListener(_syncReconversionContext);
    }
    if (oldWidget.manuscript != widget.manuscript ||
        oldWidget.readOnly != widget.readOnly) {
      _syncReconversionContext();
    }
  }

  void openFind() {
    if (widget.readOnly || widget.manuscript.composing) return;
    if (_finding) {
      _findKey.currentState?.focus();
      return;
    }
    _beforeFind = _scrollController.hasClients
        ? _scrollController.offset
        : null;
    setState(() => _finding = true);
  }

  void stepFind(int direction) => _findKey.currentState?.move(direction);

  void restoreScroll(double pixels) {
    // Let EditableText apply any caret scroll requested by the new pane width.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(Duration.zero, () {
        if (!mounted || !_scrollController.hasClients) return;
        final position = _scrollController.position;
        _scrollController.jumpTo(
          pixels.clamp(position.minScrollExtent, position.maxScrollExtent),
        );
      });
    });
  }

  void _closeFind() {
    if (widget.manuscript.composing) return;
    final before = _beforeFind;
    setState(() {
      _finding = false;
      _findHit = null;
    });
    widget.manuscript.focus.requestFocus();
    if (before != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _finding || !_scrollController.hasClients) return;
        final p = _scrollController.position;
        _scrollController.jumpTo(
          before.clamp(p.minScrollExtent, p.maxScrollExtent),
        );
      });
    }
  }

  void _showFindHit(DocumentSearchMarks? hit) {
    if (!mounted) return;
    setState(() => _findHit = hit);
    if (hit == null) return;
    final controller = widget.manuscript.controller;
    final body = controller.text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && hit == _findHit && identical(controller.text, body)) {
        editableTextKey.currentState?.bringIntoView(
          TextPosition(offset: hit.offsets[hit.current]),
        );
      }
    });
  }

  @override
  void dispose() {
    widget.manuscript.removeListener(_onManuscriptChanged);
    widget.manuscript.controller.removeListener(_syncReconversionContext);
    widget.manuscript.focus.removeListener(_syncReconversionContext);
    if (_lastReconversionSelection != null) {
      _lastReconversionSelection = null;
      unawaited(ImeReconversionChannel.clearContext());
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _holdLink(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons == kPrimaryMouseButton &&
        HardwareKeyboard.instance.isControlPressed &&
        !widget.readOnly) {
      final link = linkAt(event.position);
      if (link != null) pendingLink = (event.pointer, event.position, link.id);
    }
  }

  void _releaseLink(PointerUpEvent event) {
    final pending = pendingLink;
    if (pending == null || pending.$1 != event.pointer) return;
    pendingLink = null;
    if ((pending.$2 - event.position).distance > 6) return;
    final link = linkAt(event.position);
    if (link != null && link.id == pending.$3) widget.onOpenLink(link);
  }

  ManuscriptReference? linkAt(Offset position) {
    if (widget.readOnly) return null;
    final editable = editableTextKey.currentState?.renderEditable;
    if (editable == null) return null;
    final local = editable.globalToLocal(position);
    final candidates = widget.manuscript.references
        .where(
          (item) =>
              item.target != null &&
              item.range.status == DecorationStatus.active &&
              editable
                  .getBoxesForSelection(
                    TextSelection(
                      baseOffset: item.range.start,
                      extentOffset: item.range.end,
                    ),
                  )
                  .any((box) => box.toRect().contains(local)),
        )
        .toList();
    return candidates.length == 1 ? candidates.single : null;
  }

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  @override
  Widget build(BuildContext context) {
    final manuscript = widget.manuscript;
    final storage = PageStorage.maybeOf(context);
    final revealKey = (manuscript, 'jump');
    if ((storage?.readState(context, identifier: revealKey) ?? 0) !=
        manuscript.revealCount) {
      final request = manuscript.revealCount;
      final body = manuscript.controller.text;
      final position = TextPosition(
        offset: manuscript.revealedRange?.start ?? 0,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            request == manuscript.revealCount &&
            body == manuscript.controller.text) {
          storage?.writeState(context, request, identifier: revealKey);
          editableTextKey.currentState?.bringIntoView(position);
        }
      });
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = manuscriptTextStyle(context);
    final editor = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            manuscript.undoEdit,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            manuscript.redoEdit,
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): manuscript.redoEdit,
      },
      child: Actions(
        actions: {
          DeleteCharacterIntent: CallbackAction<DeleteCharacterIntent>(
            onInvoke: (intent) {
              final state =
                  editableTextKey.currentState as _TrackedEditableState?;
              state?.deleteCharacter(intent.forward);
              return null;
            },
          ),
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (manuscript.controller.text.isEmpty)
              IgnorePointer(
                child: Text(
                  l10nOf(context).deskWriteFromHere,
                  style: style.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
            Listener(
              onPointerDown: _holdLink,
              onPointerUp: _releaseLink,
              onPointerCancel: (_) => pendingLink = null,
              child: gestures.buildGestureDetector(
                behavior: HitTestBehavior.translucent,
                child: _TrackedEditable(
                  key: editableTextKey,
                  manuscript: manuscript,
                  style: style,
                  linkColor: colors.primary,
                  highlightColor: colors.tertiaryContainer,
                  cursorColor: colors.primary,
                  backgroundCursorColor: colors.outline,
                  selectionColor: colors.primary.withValues(alpha: 0.28),
                  keyboardAppearance: theme.brightness,
                  readOnly: widget.readOnly,
                  scrollController: _scrollController,
                  scrollBehavior: ScrollConfiguration.of(context)
                      .copyWith(scrollbars: false, overscroll: false),
                  showSelectionHandles:
                      theme.platform == TargetPlatform.android ||
                      theme.platform == TargetPlatform.iOS,
                  contextMenuBuilder: (context, state) {
                    final link = linkAtSelection(manuscript);
                    final canReconvert =
                        theme.platform == TargetPlatform.windows &&
                        !widget.readOnly &&
                        !manuscript.composing &&
                        ImeReconversionChannel.canReconvertValue(
                          manuscript.controller.value,
                        );
                    return AdaptiveTextSelectionToolbar.buttonItems(
                      anchors: state.contextMenuAnchors,
                      buttonItems: [
                        ...state.contextMenuButtonItems,
                        if (canReconvert)
                          ContextMenuButtonItem(
                            onPressed: () {
                              state.hideToolbar();
                              unawaited(
                                ImeReconversionChannel.triggerReconversion(),
                              );
                            },
                            label: l10nOf(context).deskImeReconvert,
                          ),
                        if (link != null && !widget.readOnly)
                          ContextMenuButtonItem(
                            onPressed: () {
                              state.hideToolbar();
                              widget.onOpenLink(link);
                            },
                            label: l10nOf(context).deskOpenLink,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final lines = ManuscriptLineNumbers(
      controller: manuscript.controller,
      scroll: _scrollController,
      editable: () => editableTextKey.currentState?.renderEditable,
      editor: NotationPaintHost(
        controller: manuscript.controller,
        documentMarks: _findHit,
        child: editor,
      ),
    );
    return LayoutBuilder(
      builder: (context, limits) => Column(
        children: [
          if (_finding)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: limits.maxHeight),
              child: SingleChildScrollView(
                primary: false,
                child: DocumentFindBar(
                  key: _findKey,
                  manuscript: manuscript,
                  onHit: _showFindHit,
                  onClose: _closeFind,
                ),
              ),
            ),
          Expanded(child: lines),
        ],
      ),
    );
  }
}

class _LinkGestures extends TextSelectionGestureDetectorBuilder {
  _LinkGestures(this.state) : super(delegate: state);
  final ManuscriptFieldState state;

  @override
  void onSingleTapUp(TapDragUpDetails details) {
    if (!HardwareKeyboard.instance.isControlPressed ||
        state.linkAt(details.globalPosition) == null) {
      super.onSingleTapUp(details);
    }
  }
}

class _TrackedEditable extends EditableText {
  _TrackedEditable({
    required this.manuscript,
    required super.style,
    required this.linkColor,
    required this.highlightColor,
    required super.cursorColor,
    required super.backgroundCursorColor,
    required super.selectionColor,
    required super.keyboardAppearance,
    required super.readOnly,
    required super.scrollController,
    required super.scrollBehavior,
    required super.showSelectionHandles,
    required super.contextMenuBuilder,
    super.key,
  }) : super(
         controller: manuscript.controller,
         focusNode: manuscript.focus,
         maxLines: null,
         expands: true,
         keyboardType: TextInputType.multiline,
         selectionControls: materialTextSelectionHandleControls,
       );

  final Manuscript manuscript;
  final Color linkColor;
  final Color highlightColor;

  @override
  EditableTextState createState() => _TrackedEditableState();
}

class _TrackedEditableState extends EditableTextState
    implements DeltaTextInputClient {
  _TrackedEditable get field => widget as _TrackedEditable;
  Manuscript get _manuscript => field.manuscript;

  @override
  TextSpan buildTextSpan() {
    final links =
        _manuscript.references
            .where(
              (item) =>
                  item.target != null &&
                  item.range.status == DecorationStatus.active,
            )
            .map((item) => item.range)
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final highlight = _manuscript.revealedRange;
    if (links.isEmpty && highlight == null) return super.buildTextSpan();
    final value = currentTextEditingValue;
    final composition = value.isComposingRangeValid
        ? value.composing
        : TextRange.empty;
    final edges = <int>{
      0,
      value.text.length,
      for (final link in links) ...[link.start, link.end],
      if (highlight != null) ...[highlight.start, highlight.end],
      if (composition.isValid && !composition.isCollapsed) ...[
        composition.start,
        composition.end,
      ],
    }.toList()..sort();
    final spans = <TextSpan>[];
    var linkIndex = 0;
    var activeLinkEnd = -1;
    for (var i = 0; i + 1 < edges.length; i++) {
      final offset = edges[i];
      while (linkIndex < links.length && links[linkIndex].start <= offset) {
        if (links[linkIndex].end > activeLinkEnd) {
          activeLinkEnd = links[linkIndex].end;
        }
        linkIndex++;
      }
      final link = offset < activeLinkEnd;
      final composing = composition.start <= offset && offset < composition.end;
      final highlighted =
          highlight != null &&
          highlight.start <= offset &&
          offset < highlight.end;
      spans.add(
        TextSpan(
          text: value.text.substring(offset, edges[i + 1]),
          style: TextStyle(
            color: link ? field.linkColor : null,
            decoration: link || composing ? TextDecoration.underline : null,
            backgroundColor: highlighted ? field.highlightColor : null,
          ),
        ),
      );
    }
    return TextSpan(style: widget.style, children: spans);
  }

  @override
  TextInputConfiguration get textInputConfiguration =>
      super.textInputConfiguration.copyWith(
        // Flutter's Windows TextInputPlugin::ComposeChangeHook builds a
        // corrupt delta when composing starts over a non-collapsed selection
        // (using collapsed composing_before_change instead of selection_,
        // leaving the selected text in Dart while deleting it in the engine).
        // Disabling enableDeltaModel on Windows uses SendStateUpdate() directly
        // from the engine's TextInputModel and infers exact tracked edits here.
        enableDeltaModel: defaultTargetPlatform != TargetPlatform.windows,
      );

  @override
  void updateEditingValue(TextEditingValue value) {
    if (widget.readOnly) {
      super.updateEditingValue(value);
      return;
    }
    final before = currentTextEditingValue;
    if (value == before) {
      super.updateEditingValue(value);
      return;
    }
    final inferred = inferTrackedEditFromValues(before, value);
    void update() => super.updateEditingValue(value);
    if (inferred.uncertain != null) {
      _manuscript.applyUncertainInput(
        value,
        update,
        affected: inferred.edits.isEmpty ? inferred.uncertain : null,
      );
    } else {
      _manuscript.applyTrackedInput(value, inferred.edits, update);
    }
  }

  @override
  void updateEditingValueWithDeltas(List<TextEditingDelta> deltas) {
    if (widget.readOnly) return;
    var value = currentTextEditingValue;
    final edits = <TrackedManuscriptEdit>[];
    TextRange? uncertain;
    for (final delta in deltas) {
      // A delayed delta based on an older buffer must never overwrite ours.
      if (delta.oldText != value.text) return;
      final operation = switch (delta) {
        TextEditingDeltaInsertion() => (
          start: delta.insertionOffset,
          end: delta.insertionOffset,
          inserted: delta.textInserted,
        ),
        TextEditingDeltaDeletion() => (
          start: delta.deletedRange.start,
          end: delta.deletedRange.end,
          inserted: '',
        ),
        TextEditingDeltaReplacement() => (
          start: delta.replacedRange.start,
          end: delta.replacedRange.end,
          inserted: delta.replacementText,
        ),
        _ => null,
      };
      if (operation == null) {
        // Flutter also normalizes same-text replacements to selection deltas.
        final selection = value.selection;
        if (selection.isValid &&
            !selection.isCollapsed &&
            delta.selection.isCollapsed &&
            delta.selection.start == selection.end) {
          final previous = uncertain;
          uncertain = TextRange(
            start: previous != null && previous.start < selection.start
                ? previous.start
                : selection.start,
            end: previous != null && previous.end > selection.end
                ? previous.end
                : selection.end,
          );
        }
      } else {
        edits.add((operation: operation, composingBefore: value.composing));
      }
      value = delta.apply(value);
    }
    void update() => super.updateEditingValue(value);
    if (uncertain != null) {
      _manuscript.applyUncertainInput(
        value,
        update,
        affected: edits.isEmpty ? uncertain : null,
      );
    } else {
      _manuscript.applyTrackedInput(value, edits, update);
    }
  }

  void deleteCharacter(bool forward) {
    final value = currentTextEditingValue;
    final selection = value.selection;
    if (widget.readOnly || !selection.isValid) return;
    final boundary = CharacterBoundary(value.text);
    final int first;
    final int last;
    if (selection.isCollapsed) {
      first = last = selection.start + (forward ? 0 : -1);
      if (first < 0 || first >= value.text.length) return;
    } else {
      first = selection.start;
      last = selection.end - 1;
    }
    final range = TextRange(
      start: boundary.getLeadingTextBoundaryAt(first)!,
      end: boundary.getTrailingTextBoundaryAt(last)!,
    );
    _replaceSelection(range, '', SelectionChangedCause.keyboard);
  }

  @override
  void cutSelection(SelectionChangedCause cause) {
    final value = currentTextEditingValue;
    final range = value.selection;
    if (widget.readOnly || !range.isValid || range.isCollapsed) return;
    final next = value.replaced(range, '');
    _manuscript.applyTrackedInput(next, [
      (
        operation: (start: range.start, end: range.end, inserted: ''),
        composingBefore: value.composing,
      ),
    ], () => super.cutSelection(cause));
  }

  @override
  Future<void> pasteText(SelectionChangedCause cause) async {
    if (widget.readOnly || !currentTextEditingValue.selection.isValid) return;
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted ||
        widget.readOnly ||
        !widget.focusNode.hasFocus ||
        !currentTextEditingValue.selection.isValid ||
        text == null) {
      return;
    }
    _replaceSelection(currentTextEditingValue.selection, text, cause);
  }

  void _replaceSelection(
    TextRange range,
    String text,
    SelectionChangedCause cause,
  ) {
    final before = currentTextEditingValue;
    final next = before
        .copyWith(selection: TextSelection.collapsed(offset: range.end))
        .replaced(range, text);
    _manuscript.applyTrackedInput(next, [
      (
        operation: (start: range.start, end: range.end, inserted: text),
        composingBefore: before.composing,
      ),
    ], () => userUpdateTextEditingValue(next, cause));
    hideToolbar(false);
  }
}

bool _matchesReplacedRange(String oldText, String newText, int start, int end) {
  if (start < 0 || start > end || end > oldText.length) return false;
  final suffixLen = oldText.length - end;
  if (newText.length < start + suffixLen) return false;
  for (var i = 0; i < start; i++) {
    if (oldText.codeUnitAt(i) != newText.codeUnitAt(i)) return false;
  }
  final newSuffixStart = newText.length - suffixLen;
  for (var i = 0; i < suffixLen; i++) {
    if (oldText.codeUnitAt(end + i) != newText.codeUnitAt(newSuffixStart + i)) {
      return false;
    }
  }
  return true;
}

/// Infers the exact [TrackedManuscriptEdit] span when the platform text input
/// channel delivers a full [TextEditingValue] update (non-delta path).
({List<TrackedManuscriptEdit> edits, TextRange? uncertain})
inferTrackedEditFromValues(TextEditingValue before, TextEditingValue after) {
  final oldText = before.text;
  final newText = after.text;
  if (oldText == newText) {
    final selection = before.selection;
    if (selection.isValid &&
        !selection.isCollapsed &&
        after.selection.isCollapsed &&
        after.selection.start == selection.end) {
      return (edits: const [], uncertain: selection);
    }
    return (edits: const [], uncertain: null);
  }

  TrackedManuscriptEdit makeEdit(int start, int end) {
    final insertedEnd = newText.length - (oldText.length - end);
    return (
      operation: (
        start: start,
        end: end,
        inserted: newText.substring(start, insertedEnd),
      ),
      composingBefore: before.composing,
    );
  }

  // 1. Active IME composing span replacement.
  if (before.isComposingRangeValid &&
      !before.composing.isCollapsed &&
      _matchesReplacedRange(
        oldText,
        newText,
        before.composing.start,
        before.composing.end,
      )) {
    return (
      edits: [makeEdit(before.composing.start, before.composing.end)],
      uncertain: null,
    );
  }

  // 2. Non-collapsed selection replacement (e.g. direct IME input over a
  //    forward or reverse selection).
  if (before.selection.isValid &&
      !before.selection.isCollapsed &&
      _matchesReplacedRange(
        oldText,
        newText,
        before.selection.start,
        before.selection.end,
      )) {
    return (
      edits: [makeEdit(before.selection.start, before.selection.end)],
      uncertain: null,
    );
  }

  // 3. Collapsed caret insertion / backspace / forward-delete disambiguation.
  if (before.selection.isValid && before.selection.isCollapsed) {
    final pos = before.selection.start;
    final deltaLen = newText.length - oldText.length;
    if (deltaLen > 0 &&
        after.selection.isValid &&
        after.selection.isCollapsed &&
        after.selection.start == pos + deltaLen &&
        _matchesReplacedRange(oldText, newText, pos, pos)) {
      return (edits: [makeEdit(pos, pos)], uncertain: null);
    }
    if (deltaLen < 0) {
      final delLen = -deltaLen;
      if (pos >= delLen &&
          after.selection.isValid &&
          after.selection.isCollapsed &&
          after.selection.start == pos - delLen &&
          _matchesReplacedRange(oldText, newText, pos - delLen, pos)) {
        return (edits: [makeEdit(pos - delLen, pos)], uncertain: null);
      }
      if (pos + delLen <= oldText.length &&
          after.selection.isValid &&
          after.selection.isCollapsed &&
          after.selection.start == pos &&
          _matchesReplacedRange(oldText, newText, pos, pos + delLen)) {
        return (edits: [makeEdit(pos, pos + delLen)], uncertain: null);
      }
    }
  }

  // 4. Minimal common prefix / suffix single-span fallback.
  final minLen = oldText.length < newText.length
      ? oldText.length
      : newText.length;
  var prefix = 0;
  while (prefix < minLen &&
      oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < minLen - prefix &&
      oldText.codeUnitAt(oldText.length - 1 - suffix) ==
          newText.codeUnitAt(newText.length - 1 - suffix)) {
    suffix++;
  }
  return (edits: [makeEdit(prefix, oldText.length - suffix)], uncertain: null);
}
