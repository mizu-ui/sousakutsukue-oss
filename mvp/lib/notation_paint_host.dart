import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'manuscript_notation.dart';
import 'manuscript_search.dart';
import 'notation_text_controller.dart';

/// Uses the existing paragraph geometry without changing its text or spans.
class NotationPaintHost extends StatefulWidget {
  const NotationPaintHost({
    required this.controller,
    required this.child,
    this.searchHit,
    this.documentMarks,
    super.key,
  });

  final NotationTextController controller;
  final Widget child;
  final SearchRange? searchHit;
  final DocumentSearchMarks? documentMarks;

  @override
  State<NotationPaintHost> createState() => _NotationPaintHostState();
}

class _NotationPaintHostState extends State<NotationPaintHost> {
  final _painter = _NotationPainter();
  RenderEditable? _editable;

  void _attach() {
    RenderEditable? editable;
    void visit(RenderObject node) {
      if (editable != null) return;
      if (node is RenderEditable) {
        editable = node;
      } else {
        node.visitChildren(visit);
      }
    }

    final root = context.findRenderObject();
    if (root != null) visit(root);
    if (identical(editable, _editable)) return;
    _detach();
    _editable = editable;
    editable?.painter = _painter;
  }

  void _detach() {
    final editable = _editable;
    if (editable != null && editable.attached && editable.painter == _painter) {
      editable.painter = null;
    }
    _editable = null;
  }

  @override
  void dispose() {
    _detach();
    _painter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    _painter.configure(
      widget.controller,
      theme.colorScheme.error,
      widget.searchHit,
      widget.documentMarks,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _attach();
    });
    return widget.child;
  }
}

class _NotationPainter extends RenderEditablePainter {
  NotationTextController? _controller;
  final _ruby = Paint()..color = const Color(0x427c49bd);
  final _emphasis = Paint()..color = const Color(0x42009b80);
  final _invalid = Paint();
  final _warning = Paint();
  final _otherMatches = Paint()..color = const Color(0x387f9900);
  final _find = Paint()..color = const Color(0x907f9900);
  SearchRange? _searchHit;
  DocumentSearchMarks? _marks;

  void configure(
    NotationTextController controller,
    Color warning,
    SearchRange? searchHit,
    DocumentSearchMarks? marks,
  ) {
    if (_controller == controller &&
        _warning.color == warning &&
        _searchHit == searchHit &&
        _marks == marks)
      return;
    _searchHit = searchHit;
    _marks = marks;
    _controller?.notationRepaint.removeListener(notifyListeners);
    _controller = controller;
    controller.notationRepaint.addListener(notifyListeners);
    _warning.color = warning;
    _invalid.color = warning.withValues(alpha: 0.18);
    // Called during widget build, where painting is scheduled after layout.
    notifyListeners();
  }

  @override
  void dispose() {
    _controller?.notationRepaint.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  bool shouldRepaint(RenderEditablePainter? oldDelegate) => true;

  @override
  void paint(Canvas canvas, Size size, RenderEditable renderEditable) {
    final spans = _controller!.notation;
    final hit = _searchHit;
    final marks = _marks;
    if ((spans.isEmpty && hit == null && marks == null) || size.isEmpty) return;
    final lineHeight = renderEditable.preferredLineHeight;
    int offset(double x, double y) => renderEditable
        .getPositionForPoint(renderEditable.localToGlobal(Offset(x, y)))
        .offset;
    final first = math.min(
      offset(0, -lineHeight),
      offset(size.width, -lineHeight),
    );
    final last = math.max(
      offset(0, size.height + lineHeight),
      offset(size.width, size.height + lineHeight),
    );
    // The spans are sorted and disjoint. Skip the ranges above the viewport.
    var low = 0;
    var high = spans.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (spans[mid].end <= first) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    final clip = Offset.zero & size;
    canvas.save();
    canvas.clipRect(clip);
    for (var i = low; i < spans.length && spans[i].start < last; i++) {
      final span = spans[i];
      final selection = TextSelection(
        baseOffset: math.max(first, span.start),
        extentOffset: math.min(last, span.end),
      );
      final fill = switch (span.kind) {
        NotationKind.ruby => _ruby,
        NotationKind.emphasis => _emphasis,
        NotationKind.invalid => _invalid,
      };
      for (final box in renderEditable.getBoxesForSelection(selection)) {
        final rect = box.toRect().intersect(clip);
        if (rect.isEmpty) continue;
        canvas.drawRect(rect, fill);
        if (span.issue != null) {
          final bottom = rect.bottom;
          for (var x = rect.left; x < rect.right; x += 4) {
            canvas.drawRect(
              Rect.fromLTRB(x, bottom - 1, math.min(x + 2, rect.right), bottom),
              _warning,
            );
          }
        }
      }
    }
    void paintMatch(int start, int end, Paint paint) {
      if (end <= first || start >= last) return;
      for (final box in renderEditable.getBoxesForSelection(
        TextSelection(
          baseOffset: math.max(first, start),
          extentOffset: math.min(last, end),
        ),
      )) {
        final rect = box.toRect().intersect(clip);
        if (!rect.isEmpty) canvas.drawRect(rect, paint);
      }
    }

    if (hit != null) paintMatch(hit.start, hit.end, _find);
    if (marks != null) {
      final offsets = marks.offsets;
      var start = 0;
      var end = offsets.length;
      while (start < end) {
        final middle = (start + end) ~/ 2;
        if (offsets[middle] + marks.length <= first) {
          start = middle + 1;
        } else {
          end = middle;
        }
      }
      for (
        var index = start;
        index < offsets.length && offsets[index] < last;
        index++
      ) {
        paintMatch(
          offsets[index],
          offsets[index] + marks.length,
          index == marks.current ? _find : _otherMatches,
        );
      }
    }
    canvas.restore();
  }
}
