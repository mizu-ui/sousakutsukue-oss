import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'manuscript_notation.dart';
import 'manuscript_search.dart';
import 'manuscript_viewport.dart';

/// Immutable chunk index over a manuscript body.
///
/// Splits by CRLF, LF, and CR (matching [parseManuscriptNotation]) and further
/// splits overly long lines into chunks of at most [maxChunkLength] UTF-16 code
/// units without breaking surrogate pairs. Never mutates or normalizes [body].
class ReferenceLineIndex {
  ReferenceLineIndex(
    this.body, {
    this.maxChunkLength = defaultMaxChunkLength,
  }) : assert(maxChunkLength >= 2) {
    final starts = <int>[];
    final displayEnds = <int>[];
    final ends = <int>[];
    final len = body.length;
    var lineStart = 0;

    void addLogicalLine(int start, int displayEnd, int lineEnd) {
      if (displayEnd - start <= maxChunkLength) {
        starts.add(start);
        displayEnds.add(displayEnd);
        ends.add(lineEnd);
        return;
      }
      var cursor = start;
      while (cursor < displayEnd) {
        var next = math.min(cursor + maxChunkLength, displayEnd);
        if (next < displayEnd && _isHighSurrogate(body.codeUnitAt(next - 1))) {
          next -= 1;
          if (next <= cursor) next = math.min(cursor + 2, displayEnd);
        }
        final isLast = next >= displayEnd;
        starts.add(cursor);
        displayEnds.add(next);
        ends.add(isLast ? lineEnd : next);
        cursor = next;
      }
    }

    var i = 0;
    while (i < len) {
      final unit = body.codeUnitAt(i);
      if (unit == 0x0A) {
        addLogicalLine(lineStart, i, i + 1);
        i += 1;
        lineStart = i;
      } else if (unit == 0x0D) {
        final next = (i + 1 < len && body.codeUnitAt(i + 1) == 0x0A)
            ? i + 2
            : i + 1;
        addLogicalLine(lineStart, i, next);
        i = next;
        lineStart = i;
      } else {
        i += 1;
      }
    }
    // Always include the trailing segment (handles empty body and trailing newline).
    addLogicalLine(lineStart, len, len);

    _starts = starts;
    _displayEnds = displayEnds;
    _ends = ends;
  }

  static const int defaultMaxChunkLength = 512;

  static bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

  final String body;
  final int maxChunkLength;
  late final List<int> _starts;
  late final List<int> _displayEnds;
  late final List<int> _ends;

  int get lineCount => _starts.length;

  int lineStart(int index) => _starts[index];

  int lineEnd(int index) => _displayEnds[index];

  int chunkEnd(int index) => _ends[index];

  String lineText(int index) => body.substring(_starts[index], _displayEnds[index]);

  /// Returns the chunk index containing UTF-16 [offset].
  int lineAtOffset(int offset) {
    final clamped = offset.clamp(0, body.length);
    var lo = 0;
    var hi = _starts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_starts[mid] <= clamped) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  /// Returns notation spans overlapping chunk [index], using binary search.
  List<NotationSpan> spansForLine(List<NotationSpan> spans, int index) {
    if (spans.isEmpty) return const [];
    final start = _starts[index];
    final end = _displayEnds[index];
    if (start == end) return const [];
    var lo = 0;
    var hi = spans.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (spans[mid].end <= start) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo >= spans.length || spans[lo].start >= end) return const [];
    final out = <NotationSpan>[];
    for (var i = lo; i < spans.length && spans[i].start < end; i++) {
      out.add(spans[i]);
    }
    return out;
  }
}

class VirtualReferenceView extends StatefulWidget {
  const VirtualReferenceView({
    required this.index,
    required this.scrollController,
    required this.focusNode,
    required this.selection,
    required this.onSelectionChanged,
    required this.notation,
    required this.notationListenable,
    this.searchHit,
    super.key,
  });

