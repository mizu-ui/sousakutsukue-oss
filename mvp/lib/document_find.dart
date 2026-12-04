import 'dart:async';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editor.dart';
import 'app_l10n.dart';
import 'manuscript_search.dart';

class DocumentFindBar extends StatefulWidget {
  const DocumentFindBar({
    required this.manuscript,
    required this.onHit,
    required this.onClose,
    super.key,
  });

  final Manuscript manuscript;
  final ValueChanged<DocumentSearchMarks?> onHit;
  final VoidCallback onClose;

  @override
  State<DocumentFindBar> createState() => DocumentFindBarState();
}

class DocumentFindBarState extends State<DocumentFindBar> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  Timer? _delay;
  String? _body;
  String _term = '';
  Uint32List _offsets = Uint32List(0);
  int _index = 0;

  @override
  void initState() {
    super.initState();
    widget.manuscript.controller.addListener(_edited);
    _query.addListener(_edited);
  }

  void focus() => _focus.requestFocus();

  bool get _queryComposing =>
      _query.value.isComposingRangeValid && !_query.value.composing.isCollapsed;

  void _close() {
    if (!_queryComposing) widget.onClose();
  }

  void _edited() {
    final text = widget.manuscript.controller.text;
    if (identical(text, _body) && _term == _query.text) return;
    if (_queryComposing) return;
    widget.onHit(null);
    _delay?.cancel();
    _delay = Timer(const Duration(milliseconds: 120), _indexBody);
  }

  bool _indexBody() {
    if (widget.manuscript.composing || _queryComposing) {
      return false;
    }
    _delay?.cancel();
    final body = widget.manuscript.controller.text;
    final query = _query.text;
    if (identical(_body, body) && _term == query) return false;
    final caret = widget.manuscript.controller.selection.extentOffset;
    final offsets = documentSearchOffsets(body, query);
    setState(() {
      _body = body;
      _term = query;
      _offsets = offsets;
      final nearest = offsets.indexWhere((offset) => offset >= caret);
      _index = nearest < 0 ? 0 : nearest;
    });
    _reveal();
    return true;
  }

  void move(int delta) {
    if (widget.manuscript.composing || _queryComposing) return;
    if (_indexBody() || _offsets.isEmpty) return;
    setState(() => _index = (_index + delta) % _offsets.length);
    _reveal();
  }

  void _reveal() {
    widget.onHit(
      _offsets.isEmpty
          ? null
          : (offsets: _offsets, length: _term.length, current: _index),
    );
  }

  @override
  void dispose() {
    _delay?.cancel();
    widget.manuscript.controller.removeListener(_edited);
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.enter): () => move(1),
      const SingleActivator(LogicalKeyboardKey.enter, shift: true): () =>
          move(-1),
      const SingleActivator(LogicalKeyboardKey.escape): _close,
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('document-find-query'),
              focusNode: _focus,
              controller: _query,
              autofocus: true,
              minLines: 1,
              maxLines: 2,
              decoration: InputDecoration(
                isDense: true,
                labelText: l10nOf(context).deskDocFindTooltip,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              _offsets.isEmpty
                  ? l10nOf(context).findMatchCountZero
                  : '${_index + 1} / ${_offsets.length}',
              key: const ValueKey('document-find-count'),
            ),
          ),
          IconButton(
            tooltip: l10nOf(context).findPrevTooltip,
            visualDensity: VisualDensity.compact,
            onPressed: () => move(-1),
            icon: const Icon(Icons.keyboard_arrow_up),
          ),
          IconButton(
            tooltip: l10nOf(context).findNextTooltip,
            visualDensity: VisualDensity.compact,
            onPressed: () => move(1),
            icon: const Icon(Icons.keyboard_arrow_down),
          ),
          IconButton(
            tooltip: l10nOf(context).findCloseTooltip,
            visualDensity: VisualDensity.compact,
            onPressed: _close,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    ),
  );
}
