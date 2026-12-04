import 'package:flutter/widgets.dart';

/// Renders an integer count from fixed single-character pieces so changing
/// counts hit Skia's ParagraphCache instead of inserting fresh short strings
/// that evict the long-manuscript typing heuristic (`fLastCachedValue`).
class CachedCountText extends StatefulWidget {
  const CachedCountText({
    required this.count,
    required this.suffix,
    this.style,
    super.key,
  });

  final int count;
  final String suffix;
  final TextStyle? style;

  @override
  State<CachedCountText> createState() => _CachedCountTextState();
}

class _CachedCountTextState extends State<CachedCountText> {
  static const _digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  TextStyle? _warmedStyle;
  TextScaler? _warmedScaler;
  TextDirection? _warmedDirection;
  String? _warmedSuffix;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _warmCache();
  }

  @override
  void didUpdateWidget(CachedCountText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style != widget.style || oldWidget.suffix != widget.suffix) {
      _warmCache();
    }
  }

  void _warmCache() {
    final effective = DefaultTextStyle.of(context).style.merge(widget.style);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    if (_warmedStyle == effective &&
        _warmedScaler == scaler &&
        _warmedDirection == direction &&
        _warmedSuffix == widget.suffix) {
      return;
    }
    _warmedStyle = effective;
    _warmedScaler = scaler;
    _warmedDirection = direction;
    _warmedSuffix = widget.suffix;
    final painter = TextPainter(
      textDirection: direction,
      textScaler: scaler,
    );
    try {
      for (final piece in [..._digits, widget.suffix]) {
        painter.text = TextSpan(text: piece, style: effective);
        painter.layout();
      }
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final digits = widget.count.toString();
    return Semantics(
      label: '$digits${widget.suffix}',
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            textDirection: TextDirection.ltr,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < digits.length; i++)
                Text(digits[i], style: widget.style),
            ],
          ),
          if (widget.suffix.isNotEmpty)
            Text(widget.suffix, style: widget.style),
        ],
      ),
    );
  }
}
