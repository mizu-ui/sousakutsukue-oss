// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/reference_virtual_view.dart';

void main() {
  test('ReferenceLineIndex handles empty, CRLF, CR, emoji, and chunk caps', () {
    final empty = ReferenceLineIndex('');
    expect(empty.lineCount, 1);
    expect(empty.lineText(0), '');
    expect(empty.lineAtOffset(0), 0);

    // Mixed CRLF, standalone CR, LF, trailing LF, and emoji.
    const mixed = '甲\r\n\r乙😀\n';
    final idx = ReferenceLineIndex(mixed);
    expect(idx.lineCount, 4);
    expect(idx.lineText(0), '甲');
    expect(idx.lineText(1), '');
    expect(idx.lineText(2), '乙😀');
    expect(idx.lineText(3), '');
    expect(idx.lineAtOffset(0), 0);
    expect(idx.lineAtOffset(3), 1);
    expect(idx.lineAtOffset(4), 2);
    expect(idx.lineAtOffset(mixed.length), 3);

    // 120k-char no-newline document must be chunked within maxChunkLength
    // without splitting surrogate pairs.
    final huge = '😀' * 60000; // 120,000 UTF-16 code units, no newlines.
    final hugeIdx = ReferenceLineIndex(huge);
    expect(hugeIdx.lineCount, greaterThan(200));
    var reconstructed = '';
    for (var i = 0; i < hugeIdx.lineCount; i++) {
      final chunk = hugeIdx.lineText(i);
      expect(chunk.length, lessThanOrEqualTo(ReferenceLineIndex.defaultMaxChunkLength));
      // Surrogate pair integrity: no orphan high/low surrogate at boundaries.
      final first = chunk.codeUnitAt(0);
      final last = chunk.codeUnitAt(chunk.length - 1);
      expect(first >= 0xDC00 && first <= 0xDFFF, isFalse);
      expect(last >= 0xD800 && last <= 0xDBFF, isFalse);
      reconstructed += chunk;
    }
    expect(reconstructed, huge);
  });

  testWidgets('VirtualReferenceView Ctrl+A and Ctrl+C copy verbatim CRLF offscreen text', (
    tester,
  ) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        if (call.method == 'Clipboard.getData') return {'text': clipboard};
        return null;
      },
    );

    final body = List.generate(300, (i) => '行$i: 合成参照本文😀').join('\r\n');
    final index = ReferenceLineIndex(body);
    final scroll = ScrollController();
    final focus = FocusNode();
    final notifier = ChangeNotifier();
    var selection = const TextSelection.collapsed(offset: -1);
    final key = GlobalKey<VirtualReferenceViewState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: StatefulBuilder(
              builder: (context, setState) => VirtualReferenceView(
                key: key,
                index: index,
                scrollController: scroll,
                focusNode: focus,
                selection: selection,
                onSelectionChanged: (next) => setState(() => selection = next),
                notation: () => const [],
                notationListenable: notifier,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Focus via real tap, then send real Ctrl+A and Ctrl+C keyboard events.
    await tester.tap(find.byType(VirtualReferenceView));
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(selection.baseOffset, 0);
    expect(selection.extentOffset, body.length);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(clipboard, body);

    scroll.dispose();
    focus.dispose();
    notifier.dispose();
  });

  testWidgets('Touch long-press shows copy menu and copies selection without keyboard', (
    tester,
  ) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );

    const body = '吾輩は猫である。名前はまだ無い。';
    final index = ReferenceLineIndex(body);
    final scroll = ScrollController();
    final focus = FocusNode();
    final notifier = ChangeNotifier();
    var selection = const TextSelection.collapsed(offset: -1);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: StatefulBuilder(
              builder: (context, setState) => VirtualReferenceView(
                index: index,
                scrollController: scroll,
                focusNode: focus,
                selection: selection,
                onSelectionChanged: (next) => setState(() => selection = next),
                notation: () => const [],
                notationListenable: notifier,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPressAt(const Offset(40, 20));
    await tester.pumpAndSettle();
    expect(selection.isCollapsed, isFalse);

    final copyButton = find.byType(TextSelectionToolbarTextButton).first;
    await tester.tap(copyButton);
    await tester.pumpAndSettle();
    expect(clipboard, isNotNull);
    expect(clipboard!.isNotEmpty, isTrue);
    expect(body.contains(clipboard!), isTrue);

    scroll.dispose();
    focus.dispose();
    notifier.dispose();
  });

  testWidgets('bringOffsetIntoView lands inside viewport for long no-newline text and skewed heights', (
    tester,
  ) async {
    // 20,000-char single line without newlines.
    final body = '${'あ' * 19990}末尾標的十文字';
    final index = ReferenceLineIndex(body);
    final scroll = ScrollController();
    final focus = FocusNode();
    final notifier = ChangeNotifier();
    final key = GlobalKey<VirtualReferenceViewState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 240,
            child: VirtualReferenceView(
              key: key,
              index: index,
              scrollController: scroll,
              focusNode: focus,
              selection: const TextSelection.collapsed(offset: -1),
              onSelectionChanged: (_) {},
              notation: () => const [],
              notationListenable: notifier,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final targetOffset = body.indexOf('末尾標的');
    key.currentState!.bringOffsetIntoView(targetOffset);
    await tester.pumpAndSettle();

    final vp = key.currentState!.viewportRectInGlobal();
    final rect = key.currentState!.characterRectInGlobal(targetOffset);
    expect(vp, isNotNull);
    expect(rect, isNotNull);
    expect(rect!.overlaps(vp!), isTrue);

    // Jump back to start offset 0 and verify it also lands in viewport.
    key.currentState!.bringOffsetIntoView(0);
    await tester.pumpAndSettle();
    final startRect = key.currentState!.characterRectInGlobal(0);
    expect(startRect, isNotNull);
    expect(startRect!.overlaps(vp), isTrue);

    scroll.dispose();
    focus.dispose();
    notifier.dispose();
  });

  testWidgets('mountedChunkCount stays bounded after deep scroll and shrinking body', (
    tester,
  ) async {
    var index = ReferenceLineIndex(
      List.generate(1000, (i) => '第$i行の文章').join('\n'),
    );
    final scroll = ScrollController();
    final focus = FocusNode();
    final notifier = ChangeNotifier();
    final key = GlobalKey<VirtualReferenceViewState>();
    late StateSetter update;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 240,
            child: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return VirtualReferenceView(
                  key: key,
                  index: index,
                  scrollController: scroll,
                  focusNode: focus,
                  selection: const TextSelection.collapsed(offset: -1),
                  onSelectionChanged: (_) {},
                  notation: () => const [],
                  notationListenable: notifier,
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var f = 0.1; f <= 1.0; f += 0.2) {
      scroll.jumpTo(scroll.position.maxScrollExtent * f);
      await tester.pump();
    }
    expect(key.currentState!.mountedChunkCount, lessThan(40));

    // Shrink document to 2 lines in the same pane.
    update(() {
      index = ReferenceLineIndex('短い1行目\n短い2行目');
    });
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(key.currentState!.mountedChunkCount, 2);

    scroll.dispose();
    focus.dispose();
    notifier.dispose();
  });
}
