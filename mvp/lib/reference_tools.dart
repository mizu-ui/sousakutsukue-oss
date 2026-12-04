// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_l10n.dart';
import 'editor.dart';
import 'manuscript_decoration.dart';
import 'manuscript_reference.dart';
import 'store.dart';

enum _Command { anchor, anchors, link, links, open }

enum _Change { rename, assign, retarget, remove, open }

String referenceStatus(DecorationStatus status) => switch (status) {
  DecorationStatus.active => '正常',
  DecorationStatus.needsReview => '要確認',
  DecorationStatus.rangeLost => '参照範囲消失',
};

String referenceStatusLocalized(
  AppLocalizations l10n,
  DecorationStatus status,
) => switch (status) {
  DecorationStatus.active => l10n.refStatusActive,
  DecorationStatus.needsReview => l10n.refStatusNeedsReview,
  DecorationStatus.rangeLost => l10n.refStatusRangeLost,
};

ManuscriptReference? linkAtSelection(Manuscript manuscript) {
  final selection = manuscript.controller.selection;
  if (!selection.isValid) return null;
  final matches = manuscript.references.where(
    (item) =>
        item.target != null &&
        item.range.status == DecorationStatus.active &&
        item.range.start <= selection.start &&
        (selection.isCollapsed
            ? selection.start < item.range.end
            : selection.end <= item.range.end),
  );
  return matches.length == 1 ? matches.single : null;
}

class ReferenceTools extends StatelessWidget {
  const ReferenceTools({
    required this.manuscript,
    required this.onOpen,
    required this.askName,
    required this.say,
    required this.enabled,
    super.key,
  });

  final Manuscript manuscript;
  final ValueChanged<ManuscriptReference> onOpen;
  final Future<String?> Function(String title, {String initial}) askName;
  final ValueChanged<String> say;
  final bool enabled;

  static Future<void> addLink(
    BuildContext context,
    Manuscript manuscript,
    ValueChanged<String> say,
  ) async {
    final selection = manuscript.controller.selection;
    if (!selection.isValid || selection.isCollapsed || manuscript.composing) {
      say(l10nOf(context).refSelectLinkSourceRange);
      return;
    }
    final body = manuscript.controller.text;
    final target = await _pickTarget(context, manuscript);
    if (target == null ||
        !context.mounted ||
        manuscript.controller.text != body)
      return;
    try {
      manuscript.setReference(target: target, selection: selection);
    } on StateError catch (error) {
      say(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    return PopupMenuButton<_Command>(
      tooltip: l10n.refMenuTooltip,
      enabled: enabled,
      onSelected: (command) => _perform(context, command),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Text(l10n.commonReference),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _Command.anchor,
          child: Text(l10n.refCreateAnchor),
        ),
        PopupMenuItem(
          value: _Command.anchors,
          child: Text(l10n.refAnchorList),
        ),
        PopupMenuItem(
          value: _Command.link,
          child: Text(l10n.refAddInternalLink),
        ),
        PopupMenuItem(
          value: _Command.links,
          child: Text(l10n.refInternalLinkList),
        ),
        PopupMenuItem(value: _Command.open, child: Text(l10n.deskOpenLink)),
      ],
    );
  }

  Future<void> _perform(BuildContext context, _Command command) async {
    final l10n = l10nOf(context);
    final selection = manuscript.controller.selection;
    final body = manuscript.controller.text;
    try {
      switch (command) {
        case _Command.link:
          await addLink(context, manuscript, say);
        case _Command.anchor:
          if (!selection.isValid || selection.isCollapsed) {
            say(l10n.refSelectAnchorRange);
            return;
          }
          final name = await askName(l10n.refAnchorNameLabel);
          if (name != null &&
              context.mounted &&
              manuscript.controller.text == body) {
            manuscript.setReference(name: name, selection: selection);
          }
        case _Command.anchors:
        case _Command.links:
          await _manage(context, anchors: command == _Command.anchors);
        case _Command.open:
          final link = linkAtSelection(manuscript);
          if (link == null) {
            say(l10n.refSelectLinkOrOpenList);
          } else {
            onOpen(link);
          }
      }
    } on StateError catch (error) {
      say(error.message);
    }
  }