  final ReferenceLineIndex index;
  final ScrollController scrollController;
  final FocusNode focusNode;
  final TextSelection selection;
  final ValueChanged<TextSelection> onSelectionChanged;
  final List<NotationSpan> Function() notation;
  final Listenable notationListenable;
  final SearchRange? searchHit;

  @override
  State<VirtualReferenceView> createState() => VirtualReferenceViewState();
}

class VirtualReferenceViewState extends State<VirtualReferenceView> {
  final _mountedChunks = <int, _VirtualChunkItemState>{};
  final _viewportKey = GlobalKey();
  final _contextMenu = ContextMenuController();

  int? _dragBaseOffset;
  Offset? _lastDragGlobalPosition;
  Timer? _autoScrollTimer;
  int _jumpGeneration = 0;

  int get mountedChunkCount => _mountedChunks.length;

  @override
  void didUpdateWidget(covariant VirtualReferenceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.index, widget.index)) {
      _jumpGeneration += 1;
      _stopAutoScroll();
      _contextMenu.remove();
    }
  }

  @override
  void dispose() {
    _jumpGeneration += 1;
    _stopAutoScroll();
    _contextMenu.remove();
    _mountedChunks.clear();
    super.dispose();
  }

  void _registerChunk(int index, _VirtualChunkItemState state) {
    _mountedChunks[index] = state;
  }

  void _unregisterChunk(int index, _VirtualChunkItemState state) {
    if (identical(_mountedChunks[index], state)) {
      _mountedChunks.remove(index);
    }
  }

  String selectedText() {
    final sel = widget.selection;
    if (!sel.isValid || sel.isCollapsed) return '';
    final start = math.min(sel.baseOffset, sel.extentOffset).clamp(0, widget.index.body.length);
    final end = math.max(sel.baseOffset, sel.extentOffset).clamp(0, widget.index.body.length);
    if (start >= end) return '';
    return widget.index.body.substring(start, end);
  }

  Future<void> copySelection() async {
    final text = selectedText();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
  }

  void selectAll() {
    widget.onSelectionChanged(
      TextSelection(baseOffset: 0, extentOffset: widget.index.body.length),
    );
  }

  /// Paints all currently mounted chunk overlays onto [canvas] for verification.
  void paintMountedOverlays(Canvas canvas) {
    for (final state in _mountedChunks.values) {
      state.paintOverlayTo(canvas);
    }
  }

  /// Returns global bounding rect for [offset] if its chunk is mounted, else null.
  Rect? characterRectInGlobal(int offset) {
    final chunkIndex = widget.index.lineAtOffset(offset);
    final state = _mountedChunks[chunkIndex];
    if (state == null || !state.mounted) return null;
    return state.characterRectInGlobal(offset);
  }

  /// Returns the viewport global rect, or null if not laid out.
  Rect? viewportRectInGlobal() {
    final box = _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Scrolls the viewport so the character at [offset] is visible.
  ///
  /// Uses exact character geometry when the target chunk is mounted, and
  /// iterative convergence with generation checks when unmounted.
  bool bringOffsetIntoView(int offset, {VoidCallback? onSettled}) {
    if (!widget.scrollController.hasClients) return false;
    final gen = ++_jumpGeneration;
    final targetChunk = widget.index.lineAtOffset(offset);
    if (_scrollToMountedOffset(targetChunk, offset)) {
      onSettled?.call();
      return true;
    }
    final position = widget.scrollController.position;
    if (position.maxScrollExtent <= 0) {
      onSettled?.call();
      return true;
    }
    final fraction = widget.index.lineCount <= 1
        ? 0.0
        : targetChunk / (widget.index.lineCount - 1);
    final estimate = (position.maxScrollExtent * fraction).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    widget.scrollController.jumpTo(estimate);
    _scheduleJumpConverge(gen, targetChunk, offset, 6, onSettled);
    return true;
  }

  void _scheduleJumpConverge(
    int generation,
    int targetChunk,
    int offset,
    int remainingAttempts,
    VoidCallback? onSettled,
  ) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _jumpGeneration) return;
      if (!widget.scrollController.hasClients) return;
      if (_scrollToMountedOffset(targetChunk, offset)) {
        onSettled?.call();
        return;
      }
      if (remainingAttempts <= 0 || _mountedChunks.isEmpty) {
        onSettled?.call();
        return;
      }
      final keys = _mountedChunks.keys;
      final minMounted = keys.reduce(math.min);
      final maxMounted = keys.reduce(math.max);
      final pos = widget.scrollController.position;
      final step = math.max(pos.viewportDimension * 0.8, 120.0);
      double nextOffset;
      if (targetChunk < minMounted) {
        final distanceRatio = minMounted > 0
            ? (minMounted - targetChunk) / minMounted
            : 0.5;
        final delta = math.max(step, pos.pixels * distanceRatio);
        nextOffset = (pos.pixels - delta).clamp(
          pos.minScrollExtent,
          pos.maxScrollExtent,
        );
      } else if (targetChunk > maxMounted) {
        final remainingChunks = math.max(1, widget.index.lineCount - 1 - maxMounted);
        final distanceRatio = (targetChunk - maxMounted) / remainingChunks;
        final delta = math.max(step, (pos.maxScrollExtent - pos.pixels) * distanceRatio);
        nextOffset = (pos.pixels + delta).clamp(
          pos.minScrollExtent,
          pos.maxScrollExtent,
        );
      } else {
        onSettled?.call();
        return;
      }
      if ((nextOffset - pos.pixels).abs() < 1.0) {
        onSettled?.call();
        return;
      }
      widget.scrollController.jumpTo(nextOffset);
      _scheduleJumpConverge(
        generation,
        targetChunk,
        offset,
        remainingAttempts - 1,
        onSettled,
      );
    });
  }

  bool _scrollToMountedOffset(int chunkIndex, int offset) {
    final state = _mountedChunks[chunkIndex];
    if (state == null || !state.mounted) return false;
    final viewport = viewportRectInGlobal();
    final charRect = state.characterRectInGlobal(offset);
    if (viewport == null || charRect == null) return false;
    if (charRect.top >= viewport.top && charRect.bottom <= viewport.bottom) {
      return true;
    }
    final pos = widget.scrollController.position;
    final desiredTop = viewport.top + viewport.height * 0.25;
    final delta = charRect.top - desiredTop;
    final target = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    widget.scrollController.jumpTo(target);
    return true;
  }

  int? _offsetAtGlobal(Offset global) {
    if (_mountedChunks.isEmpty) return null;
    _VirtualChunkItemState? nearest;
    double bestDistance = double.infinity;
    for (final state in _mountedChunks.values) {
      if (!state.mounted) continue;
      final box = state.context.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final topLeft = box.localToGlobal(Offset.zero);
      final bottom = topLeft.dy + box.size.height;
      final distance = global.dy < topLeft.dy
          ? topLeft.dy - global.dy
          : global.dy > bottom
              ? global.dy - bottom
              : 0.0;
      if (distance < bestDistance) {
        bestDistance = distance;
        nearest = state;
        if (distance == 0.0) break;
      }
    }
    return nearest?.offsetAtGlobal(global);
  }

  TextSelection _wordSelectionAt(int offset) {
    final body = widget.index.body;
    if (body.isEmpty) return const TextSelection.collapsed(offset: 0);
    final chunkIdx = widget.index.lineAtOffset(offset);
    final startBound = widget.index.lineStart(chunkIdx);
    final endBound = widget.index.lineEnd(chunkIdx);
    if (startBound == endBound) {
      return TextSelection.collapsed(offset: startBound);
    }
    var start = offset.clamp(startBound, endBound);
    var end = start;
    if (start == endBound && start > startBound) {
      start -= 1;
    }
    // Expand up to a small punctuation/whitespace boundary for touch selection.
    bool isBoundary(int unit) =>
        unit == 0x20 ||
        unit == 0x3000 ||
        unit == 0x3001 ||
        unit == 0x3002 ||
        unit == 0x0A ||
        unit == 0x0D;
    while (start > startBound && !isBoundary(body.codeUnitAt(start - 1))) {
      start -= 1;
    }
    if (end == start && end < endBound) end += 1;
    while (end < endBound && !isBoundary(body.codeUnitAt(end))) {
      end += 1;
    }
    // Never split a surrogate pair.
    if (start > startBound &&
        ReferenceLineIndex._isHighSurrogate(body.codeUnitAt(start - 1))) {
      start -= 1;
    }
    if (end < endBound &&
        end > start &&
        ReferenceLineIndex._isHighSurrogate(body.codeUnitAt(end - 1))) {
      end += 1;
    }
    return TextSelection(baseOffset: start, extentOffset: end);
  }

  void _showContextMenu(Offset globalPosition) {
    if (!mounted) return;
    final hasSelection =
        widget.selection.isValid && !widget.selection.isCollapsed;
    final items = <ContextMenuButtonItem>[
      if (hasSelection)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.copy,
          onPressed: () {
            _contextMenu.remove();
            unawaited(copySelection());
          },
        ),
      if (widget.index.body.isNotEmpty)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.selectAll,
          onPressed: () {
            selectAll();
            _contextMenu.remove();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _showContextMenu(globalPosition);
            });
          },
        ),
    ];
    if (items.isEmpty) return;
    _contextMenu.show(
      context: context,
      contextMenuBuilder: (ctx) => AdaptiveTextSelectionToolbar.buttonItems(
        anchors: TextSelectionToolbarAnchors(primaryAnchor: globalPosition),
        buttonItems: items,
      ),
    );
  }

  void _handleMouseDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse || event.buttons != 1) return;
    _contextMenu.remove();
    widget.focusNode.requestFocus();
    final offset = _offsetAtGlobal(event.position);
    _dragBaseOffset = offset;
    _lastDragGlobalPosition = event.position;
    if (offset != null) {
      widget.onSelectionChanged(TextSelection.collapsed(offset: offset));
    }
  }

  void _handleMouseMove(PointerMoveEvent event) {
    if (_dragBaseOffset == null || event.kind != PointerDeviceKind.mouse) return;
    _lastDragGlobalPosition = event.position;
    _updateDragSelection(event.position);
    _maybeAutoScroll(event.position);
  }

  void _handleMouseUp(PointerEvent event) {
    if (_dragBaseOffset == null) return;
    _dragBaseOffset = null;
    _lastDragGlobalPosition = null;
    _stopAutoScroll();
  }

  void _updateDragSelection(Offset globalPosition) {
    final base = _dragBaseOffset;
    if (base == null) return;
    final extent = _offsetAtGlobal(globalPosition);
    if (extent != null) {
      widget.onSelectionChanged(
        TextSelection(baseOffset: base, extentOffset: extent),
      );
    }
  }

  void _maybeAutoScroll(Offset globalPosition) {
    final viewport = viewportRectInGlobal();
    if (viewport == null || !widget.scrollController.hasClients) {
      _stopAutoScroll();
      return;
    }
    const edgeMargin = 24.0;
    final nearTop = globalPosition.dy < viewport.top + edgeMargin;
    final nearBottom = globalPosition.dy > viewport.bottom - edgeMargin;
    if (!nearTop && !nearBottom) {
      _stopAutoScroll();
      return;
    }
    _autoScrollTimer ??= Timer.periodic(
      const Duration(milliseconds: 50),
      (_) {
        if (!mounted || _dragBaseOffset == null || _lastDragGlobalPosition == null) {
          _stopAutoScroll();
          return;
        }
        final vp = viewportRectInGlobal();
        if (vp == null || !widget.scrollController.hasClients) {
          _stopAutoScroll();
          return;
        }
        final pos = widget.scrollController.position;
        final dy = _lastDragGlobalPosition!.dy;
        double delta = 0;
        if (dy < vp.top + edgeMargin) {
          delta = -32.0;
        } else if (dy > vp.bottom - edgeMargin) {
          delta = 32.0;
        }
        if (delta == 0) {
          _stopAutoScroll();
          return;
        }
        final next = (pos.pixels + delta).clamp(
          pos.minScrollExtent,
          pos.maxScrollExtent,
        );
        if ((next - pos.pixels).abs() < 0.5) return;
        widget.scrollController.jumpTo(next);
        _updateDragSelection(_lastDragGlobalPosition!);
      },
    );
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
  }

  @override
  Widget build(BuildContext context) {
    final resolvedStyle = DefaultTextStyle.of(
      context,
    ).style.merge(manuscriptTextStyle(context));
    final textDirection = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final warning = Theme.of(context).colorScheme.error;
    final selectionColor = Theme.of(
      context,
    ).colorScheme.primary.withValues(alpha: 0.28);
    final minLineHeight =
        scaler.scale(resolvedStyle.fontSize ?? 17) * (resolvedStyle.height ?? 1.7);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyA, control: true):
            selectAll,
        const SingleActivator(LogicalKeyboardKey.keyC, control: true):
            copySelection,
        const SingleActivator(LogicalKeyboardKey.keyA, meta: true): selectAll,
        const SingleActivator(LogicalKeyboardKey.keyC, meta: true):
            copySelection,
      },
      child: Focus(
        focusNode: widget.focusNode,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _handleMouseDown,
          onPointerMove: _handleMouseMove,
          onPointerUp: _handleMouseUp,
          onPointerCancel: _handleMouseUp,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapDown: (details) {
              _contextMenu.remove();
              widget.focusNode.requestFocus();
              if (details.kind != PointerDeviceKind.mouse) {
                final offset = _offsetAtGlobal(details.globalPosition);
                if (offset != null) {
                  widget.onSelectionChanged(
                    TextSelection.collapsed(offset: offset),
                  );
                }
              }
            },
            onLongPressStart: (details) {
              widget.focusNode.requestFocus();
              final offset = _offsetAtGlobal(details.globalPosition);
              if (offset != null) {
                final nextSel = _wordSelectionAt(offset);
                widget.onSelectionChanged(nextSel);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _showContextMenu(details.globalPosition);
                });
              }
            },
            onSecondaryTapDown: (details) {
              widget.focusNode.requestFocus();
              if (!widget.selection.isValid || widget.selection.isCollapsed) {
                final offset = _offsetAtGlobal(details.globalPosition);
                if (offset != null) {
                  widget.onSelectionChanged(_wordSelectionAt(offset));
                }
              }
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _showContextMenu(details.globalPosition);
              });
            },
            child: ListenableBuilder(
              listenable: widget.notationListenable,
              builder: (context, _) {
                final allSpans = widget.notation();
                return KeyedSubtree(
                  key: _viewportKey,
                  child: ListView.builder(
                    controller: widget.scrollController,
                    itemCount: widget.index.lineCount,
                    itemBuilder: (context, index) {
                      final lineStart = widget.index.lineStart(index);
                      final lineEnd = widget.index.lineEnd(index);
                      final text = widget.index.lineText(index);
                      final lineSpans = widget.index.spansForLine(
                        allSpans,
                        index,
                      );
                      return _VirtualChunkItem(
                        owner: this,
                        chunkIndex: index,
                        text: text,
                        lineStart: lineStart,
                        lineEnd: lineEnd,
                        resolvedStyle: resolvedStyle,
                        textDirection: textDirection,
                        scaler: scaler,
                        minLineHeight: minLineHeight,
                        spans: lineSpans,
                        searchHit: widget.searchHit,
                        selection: widget.selection,
                        warningColor: warning,
                        selectionColor: selectionColor,
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _VirtualChunkItem extends StatefulWidget {
  const _VirtualChunkItem({
    required this.owner,
    required this.chunkIndex,
    required this.text,
    required this.lineStart,
    required this.lineEnd,
    required this.resolvedStyle,
    required this.textDirection,
    required this.scaler,
    required this.minLineHeight,
    required this.spans,
    required this.searchHit,
    required this.selection,
    required this.warningColor,
    required this.selectionColor,
  });

  final VirtualReferenceViewState owner;
  final int chunkIndex;
  final String text;
  final int lineStart;
  final int lineEnd;
  final TextStyle resolvedStyle;
  final TextDirection textDirection;
  final TextScaler scaler;
  final double minLineHeight;
  final List<NotationSpan> spans;
  final SearchRange? searchHit;
  final TextSelection selection;
  final Color warningColor;
  final Color selectionColor;

  @override
  State<_VirtualChunkItem> createState() => _VirtualChunkItemState();
}

class _VirtualChunkItemState extends State<_VirtualChunkItem> {
  _ReferenceLineOverlayPainter? _lastPainter;

  @override
  void initState() {
    super.initState();
    widget.owner._registerChunk(widget.chunkIndex, this);
  }

  @override
  void didUpdateWidget(covariant _VirtualChunkItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chunkIndex != widget.chunkIndex ||
        !identical(oldWidget.owner, widget.owner)) {
      oldWidget.owner._unregisterChunk(oldWidget.chunkIndex, this);
      widget.owner._registerChunk(widget.chunkIndex, this);
    }
  }

  @override
  void dispose() {
    widget.owner._unregisterChunk(widget.chunkIndex, this);
    super.dispose();
  }

  void paintOverlayTo(Canvas canvas) {
    final painter = _lastPainter;
    if (painter == null) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    painter.paint(canvas, box.size);
  }

  int offsetAtGlobal(Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return widget.lineStart;
    if (widget.text.isEmpty) return widget.lineStart;
    final local = box.globalToLocal(global);
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: widget.resolvedStyle),
      textDirection: widget.textDirection,
      textScaler: widget.scaler,
    );
    try {
      painter.layout(maxWidth: box.size.width);
      final pos = painter.getPositionForOffset(local);
      return (widget.lineStart + pos.offset).clamp(
        widget.lineStart,
        widget.lineEnd,
      );
    } finally {
      painter.dispose();
    }
  }

  Rect? characterRectInGlobal(int offset) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final topLeft = box.localToGlobal(Offset.zero);
    if (widget.text.isEmpty) {
      return topLeft & Size(math.max(1.0, box.size.width), widget.minLineHeight);
    }
    final localOffset = (offset - widget.lineStart).clamp(0, widget.text.length);
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: widget.resolvedStyle),
      textDirection: widget.textDirection,
      textScaler: widget.scaler,
    );
    try {
      painter.layout(maxWidth: box.size.width);
      final caret = painter.getOffsetForCaret(
        TextPosition(offset: localOffset),
        Rect.zero,
      );
      final height = painter.preferredLineHeight;
      return Rect.fromLTWH(
        topLeft.dx + caret.dx,
        topLeft.dy + caret.dy,
        1.0,
        height,
      );
    } finally {
      painter.dispose();
    }
  }

  bool _overlaps(SearchRange? range, int start, int end) =>
      range != null && range.start < end && range.end > start;

  bool _selectionOverlaps(TextSelection sel, int start, int end) {
    if (!sel.isValid || sel.isCollapsed) return false;
    final a = math.min(sel.baseOffset, sel.extentOffset);
    final b = math.max(sel.baseOffset, sel.extentOffset);
    return a < end && b > start;
  }

  @override
  Widget build(BuildContext context) {
    final hasOverlay =
        widget.spans.isNotEmpty ||
        _overlaps(widget.searchHit, widget.lineStart, widget.lineEnd) ||
        _selectionOverlaps(widget.selection, widget.lineStart, widget.lineEnd);
    final textChild = ConstrainedBox(
      constraints: BoxConstraints(minHeight: widget.minLineHeight),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          widget.text,
          style: widget.resolvedStyle,
          textDirection: widget.textDirection,
          textScaler: widget.scaler,
          softWrap: true,
        ),
      ),
    );
    if (!hasOverlay) {
      _lastPainter = null;
      return textChild;
    }
    final painter = _ReferenceLineOverlayPainter(
      text: widget.text,
      style: widget.resolvedStyle,
      textDirection: widget.textDirection,
      scaler: widget.scaler,
      lineStart: widget.lineStart,
      lineEnd: widget.lineEnd,
      spans: widget.spans,
      searchHit: widget.searchHit,
      selection: widget.selection,
      warningColor: widget.warningColor,
      selectionColor: widget.selectionColor,
    );
    _lastPainter = painter;
    return CustomPaint(
      painter: painter,
      child: textChild,
    );
  }
}

