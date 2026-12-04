import 'dart:math' as math;

// The bundled Material library is available in the pinned offline Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'app_l10n.dart';
import 'author_diff.dart';
import 'manuscript_viewport.dart';

/// Maximum UTF-16 code units highlighted visually for a single jumped hunk so
/// very long changes never flood the entire viewport with highlight color.
const int maxPreviewHighlightUnits = 320;

/// Lightweight, read-only manuscript preview with synchronized logical line
/// numbers, wrapped-line alignment, native text selection/copy, and
/// deterministic hunk-jump highlighting.
///
/// Design invariants:
/// - Never mutates [body] (line numbers and highlights are display-only).
/// - Uses a single read-only [EditableText] inside [ManuscriptViewport] so
///   120k+ UTF-16 manuscripts do not allocate per-line widgets or rebuild
///   Skia paragraphs on scroll, jump, or highlight changes.
class AuthorReviewPreview extends StatefulWidget {
  const AuthorReviewPreview({
    required this.body,
    this.highlightRange,
    this.jumpNonce = 0,
    this.onClearHighlight,
    super.key,
  });

  final String body;
  final PreviewHunkRange? highlightRange;

  /// Monotonically incremented whenever the caller requests an explicit jump
  /// to [highlightRange], ensuring repeated jumps to the same hunk still scroll
  /// and preventing stale jumps after preview updates.
  final int jumpNonce;

  final VoidCallback? onClearHighlight;

  @override
  State<AuthorReviewPreview> createState() => AuthorReviewPreviewState();
}