  Future<void> _manage(BuildContext context, {required bool anchors}) async {
    final body = manuscript.controller.text;
    final selection = manuscript.controller.selection;
    final selected = selection.isValid && !selection.isCollapsed;
    final items = manuscript.references.where(
      (item) => (item.target == null) == anchors,
    );
    final incoming = anchors
        ? manuscript.store.backlinksTo(manuscript.id)
        : const <Backlink>[];
    final picked = await showDialog<(ManuscriptReference, _Change)>(
      context: context,
      builder: (context) {
        final l10n = l10nOf(context);
        return SimpleDialog(
          title: Text(anchors ? l10n.refAnchorList : l10n.refInternalLinkList),
          children: [
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(l10n.refListEmpty),
              ),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name ??
                          _targetLabel(l10n, manuscript.store, item.target!),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      [
                        item.range.anchor,
                        referenceStatusLocalized(l10n, item.range.status),
                        if (anchors)
                          l10n.backlinksCountLabel(
                            incoming
                                .where(
                                  (link) => link.link.target?.anchor == item.id,
                                )
                                .length,
                          ),
                      ].join('　'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Wrap(
                      children: [
                        if (anchors)
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(context, (item, _Change.rename)),
                            child: Text(l10n.refRenameShort),
                          )
                        else ...[
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(context, (item, _Change.open)),
                            child: Text(l10n.deskOpenLink),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(
                              context,
                              (item, _Change.retarget),
                            ),
                            child: Text(l10n.refChangeTarget),
                          ),
                        ],
                        TextButton(
                          onPressed: selected
                              ? () => Navigator.pop(
                                  context,
                                  (item, _Change.assign),
                                )
                              : null,
                          child: Text(l10n.refReassignSelection),
                        ),
                        TextButton(
                          onPressed: () =>
                              Navigator.pop(context, (item, _Change.remove)),
                          child: Text(
                            anchors ? l10n.commonDelete : l10n.refUnlink,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
    if (picked == null ||
        !context.mounted ||
        manuscript.controller.text != body)
      return;
    final l10n = l10nOf(context);
    final (item, action) = picked;
    switch (action) {
      case _Change.open:
        onOpen(item);
      case _Change.remove:
        manuscript.removeReference(item.id);
      case _Change.assign:
        manuscript.setReference(
          id: item.id,
          name: item.name,
          target: item.target,
          selection: selection,
        );
      case _Change.rename:
        final name = await askName(
          l10n.refAnchorNameLabel,
          initial: item.name!,
        );
        if (name != null &&
            context.mounted &&
            manuscript.controller.text == body)
          manuscript.setReference(id: item.id, name: name);
      case _Change.retarget:
        final target = await _pickTarget(context, manuscript);
        if (target != null &&
            context.mounted &&
            manuscript.controller.text == body)
          manuscript.setReference(id: item.id, target: target);
    }
  }
}

String _targetLabel(
  AppLocalizations l10n,
  Store store,
  ReferenceTarget target,
) {
  final destination = store.resolveTargetStore(target);
  if (destination == null) {
    return target.project == null
        ? l10n.msgTargetProjectUnknown
        : l10n.msgTargetProjectUnregistered;
  }
  final location = destination.references.locate(target.document);
  if (location == null) return l10n.refBrokenDocMissing;
  final label = '${location.workName} / ${location.node['name']}';
  if (target.anchor == null) return label;
  final mark = destination.references
      .forOpen(target.document)
      .where((item) => item.id == target.anchor && item.target == null)
      .firstOrNull;
  if (mark == null) return l10n.refBrokenAnchorMissing(label);
  return '$label / ${mark.name}（${referenceStatusLocalized(l10n, mark.range.status)}）';
}

Future<ReferenceTarget?> _pickTarget(
  BuildContext context,
  Manuscript manuscript,
) {
  final store = manuscript.store;
  return showDialog<ReferenceTarget>(
    context: context,
    builder: (_) => _TargetPicker(
      store,
      store.references.locate(manuscript.id)?.node['work'] as String?,
    ),
  );
}

class _TargetPicker extends StatefulWidget {
  const _TargetPicker(this.store, this.initialWork);
  final Store store;
  final String? initialWork;
  @override
  State<_TargetPicker> createState() => _TargetPickerState();
}

class _TargetPickerState extends State<_TargetPicker> {
  late final works = [
    for (final store in widget.store.projectScope?.stores ?? [widget.store])
      for (final work in store.works().where((item) => item['deleted'] == 0))
        (store: store, id: work['id'] as String, name: work['name'] as String),
  ];
  late (Store, String)? work = _initialWork();
  String? document;

  (Store, String)? _initialWork() {
    final initial =
        works
            .where(
              (entry) =>
                  identical(entry.store, widget.store) &&
                  entry.id == widget.initialWork,
            )
            .firstOrNull ??
        works.firstOrNull;
    return initial == null ? null : (initial.store, initial.id);
  }

  @override
  Widget build(BuildContext context) {
    final scope = work;
    final nodes = scope == null
        ? const <Map<String, Object?>>[]
        : scope.$1.nodes(scope.$2);
    final children = <String?, List<Map<String, Object?>>>{};
    for (final node in nodes) {
      if (node['deleted'] == 0)
        children.putIfAbsent(node['parent'] as String?, () => []).add(node);
    }
    final visited = <String>{};
    Iterable<Widget> tree(String? parent, int depth) sync* {
      for (final item in children[parent] ?? const []) {
        final id = item['id'] as String;
        if (!visited.add(id)) continue;
        final folder = item['kind'] == 'folder';
        yield Padding(
          padding: EdgeInsets.only(left: (depth.clamp(0, 8) * 12).toDouble()),
          child: ListTile(
            dense: true,
            leading: Icon(
              folder ? Icons.folder_outlined : Icons.description_outlined,
            ),
            title: Text(item['name'] as String),
            selected: document == id,
            onTap: folder ? null : () => setState(() => document = id),
          ),
        );
        if (folder) yield* tree(id, depth + 1);
      }
    }

    final doc = document;
    final anchors = doc == null
        ? const <ManuscriptReference>[]
        : scope!.$1.references
              .forOpen(doc)
              .where((item) => item.target == null)
              .toList();
    final l10n = l10nOf(context);
    return AlertDialog(
      title: Text(l10n.refTargetDialogTitle),
      content: SizedBox(
        width: 440,
        height: 330,
        child: Column(
          children: [
            DropdownButton<(Store, String)>(
              value: work,
              isExpanded: true,
              hint: Text(l10n.commonWork),
              items: [
                for (final item in works)
                  DropdownMenuItem(
                    value: (item.store, item.id),
                    child: Text(item.name),
                  ),
              ],
              onChanged: (value) => setState(() {
                work = value;
                document = null;
              }),
            ),
            Expanded(child: ListView(children: [...tree(null, 0)])),
            if (doc != null) ...[
              const Divider(),
              TextButton(
                onPressed: () => Navigator.pop<ReferenceTarget>(context, (
                  document: doc,
                  anchor: null,
                  project: scope!.$1.project,
                )),
                child: Text(l10n.refLinkToWholeDoc),
              ),
              if (anchors.isNotEmpty)
                DropdownButton<String>(
                  hint: Text(l10n.refSelectAnchorHint),
                  isExpanded: true,
                  items: [
                    for (final anchor in anchors)
                      DropdownMenuItem(
                        value: anchor.id,
                        enabled: anchor.range.status == DecorationStatus.active,
                        child: Text(
                          anchor.name!,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null)
                      Navigator.pop<ReferenceTarget>(context, (
                        document: doc,
                        anchor: id,
                        project: scope!.$1.project,
                      ));
                  },
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonCancelAction),
        ),
      ],
    );
  }
}
