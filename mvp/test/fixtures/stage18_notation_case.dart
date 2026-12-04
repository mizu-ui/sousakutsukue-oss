import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/manuscript_notation.dart';
import 'package:mvp/manuscript_reference_pane.dart';

Future<void> checkNotationDesk(
  WidgetTester tester,
  Directory root, {
  required bool narrow,
  bool txt = false,
}) async {
  final library = await Library.start(root);
  final store = library.store;
  final work = store.createWork('合成記法試験', useTemplate: false);
  final id = store.createNode(work, null, '合成章', false);
  final body =
      '猫《ねこ》｜海原《うなばら》|イデア《理念》《《強調》》\r\n'
      '${List.filled(35, '普通の合成行').join('\n')}';
  const cat = (start: 0, end: 1, anchor: '猫', status: DecorationStatus.active);
  store.save(
    'seed',
    id,
    0,
    body,
    manuscriptReferences: [
      (id: 'anchor', name: '猫の位置', target: null, range: cat),
      (
        id: 'link',
        name: null,
        target: (document: id, anchor: 'anchor', project: null),
        range: cat,
      ),
    ],
  );
  store.setRecentDocument(work, id);
  final main = find.byType(ManuscriptField);
  final field = find.descendant(
    of: main,
    matching: find.bySubtype<EditableText>(),
  );
  EditableTextState editable(Finder finder) =>
      tester.state<EditableTextState>(finder);
  Iterable<TextSpan> segments(TextSpan span) sync* {
    if (span.text != null) yield span;
    for (final child in span.children ?? const <InlineSpan>[]) {
      if (child is TextSpan) yield* segments(child);
    }
  }

  Set<Color> notationColors(EditableTextState state) {
    final render = state.renderEditable;
    final canvas = TestRecordingCanvas();
    render.painter!.paint(canvas, render.size, render);
    return {
      for (final call in canvas.invocations)
        if (call.invocation.memberName == #drawRect)
          (call.invocation.positionalArguments[1] as Paint).color,
    };
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> renderNotation() async {
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pumpAndSettle();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  final messenger = tester.binding.defaultBinaryMessenger;
  String? clipboard;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData')
      clipboard = (call.arguments as Map)['text'] as String?;
    if (call.method == 'Clipboard.getData') return {'text': clipboard};
    if (call.method == 'Clipboard.hasStrings')
      return {'value': clipboard != null};
    return null;
  });
  try {
    await tester.pumpWidget(NovelApp(library));
    await renderNotation();
    final session = tester.widget<ManuscriptField>(main).manuscript;
    final controller = session.controller;
    final state = editable(field);
    final client = state as DeltaTextInputClient;
    final span = state.buildTextSpan();
    expect(span.toPlainText(), body);
    final parts = segments(span);
    final catSpan = parts.singleWhere((part) => part.text == '猫');
    final originalColors = notationColors(state);
    expect(originalColors, hasLength(2));
    expect(catSpan.style?.decoration, TextDecoration.underline);
    expect(session.reference('link')?.target?.anchor, 'anchor');
    expect(find.byTooltip('文字装飾'), findsNothing);
    expect(find.text('装飾プレビュー'), findsNothing);

    state.requestKeyboard();
    await tester.pump();
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    state.copySelection(SelectionChangedCause.keyboard);
    await tester.pumpAndSettle();
    expect(clipboard, '猫《ねこ》');
    controller.selection = TextSelection.collapsed(offset: body.length);
    await state.pasteText(SelectionChangedCause.keyboard);
    await renderNotation();
    expect(controller.text, '${body}猫《ねこ》');
    session.undoEdit();
    await renderNotation();
    expect(controller.text, body);
    expect(controller.notation, hasLength(4));
    final scroll = tester.widget<EditableText>(field).scrollController!;
    scroll.jumpTo(scroll.position.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(notationColors(state), isEmpty);
    expect(
      find.byKey(const ValueKey('manuscript-line-gutter')),
      findsOneWidget,
    );

    const input = '\n｜かな《';
    final offset = body.length;
    final end = offset + input.length;
    client.updateEditingValueWithDeltas([
      TextEditingDeltaInsertion(
        oldText: body,
        textInserted: input,
        insertionOffset: offset,
        selection: TextSelection.collapsed(offset: end),
        composing: TextRange(start: offset + 1, end: end),
      ),
    ]);
    await renderNotation();
    expect(controller.notation, isEmpty);
    expect(controller.value.composing.isCollapsed, isFalse);
    expect(controller.text, '$body$input');
    expect(session.save(), isFalse);
    client.updateEditingValueWithDeltas([
      TextEditingDeltaDeletion(
        oldText: '$body$input',
        deletedRange: TextRange(start: offset, end: end),
        selection: TextSelection.collapsed(offset: offset),
        composing: TextRange.empty,
      ),
    ]);
    await renderNotation();
    expect(controller.text, body);
    expect(controller.notation, hasLength(4));
    expect(controller.selection.extentOffset, offset);

    const committed = '\n万魔殿《パンデモニウム》';
    client.updateEditingValueWithDeltas([
      TextEditingDeltaInsertion(
        oldText: body,
        textInserted: input,
        insertionOffset: offset,
        selection: TextSelection.collapsed(offset: end),
        composing: TextRange(start: offset + 1, end: end),
      ),
      TextEditingDeltaReplacement(
        oldText: '$body$input',
        replacedRange: TextRange(start: offset, end: end),
        replacementText: committed,
        selection: TextSelection.collapsed(offset: offset + committed.length),
        composing: TextRange.empty,
      ),
    ]);
    await renderNotation();
    expect(controller.notation.last.kind, NotationKind.ruby);
    expect(controller.selection.extentOffset, offset + committed.length);
    session.undoEdit();
    expect(controller.text, body);
    session.redoEdit();
    final edited = '$body$committed';
    await renderNotation();
    expect(controller.text, edited);
    expect(find.textContaining('全37行'), findsOneWidget);
    expect(session.save(), isTrue);

    await tap(find.byKey(const ValueKey('toggle-reference')));
    await renderNotation();
    final refFinder = find.byType(ManuscriptReferencePane);
    final refState = tester.state<ManuscriptReferencePaneState>(refFinder);
    expect(refState.body, edited);
    final refCanvas = TestRecordingCanvas();
    refState.paintMountedOverlays(refCanvas);
    final refColors = {
      for (final call in refCanvas.invocations)
        if (call.invocation.memberName == #drawRect)
          (call.invocation.positionalArguments[1] as Paint).color,
    };
    expect(refColors, originalColors);
    if (narrow) await tap(find.byKey(const ValueKey('toggle-reference')));

    if (txt) {
      await tap(find.byTooltip('ファイルと設定'));
      await tap(find.text('現在の本文をTXTへ退避'));
      for (
        var i = 0;
        i < 12 && find.textContaining('本文を退避しました').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('本文を退避しました'), findsOneWidget);
      final exports = Directory.fromUri(
        library.directory.uri.resolve('exports/'),
      );
      expect((exports.listSync().single as File).readAsStringSync(), edited);
    }

    await close();
    final reopened = await Library.start(root);
    await tester.pumpWidget(NovelApp(reopened));
    await renderNotation();
    expect(editable(field).buildTextSpan().toPlainText(), edited);
    expect(
      reopened.store.references
          .revision(id, reopened.store.document(id)['rev'] as int)
          .singleWhere((ref) => ref.id == 'link')
          .target
          ?.anchor,
      'anchor',
    );
    expect(
      reopened.store.db.select('SELECT * FROM revision_decoration'),
      isEmpty,
    );
  } finally {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    await close();
  }
}
