import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FrameTiming;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/manuscript_reference_pane.dart';
import 'package:mvp/store.dart';

import '../tool/project_ui_workspace.dart';

Map<String, num> _timing(List<int> samples) {
  samples.sort();
  return {
    'n': samples.length,
    if (samples.isNotEmpty) 'p95Us': samples[(samples.length * .95).ceil() - 1],
    if (samples.isNotEmpty) 'maxUs': samples.last,
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('参照タブのコールドプロセス計測', (tester) async {
    final condition = int.parse(
      Platform.environment['NOVEL_REFERENCE_PROFILE_CASE']!,
    );
    expect(condition, inInclusiveRange(1, 7));
    final temp = await Directory.systemTemp.createTemp(
      'reference-tabs-profile-',
    );
    final workspace = ProjectUiWorkspace.open(
      Directory.fromUri(temp.uri.resolve('isolated/')),
    );
    final frames = <FrameTiming>[];
    void record(List<FrameTiming> batch) => frames.addAll(batch);

    try {
      final seed = File.fromUri(temp.uri.resolve('seed.sqlite'));
      final store = Store.open(seed.path, create: true);
      try {
        store.db.execute('PRAGMA journal_mode=DELETE');
        final work = store.createWork('合成の計測作品', useTemplate: false);
        for (final (name, lines) in [
          ('短A', 6),
          ('短B', 6),
          ('短C', 6),
          ('中A', 120),
          ('長A', 1200),
          ('長B', 1200),
          ('長C', 1200),
          ('長D', 1200),
        ]) {
          final id = store.createNode(work, null, name, false);
          final body = List.filled(lines, '架空の文章abcd1234。' * 7).join('\n');
          store.save(newId(), id, 0, '$name$body');
        }
      } finally {
        store.close();
      }
      await workspace.migrate(await workspace.preview(seed));
      final project = (await workspace.scan()).projects.keys.single;
      final library = await workspace.openProject(project);
      final docs = {
        for (final row in library.store.db.select(
          "SELECT id,name FROM nodes WHERE kind='document'",
        ))
          row['name'] as String: row['id'] as String,
      };
      await tester.pumpWidget(NovelApp(library));
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(seconds: 1));

      final probes = <Map<String, Object>>[];
      void probe(String action, {int? us}) => probes.add({
        'action': action,
        'rssBytes': ProcessInfo.currentRss,
        ...?(us == null ? null : {'us': us}),
      });
      probe('beforeDisplay');
      binding.addTimingsCallback(record);
      final editor = find.byType(ManuscriptField);
      final reference = find.byType(ManuscriptReferencePane);
      final divider = find.byKey(const ValueKey('editor-divider'));
      final field = find.descendant(
        of: editor,
        matching: find.bySubtype<EditableText>(),
      );
      Finder node(String name) =>
          find.byKey(ValueKey(('tree-node', docs[name]!)));
      Finder refTab(String name) =>
          find.byKey(ValueKey(('reference-tab', docs[name]!)));

      Future<void> tap(Finder finder, {String? action}) async {
        await tester.ensureVisible(finder);
        final watch = Stopwatch()..start();
        await tester.tap(finder);
        await tester.pumpAndSettle();
        if (action != null) probe(action, us: watch.elapsedMicroseconds);
      }

      Future<void> open(String name) async {
        await tap(
          find.descendant(
            of: node(name),
            matching: find.byType(PopupMenuButton<String>),
          ),
        );
        await tap(find.text('参照に開く'), action: 'open:$name');
        expect(divider, findsOneWidget);
        expect(tester.widget<ManuscriptReferencePane>(reference).title, name);
      }

      Future<void> close(String name) =>
          tap(find.byTooltip('参照タブを閉じる · $name'), action: 'close:$name');

      final writing = switch (condition) {
        1 => '短A',
        2 => '中A',
        _ => '長A',
      };
      await tap(node(writing), action: 'displayEditor');
      final manuscript = tester.widget<ManuscriptField>(editor).manuscript;
      final utf16 = manuscript.controller.text.length;
      if (condition == 4) {
        final toggle = find.byKey(const ValueKey('toggle-reference'));
        await tap(toggle, action: 'displaySameDocument');
        expect(divider, findsOneWidget);
        expect(
          tester.widget<ManuscriptReferencePane>(reference).title,
          writing,
        );
      }
      if (condition == 5) {
        const names = ['短A', '短B', '短C'];
        for (final name in names) {
          await open(name);
        }
        for (var cycle = 0; cycle < 3; cycle++) {
          for (final name in names) {
            await tap(refTab(name), action: 'switch:$name');
            expect(
              tester.widget<ManuscriptReferencePane>(reference).title,
              name,
            );
          }
        }
      }
      if (condition == 6) {
        const names = ['長B', '長C', '長D'];
        for (var cycle = 1; cycle <= 3; cycle++) {
          for (final name in names) {
            await open(name);
          }
          for (final name in names.reversed) {
            await close(name);
          }
          expect(reference, findsNothing);
          await Future<void>.delayed(const Duration(seconds: 1));
          probe('cycleClosed:$cycle');
        }
      }

      final editable = tester.state<EditableTextState>(field);
      editable.requestKeyboard();
      await tester.pump();
      final input = editable as DeltaTextInputClient;
      final deltas = <int>[];
      final inputFrames = <int>[];
      void apply(TextEditingDelta delta) {
        final watch = Stopwatch()..start();
        input.updateEditingValueWithDeltas([delta]);
        deltas.add(watch.elapsedMicroseconds);
      }

      for (var round = 0; round < (condition == 7 ? 6 : 3); round++) {
        final old = manuscript.controller.text;
        final offset = [0, old.length ~/ 2, old.length][round % 3];
        final composing = condition == 7 && round >= 3;
        final insert = composing ? 'かな' : 'a1B2';
        final end = offset + insert.length;
        apply(
          TextEditingDeltaInsertion(
            oldText: old,
            textInserted: insert,
            insertionOffset: offset,
            selection: TextSelection.collapsed(offset: end),
            composing: composing
                ? TextRange(start: offset, end: end)
                : TextRange.empty,
          ),
        );
        var expected = old.replaceRange(offset, offset, insert);
        expect(manuscript.controller.text, expected);
        final frame = Stopwatch()..start();
        await tester.pump();
        inputFrames.add(frame.elapsedMicroseconds);
        if (composing) {
          apply(
            TextEditingDeltaReplacement(
              oldText: expected,
              replacedRange: TextRange(start: offset, end: end),
              replacementText: '仮名',
              selection: TextSelection.collapsed(offset: end),
              composing: TextRange.empty,
            ),
          );
          expected = old.replaceRange(offset, offset, '仮名');
          final commitFrame = Stopwatch()..start();
          await tester.pump();
          inputFrames.add(commitFrame.elapsedMicroseconds);
          expect(manuscript.controller.text, expected);
        }
      }

      final position = tester
          .state<ScrollableState>(
            find.descendant(of: field, matching: find.byType(Scrollable)),
          )
          .position;
      final scroll = Stopwatch()..start();
      position.jumpTo(position.maxScrollExtent * .5);
      await tester.pump();
      await tester.pump();
      probe('scrollToMiddle', us: scroll.elapsedMicroseconds);
      expect(manuscript.save(), isTrue);
      await tester.pumpAndSettle();
      await Future<void>.delayed(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      probe('after5s');
      if (condition == 4) await close(writing);
      if (condition == 5) {
        for (final name in ['短C', '短B', '短A']) {
          await close(name);
        }
      }
      await tap(find.byTooltip('タブを閉じる · $writing'), action: 'closeEditor');
      await Future<void>.delayed(const Duration(seconds: 5));
      probe('closedAfter5s');
      final result = {
        'condition': condition,
        'pid': pid,
        'editorUtf16': utf16,
        'probes': probes,
        'delta': _timing(deltas),
        'inputFrame': _timing(inputFrames),
        'build': _timing(
          frames.map((frame) => frame.buildDuration.inMicroseconds).toList(),
        ),
        'raster': _timing(
          frames.map((frame) => frame.rasterDuration.inMicroseconds).toList(),
        ),
      };
      binding.reportData = result;
      stdout.writeln('REFERENCE_PROFILE ${jsonEncode(result)}');
    } finally {
      binding.removeTimingsCallback(record);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      workspace.close();
      await temp.delete(recursive: true);
    }
  }, skip: !Platform.environment.containsKey('NOVEL_REFERENCE_PROFILE_CASE'));
}
