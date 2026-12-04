// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_l10n.dart';
import 'document_titles.dart';

typedef TitleChoice = ({String document, bool reference});

class TitlePalette extends StatefulWidget {
  const TitlePalette(this.titles, {super.key});
  final List<DocumentTitle> titles;

  @override
  State<TitlePalette> createState() => _TitlePaletteState();
}

class _TitlePaletteState extends State<TitlePalette> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();
  late List<DocumentTitle> _hits = findTitles(widget.titles, '');
  String _query = '';
  int _selected = 0;

  bool get _composing =>
      _input.value.isComposingRangeValid && !_input.value.composing.isCollapsed;

  @override
  void initState() {
    super.initState();
    _input.addListener(_update);
  }

  void _update() {
    if (_composing || _input.text == _query) return;
    setState(() {
      _query = _input.text;
      _hits = findTitles(widget.titles, _query);
      _selected = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _choose(int index, bool reference) {
    if (_composing || index >= _hits.length) return;
    Navigator.pop(context, (document: _hits[index].id, reference: reference));
  }

  KeyEventResult _keyboard(FocusNode node, KeyEvent event) {
    if (_composing || (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.pop(context);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _choose(_selected, HardwareKeyboard.instance.isShiftPressed);
    } else if ((key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown) &&
        _hits.isNotEmpty) {
      setState(
        () => _selected =
            (_selected + (key == LogicalKeyboardKey.arrowUp ? -1 : 1)) %
            _hits.length,
      );
      if (_scroll.hasClients) {
        final position = _scroll.position;
        final top =
            (_headerKey.currentContext?.size?.height ?? 0) + _selected * 56.0;
        final bottom = top + 56;
        if (top < position.pixels ||
            bottom > position.pixels + position.viewportDimension) {
          final target = top < position.pixels
              ? top
              : bottom - position.viewportDimension;
          _scroll.jumpTo(
            target.clamp(position.minScrollExtent, position.maxScrollExtent),
          );
        }
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    child: SafeArea(
      child: SizedBox(
        width: 525,
        height: 450,
        child: Focus(
          onKeyEvent: _keyboard,
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  key: _headerKey,
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    key: const ValueKey('title-palette-query'),
                    controller: _input,
                    autofocus: true,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => _choose(_selected, false),
                    decoration: InputDecoration(
                      labelText: l10nOf(context).deskTitleSearchTooltip,
                    ),
                  ),
                ),
              ),
              if (_hits.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(l10nOf(context).titlePaletteNoMatches),
                  ),
                ),
              SliverFixedExtentList.builder(
                itemExtent: 56,
                itemCount: _hits.length,
                itemBuilder: (context, index) {
                  final hit = _hits[index];
                  return ListTile(
                    key: ValueKey(('title-hit', hit.id)),
                    dense: true,
                    selected: index == _selected,
                    title: Text(hit.name, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      hit.folder.isEmpty
                          ? l10nOf(context).commonWorkRootShort
                          : hit.folder,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _choose(index, false),
                    trailing: IconButton(
                      tooltip: l10nOf(context).titlePaletteOpenRefTooltip(
                        hit.name,
                      ),
                      onPressed: () => _choose(index, true),
                      icon: const Icon(Icons.chrome_reader_mode_outlined),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
