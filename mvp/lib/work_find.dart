// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_l10n.dart';
import 'manuscript_search.dart';

class WorkFindPanel extends StatefulWidget {
  const WorkFindPanel({
    required this.createSearch,
    required this.onOpen,
    required this.onClose,
    super.key,
  });

  final ManuscriptSearch Function() createSearch;
  final bool Function(SearchHit hit) onOpen;
  final VoidCallback onClose;

  @override
  State<WorkFindPanel> createState() => WorkFindPanelState();
}

class WorkFindPanelState extends State<WorkFindPanel> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  ManuscriptSearch? _service;
  SearchPage? _page;
  var _generation = 0;
  var _busy = false;
  String? _message;

  void cancel({bool repaint = true}) {
    _generation++;
    if (!_busy || !mounted) return;
    if (repaint) {
      setState(() => _busy = false);
    } else {
      _busy = false;
    }
  }

  void _changed(String _) {
    _generation++;
    setState(() {
      _page = null;
      _service = null;
      _busy = false;
      _message = null;
    });
  }

  Future<void> _search({SearchCursor? next}) async {
    final input = _query.value;
    if (input.text.isEmpty ||
        input.text.length > 1024 ||
        (input.isComposingRangeValid && !input.composing.isCollapsed))
      return;
    final run = ++_generation;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final service = next == null ? widget.createSearch() : _service!;
      final page = await service.page(
        input.text,
        start: next ?? (document: 0, offset: 0),
        cancelled: () => !mounted || _generation != run,
      );
      if (!mounted || _generation != run || page == null) return;
      setState(() {
        _service = service;
        _page = page;
        _busy = false;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (_) {
      if (!mounted || _generation != run) return;
      setState(() {
        _busy = false;
        _message = l10nOf(context).workFindContinueFailed;
      });
    }
  }

  @override
  void dispose() {
    _generation++;
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final rows = <({SearchGroup? heading, SearchHit? hit})>[
      for (final group in page?.groups ?? const <SearchGroup>[]) ...[
        (heading: group, hit: null),
        for (final hit in group.hits) (heading: null, hit: hit),
      ],
    ];
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 0, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    key: const ValueKey('work-find-query'),
                    minLines: 1,
                    maxLines: 2,
                    onChanged: _changed,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: l10nOf(context).deskWorkSearchTooltip,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10nOf(context).workFindRunTooltip,
                  onPressed:
                      !_busy &&
                          _query.text.isNotEmpty &&
                          _query.text.length <= 1024
                      ? _search
                      : null,
                  icon: const Icon(Icons.search),
                ),
                IconButton(
                  tooltip: l10nOf(context).workFindCloseTooltip,
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_busy)
            TextButton(
              onPressed: cancel,
              child: Text(l10nOf(context).workFindCancel),
            ),
          if (_message case final message?)
            Padding(padding: const EdgeInsets.all(8), child: Text(message)),
          if (page != null && page.groups.isEmpty && !_busy)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(l10nOf(context).workFindNoMatches),
            ),
          if (page != null && page.groups.isNotEmpty)
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  if (row.heading case final group?) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                      child: Text(
                        l10nOf(context).workFindDocHitCount(
                          group.documentCount,
                          group.hits.first.document.title,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    );
                  }
                  final hit = row.hit!;
                  return ListTile(
                    dense: true,
                    key: ValueKey((
                      'work-find-hit',
                      hit.document.id,
                      hit.range.start,
                    )),
                    title: Text(
                      '「${hit.match}」 · UTF-16 ${hit.range.start}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${hit.before}${hit.match}${hit.after}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: _busy
                        ? null
                        : () {
                            if (widget.onOpen(hit)) widget.onClose();
                          },
                  );
                },
              ),
            )
          else
            const Spacer(),
          if (page?.next case final next?)
            TextButton(
              onPressed: _busy ? null : () => _search(next: next),
              child: Text(l10nOf(context).workFindLoadMore),
            ),
        ],
      ),
    );
  }
}
