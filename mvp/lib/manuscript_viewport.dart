// ignore: deprecated_member_use
import 'package:flutter/material.dart';

TextStyle manuscriptTextStyle(BuildContext context) {
  final theme = Theme.of(context);
  return TextStyle(
    color: theme.colorScheme.onSurface,
    // Resolve common Japanese and Latin glyphs in one installed Windows font.
    // The engine can still fall back for characters the font does not cover.
    fontFamily: theme.platform == TargetPlatform.windows
        ? 'Yu Gothic UI'
        : null,
    fontSize: 17,
    height: 1.7,
  );
}

void clampManuscriptScroll(ScrollController controller) {
  if (!controller.hasClients || !controller.position.hasContentDimensions)
    return;
  final position = controller.position;
  final clamped = position.pixels.clamp(
    position.minScrollExtent,
    position.maxScrollExtent,
  );
  if (clamped != position.pixels) controller.jumpTo(clamped);
}

/// Shares a scroll position while keeping the scrollbar out of the text hit test.
class ManuscriptViewport extends StatefulWidget {
  const ManuscriptViewport({
    required this.controller,
    required this.child,
    this.gutter,
    super.key,
  });

  final ScrollController controller;
  final Widget child;
  final Widget? gutter;

  @override
  State<ManuscriptViewport> createState() => _ManuscriptViewportState();
}

class _ManuscriptViewportState extends State<ManuscriptViewport> {
  final _scrollbarNotifications = GlobalKey();

  bool _relayScroll(Notification notification) {
    if ((notification is ScrollNotification && notification.depth == 0) ||
        (notification is ScrollMetricsNotification &&
            notification.depth == 0)) {
      notification.dispatch(_scrollbarNotifications.currentContext);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    textDirection: TextDirection.ltr,
    children: [
      if (widget.gutter case final gutter?) gutter,
      Expanded(
        child: NotificationListener<Notification>(
          onNotification: _relayScroll,
          child: widget.child,
        ),
      ),
      SizedBox(
        width: 24,
        child: ClipRect(
          child: NotificationListener<Notification>(
            // Consume the mirrored notification only. Its original path
            // through the ancestors of the editor remains intact.
            onNotification: (notification) =>
                notification is ScrollNotification ||
                notification is ScrollMetricsNotification,
            child: RawScrollbar(
              controller: widget.controller,
              thumbVisibility: true,
              thickness: 8,
              radius: const Radius.circular(4),
              thumbColor: Theme.of(context).colorScheme.onSurfaceVariant,
              scrollbarOrientation: ScrollbarOrientation.right,
              padding: EdgeInsets.zero,
              child: SizedBox.expand(key: _scrollbarNotifications),
            ),
          ),
        ),
      ),
    ],
  );
}