class AuthorReviewPreviewState extends State<AuthorReviewPreview> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final GlobalKey<EditableTextState> _editableKey =
      GlobalKey<EditableTextState>();

  String _cachedBody = '';
  List<int> _lineStarts = const [0];
  int _currentLine = 1;
  int _lastExecutedJumpNonce = 0;
  int _pendingJumpToken = 0;

  @visibleForTesting
  ScrollController get scrollController => _scrollController;

  @visibleForTesting
  List<int> get lineStarts => _lineStarts;

  @visibleForTesting
  RenderEditable? get renderEditable =>
      _editableKey.currentState?.renderEditable;

  @override
  void initState() {
    super.initState();
    _syncBody(widget.body);
    _controller.addListener(_onSelectionChanged);
    if (widget.highlightRange != null && widget.jumpNonce > 0) {
      _scheduleJump(widget.highlightRange!, widget.jumpNonce);
    }
  }

  @override
  void didUpdateWidget(AuthorReviewPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bodyChanged = oldWidget.body != widget.body;
    if (bodyChanged) {
      _syncBody(widget.body);
    }
    if (widget.highlightRange != null &&
        widget.jumpNonce > 0 &&
        (widget.jumpNonce != _lastExecutedJumpNonce ||
            bodyChanged ||
            oldWidget.highlightRange?.hunkId !=
                widget.highlightRange?.hunkId)) {
      _scheduleJump(widget.highlightRange!, widget.jumpNonce);
    }
  }

  @override
  void dispose() {
    _pendingJumpToken++;
    _controller.removeListener(_onSelectionChanged);
    _controller.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _syncBody(String nextBody) {
    _cachedBody = nextBody;
    _lineStarts = computeLogicalLineStarts(nextBody);
    if (_controller.text != nextBody) {
      _controller.value = TextEditingValue(
        text: nextBody,
        selection: const TextSelection.collapsed(offset: 0),
      );
    }
    _currentLine = lineNumberAtOffset(
      _lineStarts,
      _controller.selection.extentOffset.clamp(0, nextBody.length),
    );
  }

  void _onSelectionChanged() {
    final extent = _controller.selection.extentOffset;
    if (extent < 0) return;
    final nextLine = lineNumberAtOffset(
      _lineStarts,
      extent.clamp(0, _cachedBody.length),
    );
    if (nextLine != _currentLine) {
      setState(() => _currentLine = nextLine);
    }
  }

  void _scheduleJump(PreviewHunkRange range, int nonce) {
    final token = ++_pendingJumpToken;
    _attemptJump(range, nonce, token, remainingRetries: 4);
  }

  void _attemptJump(
    PreviewHunkRange range,
    int nonce,
    int token, {
    required int remainingRetries,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _pendingJumpToken) return;
      final render = _editableKey.currentState?.renderEditable;
      if (render == null ||
          !render.attached ||
          !render.hasSize ||
          !_scrollController.hasClients ||
          !_scrollController.position.hasContentDimensions) {
        if (remainingRetries > 0) {
          _attemptJump(
            range,
            nonce,
            token,
            remainingRetries: remainingRetries - 1,
          );
        }
        return;
      }

      final clampedOffset = range.resultStart.clamp(0, _cachedBody.length);
      final caret = render.getLocalRectForCaret(
        TextPosition(offset: clampedOffset),
      );
      final position = _scrollController.position;
      final absoluteY = position.pixels + caret.top;
      final desiredTopMargin = position.viewportDimension * 0.25;
      final targetPixels = (absoluteY - desiredTopMargin).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      _scrollController.jumpTo(targetPixels);
      _lastExecutedJumpNonce = nonce;
      final jumpedLine = lineNumberAtOffset(_lineStarts, clampedOffset);
      if (_currentLine != jumpedLine) {
        setState(() => _currentLine = jumpedLine);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    const labelSize = 11.0;
    final totalLines = _lineStarts.length;
    final gutterWidth = math.max(
      44.0,
      10 + textScaler.scale(labelSize) * 0.68 * totalLines.toString().length,
    );
    final statusStyle = theme.textTheme.labelSmall;
    final highlight = widget.highlightRange;
    final textStyle = manuscriptTextStyle(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              SizedBox(width: gutterWidth),
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      l10nOf(context).lineStatus(_currentLine, totalLines),
                      key: const ValueKey('preview-line-status'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: statusStyle,
                    ),
                    if (highlight != null)
                      Container(
                        key: const ValueKey('preview-jump-banner'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: highlight.isSelected
                              ? scheme.primaryContainer
                              : scheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _jumpBannerLabel(l10nOf(context), highlight),
                                softWrap: true,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: highlight.isSelected
                                      ? scheme.onPrimaryContainer
                                      : scheme.onTertiaryContainer,
                                ),
                              ),
                            ),
                            if (widget.onClearHighlight != null) ...[
                              const SizedBox(width: 4),
                              InkWell(
                                key: const ValueKey('preview-clear-highlight'),
                                onTap: widget.onClearHighlight,
                                child: Icon(
                                  Icons.close,
                                  size: 14,
                                  color: highlight.isSelected
                                      ? scheme.onPrimaryContainer
                                      : scheme.onTertiaryContainer,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
              color: scheme.surface,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return ManuscriptViewport(
                    controller: _scrollController,
                    gutter: SizedBox(
                      key: const ValueKey('preview-line-gutter'),
                      width: gutterWidth,
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _PreviewLineGutterPainter(
                              editable: () =>
                                  _editableKey.currentState?.renderEditable,
                              scroll: _scrollController,
                              starts: _lineStarts,
                              currentLine: _currentLine,
                              highlightRange: highlight,
                              scaler: textScaler,
                              color: scheme.onSurfaceVariant,
                              activeColor: scheme.primary,
                              unselectedAccentColor: scheme.tertiary,
                              dividerColor: scheme.outlineVariant,
                              textWidth: constraints.maxWidth - gutterWidth,
                              labelSize: labelSize,
                            ),
                          ),
                        ),
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (highlight != null)
                          IgnorePointer(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                key: const ValueKey('preview-highlight-overlay'),
                                painter: _PreviewHighlightPainter(
                                  editable: () =>
                                      _editableKey.currentState?.renderEditable,
                                  scroll: _scrollController,
                                  bodyLength: _cachedBody.length,
                                  body: _cachedBody,
                                  range: highlight,
                                  fillColor: (highlight.isSelected
                                          ? scheme.primary
                                          : scheme.tertiary)
                                      .withValues(
                                        alpha:
                                            theme.brightness == Brightness.dark
                                            ? 0.28
                                            : 0.16,
                                      ),
                                  borderColor: highlight.isSelected
                                      ? scheme.primary
                                      : scheme.tertiary,
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: EditableText(
                            key: _editableKey,
                            controller: _controller,
                            focusNode: _focusNode,
                            scrollController: _scrollController,
                            style: textStyle,
                            cursorColor: scheme.primary,
                            backgroundCursorColor: scheme.surfaceContainerHighest,
                            selectionColor: scheme.primary.withValues(
                              alpha: 0.25,
                            ),
                            readOnly: true,
                            showCursor: false,
                            maxLines: null,
                            selectionControls: materialTextSelectionControls,
                            enableInteractiveSelection: true,
                            scrollPhysics: const ClampingScrollPhysics(),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  static String _jumpBannerLabel(AppLocalizations l10n, PreviewHunkRange range) {
    final num = range.hunkIndex + 1;
    final lineText = range.resultLineStart == range.resultLineEnd
        ? l10n.previewSingleLine(range.resultLineStart)
        : l10n.previewLineRange(range.resultLineEnd, range.resultLineStart);
    if (!range.isSelected) {
      return l10n.previewJumpUnselected(lineText, num);
    }
    if (range.isBoundaryOnly) {
      return l10n.previewJumpDeletionBoundary(lineText, num);
    }
    return l10n.previewJumpAdopted(lineText, num);
  }
}

class _PreviewLineGutterPainter extends CustomPainter {
  _PreviewLineGutterPainter({
    required this.editable,
    required this.scroll,
    required this.starts,
    required this.currentLine,
    required this.highlightRange,
    required this.scaler,
    required this.color,
    required this.activeColor,
    required this.unselectedAccentColor,
    required this.dividerColor,
    required this.textWidth,
    required this.labelSize,
  }) : super(repaint: scroll);

  final RenderEditable? Function() editable;
  final ScrollController scroll;
  final List<int> starts;
  final int currentLine;
  final PreviewHunkRange? highlightRange;
  final TextScaler scaler;
  final Color color;
  final Color activeColor;
  final Color unselectedAccentColor;
  final Color dividerColor;
  final double textWidth;
  final double labelSize;

  @override
  void paint(Canvas canvas, Size size) {
    // Draw subtle right separator between gutter and preview body.
    final dividerPaint = Paint()
      ..color = dividerColor.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(size.width - 0.5, 0),
      Offset(size.width - 0.5, size.height),
      dividerPaint,
    );

    final render = editable();
    if (render == null || !render.attached || !render.hasSize) return;

    // Vertical padding of EditableText inside Stack is 8.0.
    const topPad = 8.0;

    int lineAtHeight(double dy) => lineNumberAtOffset(
      starts,
      render
          .getPositionForPoint(render.localToGlobal(Offset(0, dy - topPad)))
          .offset,
    );

    final first = lineAtHeight(-render.preferredLineHeight);
    final last = lineAtHeight(size.height + render.preferredLineHeight);

    final linesToDraw = <int>{};
    for (
      var line = first == 1 ? 1 : ((first + 9) ~/ 10) * 10;
      line <= last;
      line = line == 1 ? 10 : line + 10
    ) {
      if (line >= 1 && line <= starts.length) {
        linesToDraw.add(line);
      }
    }
    if (currentLine >= first &&
        currentLine <= last &&
        currentLine >= 1 &&
        currentLine <= starts.length) {
      linesToDraw.add(currentLine);
    }
    final hl = highlightRange;
    if (hl != null &&
        hl.resultLineStart >= first &&
        hl.resultLineStart <= last &&
        hl.resultLineStart >= 1 &&
        hl.resultLineStart <= starts.length) {
      linesToDraw.add(hl.resultLineStart);
    }

    final sortedLines = linesToDraw.toList()..sort();
    final label = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    try {
      // Draw a left accent bar for the jumped target line.
      if (hl != null &&
          hl.resultLineStart >= first &&
          hl.resultLineStart <= last &&
          hl.resultLineStart >= 1 &&
          hl.resultLineStart <= starts.length) {
        final caret = render.getLocalRectForCaret(
          TextPosition(offset: starts[hl.resultLineStart - 1]),
        );
        final accent = hl.isSelected ? activeColor : unselectedAccentColor;
        final barRect = Rect.fromLTWH(
          0,
          caret.top + topPad,
          3.5,
          math.max(caret.height, render.preferredLineHeight),
        );
        canvas.drawRect(barRect, Paint()..color = accent);
      }

      for (final line in sortedLines) {
        final caret = render.getLocalRectForCaret(
          TextPosition(offset: starts[line - 1]),
        );
        final isTarget = hl != null && line == hl.resultLineStart;
        final isActive = line == currentLine;
        final textColor = isTarget
            ? (hl.isSelected ? activeColor : unselectedAccentColor)
            : isActive
            ? activeColor
            : color;
        label.text = TextSpan(
          text: '$line',
          style: TextStyle(
            color: textColor,
            fontSize: labelSize,
            fontWeight: isTarget || isActive
                ? FontWeight.bold
                : FontWeight.normal,
          ),
        );
        label.layout();
        label.paint(
          canvas,
          Offset(
            size.width - label.width - 7,
            caret.center.dy + topPad - label.height / 2,
          ),
        );
      }
    } finally {
      canvas.restore();
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _PreviewLineGutterPainter old) =>
      old.starts != starts ||
      old.currentLine != currentLine ||
      old.highlightRange != highlightRange ||
      old.scroll != scroll ||
      old.scaler != scaler ||
      old.color != color ||
      old.activeColor != activeColor ||
      old.unselectedAccentColor != unselectedAccentColor ||
      old.dividerColor != dividerColor ||
      old.textWidth != textWidth ||
      old.labelSize != labelSize;
}

class _PreviewHighlightPainter extends CustomPainter {
  _PreviewHighlightPainter({
    required this.editable,
    required this.scroll,
    required this.bodyLength,
    required this.body,
    required this.range,
    required this.fillColor,
    required this.borderColor,
  }) : super(repaint: scroll);

  final RenderEditable? Function() editable;
  final ScrollController scroll;
  final int bodyLength;
  final String body;
  final PreviewHunkRange range;
  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final render = editable();
    if (render == null || !render.attached || !render.hasSize) return;

    const leftPad = 10.0;
    const topPad = 8.0;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    try {
      final start = range.resultStart.clamp(0, bodyLength);
      var end = range.resultEnd.clamp(start, bodyLength);

      if (start == end) {
        // Zero-length deletion/unselected-insertion boundary indicator.
        final caret = render.getLocalRectForCaret(TextPosition(offset: start));
        final y = caret.top + topPad;
        final linePaint = Paint()
          ..color = borderColor
          ..strokeWidth = 2.0;
        canvas.drawLine(Offset(leftPad, y), Offset(size.width - 10, y), linePaint);
        final marker = Rect.fromLTWH(
          leftPad - 4,
          y,
          3.5,
          math.max(caret.height, render.preferredLineHeight),
        );
        canvas.drawRect(marker, Paint()..color = borderColor);
        return;
      }

      // Cap highlight length so very large hunks never flood the whole screen.
      if (end - start > maxPreviewHighlightUnits) {
        end = start + maxPreviewHighlightUnits;
        if (end < bodyLength &&
            (body.codeUnitAt(end) & 0xFC00) == 0xDC00) {
          end--;
        }
      }

      final boxes = render.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
      );
      final fillPaint = Paint()..color = fillColor;
      final accentPaint = Paint()..color = borderColor;
      for (var i = 0; i < boxes.length; i++) {
        final r = boxes[i].toRect().shift(const Offset(leftPad, topPad));
        if (r.bottom < 0 || r.top > size.height) continue;
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(3)),
          fillPaint,
        );
        if (i == 0) {
          canvas.drawRect(
            Rect.fromLTWH(leftPad - 4, r.top, 3, r.height),
            accentPaint,
          );
        }
      }
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _PreviewHighlightPainter old) =>
      old.range != range ||
      old.bodyLength != bodyLength ||
      old.fillColor != fillColor ||
      old.borderColor != borderColor ||
      old.scroll != scroll;
}
