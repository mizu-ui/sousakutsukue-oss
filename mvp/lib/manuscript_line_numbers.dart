import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'app_l10n.dart';
import 'manuscript_viewport.dart';

class ManuscriptLineNumbers extends StatefulWidget {
  const ManuscriptLineNumbers({
    required this.controller,
    required this.scroll,
    required this.editable,
    required this.editor,
    super.key,
  });

  final TextEditingController controller;
  final ScrollController scroll;
  final RenderEditable? Function() editable;
  final Widget editor;

  @override
  State<ManuscriptLineNumbers> createState() => _ManuscriptLineNumbersState();
}

class _ManuscriptLineNumbersState extends State<ManuscriptLineNumbers> {
  String? _body;
  List<int> _starts = const [0];
  int _current = 1;

  void _readController() {
    final value = widget.controller.value;
    if (!identical(_body, value.text)) {
      _body = value.text;
      _starts = [
        0,
        for (
          var index = value.text.indexOf('\n');
          index >= 0;
          index = value.text.indexOf('\n', index + 1)
        )
          index + 1,
      ];
    }
    _current = _lineAt(_starts, value.selection.extentOffset);
  }

  void _update() {
    final starts = _starts;
    final current = _current;
    _readController();
    if (_starts != starts || _current != current) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _readController();
    widget.controller.addListener(_update);
  }

  @override
  void didUpdateWidget(ManuscriptLineNumbers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_update);
      _readController();
      widget.controller.addListener(_update);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    const labelSize = 11.0;
    final gutterWidth = math.max(
      40.0,
      8 + textScaler.scale(labelSize) * .68 * _starts.length.toString().length,
    );
    final statusStyle = theme.textTheme.labelSmall;
    final statusHeight =
        textScaler.scale(statusStyle?.fontSize ?? 11) *
        (statusStyle?.height ?? 1.4);
    // Use the existing horizontal margins so adding numbers does not rewrap
    // ordinary manuscripts or shrink the editable text column.
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showStatus = constraints.maxHeight >= statusHeight + 1;
          return Stack(
            children: [
              Positioned.fill(
                top: showStatus ? statusHeight : 0,
                child: ManuscriptViewport(
                  controller: widget.scroll,
                  gutter: SizedBox(
                    key: const ValueKey('manuscript-line-gutter'),
                    width: gutterWidth,
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _LineGutter(
                            widget.editable,
                            widget.scroll,
                            _starts,
                            _current == 1 || _current % 10 == 0
                                ? _current
                                : null,
                            textScaler,
                            theme.colorScheme.onSurfaceVariant,
                            theme.colorScheme.primary,
                            constraints.maxWidth - gutterWidth,
                            labelSize,
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: widget.editor,
                ),
              ),
              if (showStatus)
                Positioned(
                  left: gutterWidth,
                  right: 0,
                  top: 0,
                  height: statusHeight,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10nOf(context).lineStatus(_current, _starts.length),
                      key: const ValueKey('manuscript-line-status'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: statusStyle,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

int _lineAt(List<int> starts, int offset) {
  var low = 1;
  var high = starts.length;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (starts[middle] <= offset) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

class _LineGutter extends CustomPainter {
  _LineGutter(
    this.editable,
    this.scroll,
    this.starts,
    this.current,
    this.scaler,
    this.color,
    this.activeColor,
    this.textWidth,
    this.labelSize,
  ) : super(repaint: scroll);

  final RenderEditable? Function() editable;
  final ScrollController scroll;
  final List<int> starts;
  final int? current;
  final TextScaler scaler;
  final Color color;
  final Color activeColor;
  final double textWidth;
  final double labelSize;

  @override
  void paint(Canvas canvas, Size size) {
    final render = editable();
    if (render == null || !render.attached || !render.hasSize) return;
    int lineAtHeight(double dy) => _lineAt(
      starts,
      render.getPositionForPoint(render.localToGlobal(Offset(0, dy))).offset,
    );
    final first = lineAtHeight(-render.preferredLineHeight);
    final last = lineAtHeight(size.height + render.preferredLineHeight);
    final label = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    try {
      for (
        var line = first == 1 ? 1 : ((first + 9) ~/ 10) * 10;
        line <= last;
        line = line == 1 ? 10 : line + 10
      ) {
        final caret = render.getLocalRectForCaret(
          TextPosition(offset: starts[line - 1]),
        );
        final selected = line == current;
        label.text = TextSpan(
          text: '$line',
          style: TextStyle(
            color: selected ? activeColor : color,
            fontSize: labelSize,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          ),
        );
        label.layout();
        label.paint(
          canvas,
          Offset(
            size.width - label.width - 6,
            caret.center.dy - label.height / 2,
          ),
        );
      }
    } finally {
      canvas.restore();
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _LineGutter old) =>
      old.starts != starts ||
      old.current != current ||
      old.scroll != scroll ||
      old.scaler != scaler ||
      old.color != color ||
      old.activeColor != activeColor ||
      old.textWidth != textWidth ||
      old.labelSize != labelSize;
}
