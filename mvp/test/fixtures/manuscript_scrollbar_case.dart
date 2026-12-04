import 'dart:io';

import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store.dart';

Future<void> checkManuscriptScrollbar(
  WidgetTester tester, {
  required TargetPlatform platform,
  required Brightness brightness,
  required double scale,
  required Directory scratch,
}) async {
  final store = Store.open(
    File.fromUri(scratch.uri.resolve('scrollbar.sqlite')).path,
    create: true,
  );
  final work = store.createWork('合成作品', useTemplate: false);
  final id = store.createNode(work, null, '合成本文', false);
  final long = List.filled(36, '0123456789' * 18).join('\n');
  final manuscript = Manuscript(store, id);
  final width = ValueNotifier<double>(300);
  final field = find.bySubtype<EditableText>();
  final scrollbar = find.descendant(
    of: find.byType(ManuscriptField),
    matching: find.byType(RawScrollbar),
  );
  Future<void> paint() async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();
  }

  try {
    manuscript.controller.text = '短い合成本文';
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform, brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: ValueListenableBuilder(
              valueListenable: width,
              builder: (context, value, child) =>
                  SizedBox(width: value, height: 220, child: child),
              child: ListenableBuilder(
                listenable: manuscript,
                builder: (context, child) => ManuscriptField(
                  manuscript: manuscript,
                  readOnly: false,
                  onOpenLink: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await paint();
    expect(scrollbar, findsOneWidget);
    final state = tester.state<EditableTextState>(field);
    final scroll = tester.widget<EditableText>(field).scrollController!;
    final render = state.renderEditable;
    expect(scroll.position.maxScrollExtent, 0);
    Rect editorRect() => tester.getRect(field);
    Rect gutterRect() => tester.getRect(scrollbar);
    final leftEdgeBeforeWrapping = gutterRect().left;

    manuscript.controller.text = long;
    await paint();
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    expect(gutterRect().left, leftEdgeBeforeWrapping);
    for (final size in [300.0, 230.0]) {
      width.value = size;
      scroll.jumpTo(0);
      await paint();
      final editor = editorRect();
      final gutter = gutterRect();
      expect(editor.right, gutter.left);
      expect(editor.overlaps(gutter), isFalse);
      expect(scrollbar, findsOneWidget);

      final glyph = render
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 1),
          )
          .single
          .toRect();
      final y = render.localToGlobal(glyph.center).dy;
      final edge = Offset(editor.right - 1, y);
      final desired = render.getPositionForPoint(edge).offset;
      expect(desired, greaterThan(0));
      expect(desired, lessThan(long.indexOf('\n')));
      expect(
        tester.hitTestOnBinding(edge).path.map((item) => item.target),
        contains(render),
      );
      final thumb = Offset(gutter.right - 4, gutter.top + 9);
      expect(
        tester.hitTestOnBinding(thumb).path.map((item) => item.target),
        isNot(contains(render)),
      );
      final paintFinder = find.descendant(
        of: scrollbar,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.foregroundPainter is ScrollbarPainter,
        ),
      );
      final painter =
          tester.widget<CustomPaint>(paintFinder).foregroundPainter!
              as ScrollbarPainter;
      expect(painter.hitTest(thumb - gutter.topLeft), isTrue);

      final kind = platform == TargetPlatform.android
          ? PointerDeviceKind.touch
          : PointerDeviceKind.mouse;
      await tester.tapAt(edge, kind: kind);
      await paint();
      expect(manuscript.controller.selection.extentOffset, desired);
      if (platform == TargetPlatform.windows) {
        final selection = await tester.startGesture(edge, kind: kind);
        await selection.moveBy(const Offset(-36, 0));
        await selection.moveBy(const Offset(-55, 0));
        await selection.up();
        await paint();
        expect(manuscript.controller.selection.baseOffset, desired);
        expect(manuscript.controller.selection.extentOffset, lessThan(desired));
      }
      final recorded = manuscript.controller.selection;
      // Let the native keyboard close before measuring the drag coordinates.
      if (kind == PointerDeviceKind.touch) {
        manuscript.focus.unfocus();
        await paint();
      }
      final currentGutter = gutterRect();
      final currentThumb = Offset(
        currentGutter.right - 4,
        currentGutter.top + 9,
      );
      expect(painter.hitTest(currentThumb - currentGutter.topLeft), isTrue);
      final drag = await tester.startGesture(currentThumb, kind: kind);
      await tester.pump(const Duration(milliseconds: 550));
      await drag.moveBy(const Offset(0, 42));
      await drag.moveBy(const Offset(0, 58));
      await drag.up();
      await paint();
      expect(scroll.offset, greaterThan(100));
      expect(manuscript.controller.selection, recorded);
    }

    scroll.jumpTo(0);
    manuscript.reveal((
      start: long.length - 2,
      end: long.length - 1,
      anchor: long.substring(long.length - 2, long.length - 1),
      status: DecorationStatus.active,
    ));
    await paint();
    expect(scroll.offset, greaterThan(scroll.position.maxScrollExtent * 0.9));
    expect(tester.takeException(), isNull);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    manuscript.dispose();
    width.dispose();
    store.close();
  }
}
