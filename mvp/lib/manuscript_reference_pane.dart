import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_l10n.dart';
import 'manuscript_search.dart';
import 'manuscript_viewport.dart';
import 'notation_text_controller.dart';
import 'reference_virtual_view.dart';

/// Session state for a tab. Inactive tabs hold no controllers or layout.
class ReferenceViewportState {
  ReferenceViewportState({double initialOffset = 0}) : _offset = initialOffset;
  double _offset;
  double get offset => _offset;
  TextSelection _selection = const TextSelection.collapsed(offset: -1);
  String? _selectionBody;
  int? _lastSearchJump;

  TextSelection _selectionFor(String body) => body == _selectionBody
      ? _selection
      : const TextSelection.collapsed(offset: -1);
}

class ManuscriptReferencePane extends StatefulWidget {
  const ManuscriptReferencePane({
    required this.title,
    required this.viewport,
    required this.readBody,
    required this.source,
    this.version = 0,
    this.searchHit,
    this.temporaryHighlight = false,
    this.onScroll,
    super.key,
  });

  final String title;
  final ReferenceViewportState viewport;
  final String Function() readBody;
  final TextEditingController? source;
  final int version;
  final SearchHit? searchHit;
  final bool temporaryHighlight;
  final VoidCallback? onScroll;

  @override
  State<ManuscriptReferencePane> createState() =>
      ManuscriptReferencePaneState();
}

class ManuscriptReferencePaneState extends State<ManuscriptReferencePane> {
  late final NotationTextController _notation;
  late final ScrollController _scroll;
  final FocusNode _focus = FocusNode();
  final _viewKey = GlobalKey<VirtualReferenceViewState>();
  late ReferenceLineIndex _index;
  TextSelection _selection = const TextSelection.collapsed(offset: -1);
  Timer? _refresh;
  String? _queuedBody;
  SearchRange? _highlight;
  Timer? _highlightTimer;

  String get _body => widget.source?.text ?? widget.readBody();
  String get body => _index.body;
  ScrollController get scrollController => _scroll;
  FocusNode get focusNode => _focus;
  TextSelection get selection => _selection;
  NotationTextController get notationController => _notation;

  void setSelection(TextSelection value) {
    if (_selection == value) return;
    setState(() => _selection = value);
    if (value.isValid) {
      widget.viewport._selection = value;
      widget.viewport._selectionBody = _index.body;
    }
  }

  Future<void> copySelection() =>
      _viewKey.currentState?.copySelection() ?? Future<void>.value();

  void paintMountedOverlays(Canvas canvas) =>
      _viewKey.currentState?.paintMountedOverlays(canvas);

  Rect? characterRectInGlobal(int offset) =>
      _viewKey.currentState?.characterRectInGlobal(offset);

  Rect? viewportRectInGlobal() =>
      _viewKey.currentState?.viewportRectInGlobal();

  int get mountedChunkCount => _viewKey.currentState?.mountedChunkCount ?? 0;

  @override
  void initState() {
    super.initState();
    final initial = _body;
    _index = ReferenceLineIndex(initial);
    _selection = widget.viewport._selectionFor(initial);
    _notation = NotationTextController.fromValue(
      TextEditingValue(
        text: initial,
        composing: widget.source?.value.composing ?? TextRange.empty,
      ),
    );
    // A tab can also be remounted when the window crosses the split threshold.
    _scroll = ScrollController(
      initialScrollOffset: widget.viewport._offset,
      keepScrollOffset: false,
    )..addListener(_rememberScroll);
    if (widget.viewport._offset != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) clampManuscriptScroll(_scroll);
      });
    }
    widget.source?.addListener(_sourceChanged);
    _revealSearchHit();
  }

  void _revealSearchHit() {
    _highlightTimer?.cancel();
    final hit = widget.searchHit;
    final current = _index.body;
    _highlight =
        hit != null &&
            stillMatches(hit, (body: current, version: searchFingerprint(current)))
        ? hit.range
        : null;
    final range = _highlight;
    final request = widget.version;
    if (range == null) return;
    if (widget.viewport._lastSearchJump == request) {
      if (widget.temporaryHighlight) _highlight = null;
      return;
    }
    if (widget.temporaryHighlight) {
      _highlightTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _highlight = null);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _highlight != range || !identical(current, _index.body))
        return;
      _viewKey.currentState?.bringOffsetIntoView(
        range.start,
        onSettled: () {
          if (mounted && identical(current, _index.body)) {
            widget.viewport._lastSearchJump = request;
          }
        },
      );
    });
  }

  void _rememberScroll() {
    widget.viewport._offset = _scroll.offset;
    widget.onScroll?.call();
  }

  @override
  void didUpdateWidget(ManuscriptReferencePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source == widget.source &&
        oldWidget.version == widget.version)
      return;
    oldWidget.source?.removeListener(_sourceChanged);
    _refresh?.cancel();
    _queuedBody = null;
    _replaceBody(_body);
    widget.source?.addListener(_sourceChanged);
    _revealSearchHit();
  }

  void _sourceChanged() {
    final source = widget.source!.value;
    if (source.isComposingRangeValid && !source.composing.isCollapsed) {
      _refresh?.cancel();
      _queuedBody = null;
      return;
    }
    final nextBody = source.text;
    if (_queuedBody == nextBody) return;
    _refresh?.cancel();
    _queuedBody = null;
    if (_index.body == nextBody && !_notation.value.isComposingRangeValid) {
      return;
    }
    // Coalesce edits for this view only. The keyed pane disposes the timer
    // when its tab is hidden or closed.
    _queuedBody = nextBody;
    _refresh = Timer(const Duration(milliseconds: 350), () {
      _queuedBody = null;
      _replaceBody(nextBody);
    });
  }

  void _replaceBody(String nextBody) {
    if (_index.body == nextBody) {
      _notation.clearComposing();
      return;
    }
    // A display selection has no tracked edit ranges. Drop it when the
    // snapshot changes, rather than selecting unrelated text at old offsets.
    widget.viewport._selectionBody = null;
    _notation.value = TextEditingValue(text: nextBody);
    setState(() {
      _index = ReferenceLineIndex(nextBody);
      _selection = const TextSelection.collapsed(offset: -1);
      _highlight = null;
    });
  }

  @override
  void dispose() {
    widget.source?.removeListener(_sourceChanged);
    _refresh?.cancel();
    _highlightTimer?.cancel();
    _notation.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
        child: Text(
          l10nOf(context).deskReferenceReadOnlyHeader(widget.title),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
      const Divider(height: 1),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: ManuscriptViewport(
            controller: _scroll,
            child: ScrollConfiguration(
              behavior: const _ReferenceScrollBehavior(),
              child: Semantics(
                label: widget.title,
                child: VirtualReferenceView(
                  key: _viewKey,
                  index: _index,
                  scrollController: _scroll,
                  focusNode: _focus,
                  selection: _selection,
                  onSelectionChanged: setSelection,
                  notation: () => _notation.notation,
                  notationListenable: _notation.notationRepaint,
                  searchHit: _highlight,
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

// Keep this viewport's only scrollbar in the sibling gutter.
class _ReferenceScrollBehavior extends MaterialScrollBehavior {
  const _ReferenceScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