class _ReferenceLineOverlayPainter extends CustomPainter {
  _ReferenceLineOverlayPainter({
    required this.text,
    required this.style,
    required this.textDirection,
    required this.scaler,
    required this.lineStart,
    required this.lineEnd,
    required this.spans,
    required this.searchHit,
    required this.selection,
    required this.warningColor,
    required this.selectionColor,
  });

  final String text;
  final TextStyle style;
  final TextDirection textDirection;
  final TextScaler scaler;
  final int lineStart;
  final int lineEnd;
  final List<NotationSpan> spans;
  final SearchRange? searchHit;
  final TextSelection selection;
  final Color warningColor;
  final Color selectionColor;

  static final _rubyPaint = Paint()..color = const Color(0x427c49bd);
  static final _emphasisPaint = Paint()..color = const Color(0x42009b80);
  static final _findPaint = Paint()..color = const Color(0x907f9900);

  @override
  void paint(Canvas canvas, Size size) {
    if (text.isEmpty || size.isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: scaler,
    );
    try {
      painter.layout(maxWidth: size.width);
      void fillRange(
        int globalStart,
        int globalEnd,
        Paint paint, {
        bool warn = false,
      }) {
        final localStart = (globalStart - lineStart).clamp(0, text.length);
        final localEnd = (globalEnd - lineStart).clamp(0, text.length);
        if (localStart >= localEnd) return;
        for (final box in painter.getBoxesForSelection(
          TextSelection(baseOffset: localStart, extentOffset: localEnd),
        )) {
          final rect = box.toRect();
          if (rect.isEmpty) continue;
          canvas.drawRect(rect, paint);
          if (warn) {
            final warnPaint = Paint()..color = warningColor;
            final bottom = rect.bottom;
            for (var x = rect.left; x < rect.right; x += 4) {
              canvas.drawRect(
                Rect.fromLTRB(x, bottom - 1, math.min(x + 2, rect.right), bottom),
                warnPaint,
              );
            }
          }
        }
      }

      for (final span in spans) {
        final paint = switch (span.kind) {
          NotationKind.ruby => _rubyPaint,
          NotationKind.emphasis => _emphasisPaint,
          NotationKind.invalid =>
            Paint()..color = warningColor.withValues(alpha: 0.18),
        };
        fillRange(span.start, span.end, paint, warn: span.issue != null);
      }
      if (searchHit case final hit?) {
        fillRange(hit.start, hit.end, _findPaint);
      }
      if (selection.isValid && !selection.isCollapsed) {
        fillRange(
          math.min(selection.baseOffset, selection.extentOffset),
          math.max(selection.baseOffset, selection.extentOffset),
          Paint()..color = selectionColor,
        );
      }
    } finally {
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _ReferenceLineOverlayPainter old) =>
      old.text != text ||
      old.style != style ||
      old.textDirection != textDirection ||
      old.scaler != scaler ||
      old.spans != spans ||
      old.searchHit != searchHit ||
      old.selection != selection ||
      old.warningColor != warningColor ||
      old.selectionColor != selectionColor;
}
