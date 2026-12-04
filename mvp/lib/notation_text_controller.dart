import 'dart:async';
import 'dart:isolate';

import 'package:flutter/widgets.dart';

import 'manuscript_notation.dart';

Future<List<NotationSpan>> _parseInIsolate(String text) =>
    Isolate.run(() => parseManuscriptNotation(text));

class NotationTextController extends TextEditingController {
  NotationTextController({super.text}) {
    _schedule();
  }

  NotationTextController.fromValue(super.value) : super.fromValue() {
    _schedule();
  }

  Timer? _timer;
  bool _running = false;
  bool _disposed = false;
  String? _parsedBody;
  List<NotationSpan> _spans = const [];
  final notationRepaint = ChangeNotifier();

  static bool _composing(TextEditingValue value) =>
      value.isComposingRangeValid && !value.composing.isCollapsed;

  @override
  set value(TextEditingValue next) {
    final previous = value;
    super.value = next;
    if (!identical(previous.text, next.text) ||
        _composing(previous) != _composing(next)) {
      if (_spans.isNotEmpty) notationRepaint.notifyListeners();
      _schedule();
    }
  }

  List<NotationSpan> get notation =>
      !_composing(value) && identical(text, _parsedBody) ? _spans : const [];

  void _schedule() {
    _timer?.cancel();
    if (!_composing(value) && !identical(text, _parsedBody)) {
      _timer = Timer(const Duration(milliseconds: 140), _refresh);
    }
  }

  Future<void> _refresh() async {
    if (_running || _disposed || _composing(value)) return;
    final body = text;
    _running = true;
    List<NotationSpan> result;
    try {
      // The common unmarked case bypasses grapheme scanning and isolate startup.
      result = !body.contains('《') && !body.contains('》')
          ? const []
          : body.length >= 32768
          ? await _parseInIsolate(body)
          : parseManuscriptNotation(body);
    } finally {
      _running = false;
    }
    if (_disposed) return;
    if (!identical(body, text) || _composing(value)) {
      _schedule();
      return;
    }
    _parsedBody = body;
    _spans = result;
    if (result.isNotEmpty) notationRepaint.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    notationRepaint.dispose();
    super.dispose();
  }
}
