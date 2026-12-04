import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_l10n.dart';
import 'manuscript_decoration.dart';
import 'manuscript_reference.dart';
import 'reference_tools.dart';
import 'store.dart';

class BacklinksButton extends StatefulWidget {
  const BacklinksButton({
    required this.store,
    required this.document,
    required this.anchors,
    required this.onJump,
    required this.enabled,
    this.refreshToken = 0,
    super.key,
  });

  final Store store;
  final String document;
  final List<ManuscriptReference> anchors;
  final ValueChanged<Backlink> onJump;
  final bool enabled;
  final Object refreshToken;

  @override
  State<BacklinksButton> createState() => _BacklinksButtonState();
}

class _BacklinksButtonState extends State<BacklinksButton> {
  final OverlayPortalController portal = OverlayPortalController();
  final GlobalKey buttonKey = GlobalKey();
  Timer? timer;
  bool overButton = false;
  bool overPanel = false;
  List<Backlink> entries = const [];
  late int _count;

  bool _handleKey(KeyEvent event) {
    if (portal.isShowing &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _close();
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _count = widget.store.backlinkCountTo(widget.document);
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  @override
  void didUpdateWidget(BacklinksButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store ||
        oldWidget.document != widget.document ||
        oldWidget.refreshToken != widget.refreshToken) {
      _count = widget.store.backlinkCountTo(widget.document);
    }
    if (!widget.enabled && portal.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.enabled) _close();
      });
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKey);
    timer?.cancel();
    super.dispose();
  }

  void _close() {
    timer?.cancel();
    if (portal.isShowing) portal.hide();
    overPanel = false;
  }

  void _scheduleClose() {
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 260), () {
      if (!overButton && !overPanel) _close();
    });
  }

  void _enterButton(PointerEnterEvent event) {
    overButton = true;
    timer?.cancel();
    if (portal.isShowing || !widget.enabled) return;
    timer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || !overButton || !widget.enabled) return;
      entries = widget.store.backlinksTo(widget.document);
      portal.show();
    });
  }

  Future<void> _tap() async {
    _close();
    final links = widget.store.backlinksTo(widget.document);
    final result = await showModalBottomSheet<Backlink>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.6,
          child: _list(links, (item) => Navigator.pop(context, item)),
        ),
      ),
    );
    if (mounted && result != null) widget.onJump(result);
  }

  Widget _list(List<Backlink> links, ValueChanged<Backlink> choose) {
    final l10n = l10nOf(context);
    final anchors = {
      for (final anchor in widget.anchors) anchor.id: anchor.name,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(l10n.backlinksHeader),
        ),
        Expanded(
          child: links.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(l10n.backlinksEmpty),
                )
              : ListView.builder(
                  itemCount: links.length,
                  itemBuilder: (context, index) {
                    final item = links[index];
                    final anchor = item.link.target?.anchor;
                    final scope = anchor == null
                        ? l10n.backlinksWholeDocument
                        : anchors[anchor] ?? l10n.backlinksAnchorLost;
                    final source = widget.store.resolveTargetStore((
                      project: item.project,
                      document: item.document,
                      anchor: null,
                    ));
                    final unavailable =
                        source?.references.locate(item.document) == null;
                    final state = unavailable
                        ? l10n.backlinksCannotOpenDoc
                        : referenceStatusLocalized(
                            l10n,
                            item.link.range.status,
                          );
                    return ListTile(
                      dense: true,
                      title: Text(
                        '${item.workName} / ${item.documentName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '$scope · $state\n${item.excerpt}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      enabled:
                          !unavailable &&
                          item.link.range.status == DecorationStatus.active,
                      onTap: () => choose(item),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _overlay(BuildContext context) {
    final button = buttonKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (button == null ||
        overlay == null ||
        !button.hasSize ||
        !overlay.hasSize)
      return const SizedBox.shrink();
    final origin = button.localToGlobal(Offset.zero, ancestor: overlay);
    final size = overlay.size;
    final width = math.min(410.0, size.width - 16);
    final height = math.min(
      math.min(304.0, 76.0 + entries.length * 70),
      size.height - 16,
    );
    final left = origin.dx.clamp(8.0, size.width - width - 8);
    final below = origin.dy + button.size.height + 4;
    final top =
        (below + height <= size.height - 8 ? below : origin.dy - height - 4)
            .clamp(8.0, size.height - height - 8);
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: MouseRegion(
        onEnter: (_) {
          overPanel = true;
          timer?.cancel();
        },
        onExit: (_) {
          overPanel = false;
          _scheduleClose();
        },
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 140),
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: Material(
            key: const ValueKey('backlinks-popover'),
            elevation: 6,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: _list(entries, (item) {
              _close();
              widget.onJump(item);
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hover = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => false,
      _ => true,
    };
    return OverlayPortal(
      controller: portal,
      overlayChildBuilder: _overlay,
      child: MouseRegion(
        onEnter: hover ? _enterButton : null,
        onExit: hover
            ? (_) {
                overButton = false;
                _scheduleClose();
              }
            : null,
        child: TextButton(
          key: buttonKey,
          onPressed: widget.enabled ? _tap : null,
          child: Text(l10nOf(context).backlinksCountLabel(_count)),
        ),
      ),
    );
  }
}
