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

Map<String, num> _summary(List<int> samples) {
  if (samples.isEmpty) return {'n': 0};
  samples.sort();
  return {
    'n': samples.length,
    'p50Us': samples[(samples.length * .5).ceil() - 1],
    'p95Us': samples[(samples.length * .95).ceil() - 1],
    'maxUs': samples.last,
  };
}

void main() {
  const splitProfile = bool.fromEnvironment('NOVEL_SPLIT_PROFILE');
  const singleOnly = bool.fromEnvironment('NOVEL_SINGLE_PROFILE');
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('合成作品DBの入力とフレームを計測する', (tester) async {
    final temp = await Directory.systemTemp.createTemp('manuscript-input-');
    final source = File.fromUri(temp.uri.resolve('seed.sqlite'));
    final store = Store.open(source.path, create: true);
    final bodies = {
      for (final (name, lines) in [
        ('short', 6),
        ('medium', 120),
        ('long', 1200),
      ])
        name: List.filled(lines, '架空の文章abcd1234。' * 7).join('\n'),
    };
    try {
      store.db.execute('PRAGMA journal_mode=DELETE');
      final work = store.createWork('合成の計測作品', useTemplate: false);
      for (final entry in bodies.entries) {
        final id = store.createNode(work, null, entry.key, false);
        store.save(newId(), id, 0, entry.value);
      }
    } finally {
      store.close();
    }
    final workspace = ProjectUiWorkspace.open(
      Directory.fromUri(temp.uri.resolve('isolated/')),
    );
    final timings = <FrameTiming>[];
    void record(List<FrameTiming> batch) => timings.addAll(batch);
    binding.addTimingsCallback(record);
    try {
      await workspace.migrate(await workspace.preview(source));
      final project = (await workspace.scan()).projects.keys.single;
      final library = await workspace.openProject(project);
      final docs = {
        for (final row in library.store.db.select(
          "SELECT id,name FROM nodes WHERE kind='document'",
        ))
          row['name'] as String: row['id'] as String,
      };
      final field = find.descendant(
        of: find.byType(ManuscriptField),
        matching: find.bySubtype<EditableText>(),
      );
      final first = Stopwatch()..start();
      await tester.pumpWidget(NovelApp(library));
      await tester.pumpAndSettle();
      final results = <Map<String, Object>>[];
      binding.reportData = {
        'firstDeskUs': first.elapsedMicroseconds,
        'series': results,
      };

      Future<int> choose(String name) async {
        final watch = Stopwatch()..start();
        await tester.tap(find.widgetWithText(ListTile, name));
        await tester.pumpAndSettle();
        return watch.elapsedMicroseconds;
      }

      Future<int> tapTimed(Finder finder) async {
        final watch = Stopwatch()..start();
        await tester.tap(finder);
        await tester.pumpAndSettle();
        return watch.elapsedMicroseconds;
      }

      Future<void> measure(String name, String phase, int openUs) async {
        final manuscript = tester
            .widget<ManuscriptField>(find.byType(ManuscriptField))
            .manuscript;
        expect(manuscript.id, docs[name]);
        final editable = tester.state<EditableTextState>(field);
        editable.requestKeyboard();
        await tester.pump();
        final input = editable as DeltaTextInputClient;
        final entries = <int>[];
        final frames = <int>[];
        final drafts = <int>[];
        final characters = manuscript.controller.text.length;
        final rss = ProcessInfo.currentRss;
        final scroll = tester
            .state<ScrollableState>(
              find.descendant(of: field, matching: find.byType(Scrollable)),
            )
            .position;
        final scrollWatch = Stopwatch()..start();
        scroll.jumpTo(scroll.maxScrollExtent * .5);
        await tester.pump();
        await tester.pump();
        scrollWatch.stop();
        timings.clear();
        void apply(TextEditingDelta delta, List<int> samples) {
          final watch = Stopwatch()..start();
          input.updateEditingValueWithDeltas([delta]);
          samples.add(watch.elapsedMicroseconds);
        }

        for (var round = 0; round < 12; round++) {
          final old = manuscript.controller.text;
          final offset = [0, old.length ~/ 2, old.length][round % 3];
          if (round.isEven) {
            apply(
              TextEditingDeltaInsertion(
                oldText: old,
                textInserted: 'a1B2',
                insertionOffset: offset,
                selection: TextSelection.collapsed(offset: offset + 4),
                composing: TextRange.empty,
              ),
              entries,
            );
          } else {
            apply(
              TextEditingDeltaInsertion(
                oldText: old,
                textInserted: 'かな',
                insertionOffset: offset,
                selection: TextSelection.collapsed(offset: offset + 2),
                composing: TextRange(start: offset, end: offset + 2),
              ),
              entries,
            );
            final expected = old.replaceRange(offset, offset, 'かな');
            expect(manuscript.controller.text, expected);
            apply(
              TextEditingDeltaReplacement(
                oldText: expected,
                replacementText: '仮名',
                replacedRange: TextRange(start: offset, end: offset + 2),
                selection: TextSelection.collapsed(offset: offset + 2),
                composing: TextRange.empty,
              ),
              entries,
            );
          }
          final frame = Stopwatch()..start();
          await tester.pump();
          frames.add(frame.elapsedMicroseconds);
        }
        final continuous = <int>[];
        final continuousWall = Stopwatch()..start();
        if (phase == 'warm') {
          // Simulate a steady stream of keystrokes at the end of the long text.
          while (continuousWall.elapsed < const Duration(seconds: 30)) {
            final old = manuscript.controller.text;
            apply(
              TextEditingDeltaInsertion(
                oldText: old,
                textInserted: 'a',
                insertionOffset: old.length,
                selection: TextSelection.collapsed(offset: old.length + 1),
                composing: TextRange.empty,
              ),
              continuous,
            );
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 125));
          }
          // Finish the native caret-scroll animation after the last delta.
          // During the stream the test harness pumps one frame per input.
          continuousWall.stop();
          await tester.pumpAndSettle(const Duration(milliseconds: 120));
          final scroll = tester
              .state<ScrollableState>(
                find.descendant(of: field, matching: find.byType(Scrollable)),
              )
              .position;
          expect(scroll.pixels, greaterThan(scroll.maxScrollExtent * .9));
        }
        continuousWall.stop();
        final edited = manuscript.controller.text;
        manuscript.undoEdit();
        expect(manuscript.controller.text, isNot(edited));
        manuscript.redoEdit();
        expect(manuscript.controller.text, edited);
        expect(manuscript.save(), isTrue);
        await tester.pump();
        for (var index = 0; index < 12; index++) {
          final watch = Stopwatch()..start();
          manuscript.store.keepDraft(
            manuscript.key,
            manuscript.id,
            manuscript.base,
            '$edited$index',
          );
          drafts.add(watch.elapsedMicroseconds);
        }
        manuscript.store.save(
          manuscript.key,
          manuscript.id,
          manuscript.base,
          edited,
        );
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        final evidence = {
          'size': name,
          'phase': phase,
          'utf16': characters,
          'openUs': openUs,
          'scrollUs': scrollWatch.elapsedMicroseconds,
          'rssBytes': rss,
          'delta': _summary(entries),
          'pump': _summary(frames),
          'draft': _summary(drafts),
          'frameBuild': _summary(
            timings.map((t) => t.buildDuration.inMicroseconds).toList(),
          ),
          'frameRaster': _summary(
            timings.map((t) => t.rasterDuration.inMicroseconds).toList(),
          ),
          if (continuous.isNotEmpty) 'continuousDelta': _summary(continuous),
          if (continuous.isNotEmpty)
            'continuousUs': continuousWall.elapsedMicroseconds,
        };
        results.add(evidence);
        stdout.writeln('INPUT_PROFILE ${jsonEncode(evidence)}');
      }

      final firstOpen = await choose('short');
      await measure('short', 'first', firstOpen);
      if (splitProfile) {
        await tapTimed(find.byTooltip('タブを閉じる · short'));
      }
      await measure('medium', 'first', await choose('medium'));
      if (splitProfile) {
        await tapTimed(find.byTooltip('タブを閉じる · medium'));
      }
      await measure('long', 'first', await choose('long'));
      if (singleOnly) return;
      if (splitProfile) {
        final toggle = find.byKey(const ValueKey('toggle-reference'));
        final reference = find.byType(ManuscriptReferencePane);
        final split = await tapTimed(toggle);
        expect(reference, findsOneWidget);
        expect(tester.widget<ManuscriptReferencePane>(reference).title, 'long');
        await measure('long', 'splitSame', split);
        final menu = find.descendant(
          of: find.widgetWithText(ListTile, 'short'),
          matching: find.byType(PopupMenuButton<String>),
        );
        await tapTimed(menu);
        final different = await tapTimed(find.text('参照に開く'));
        expect(
          tester.widget<ManuscriptReferencePane>(reference).title,
          'short',
        );
        await measure('long', 'splitDifferent', different);
        await measure('medium', 'splitDifferent', await choose('medium'));
        await tapTimed(toggle);
        await choose('short');
        final tabSwitch = await tapTimed(
          find.byKey(ValueKey(('editor-tab', docs['long']!))),
        );
        expect(find.byTooltip('タブを閉じる · short'), findsOneWidget);
        expect(find.byTooltip('タブを閉じる · medium'), findsOneWidget);
        await measure('long', 'threeTabs', tabSwitch);
        return;
      }
      await choose('short');
      await measure('long', 'warm', await choose('long'));
      final saved = tester.widget<EditableText>(field).controller.text;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final reopened = await workspace.openProject(project);
      await tester.pumpWidget(NovelApp(reopened));
      await tester.pumpAndSettle();
      final reload = await choose('long');
      expect(tester.widget<EditableText>(field).controller.text, saved);
      await measure('long', 'reopen', reload);
    } finally {
      binding.removeTimingsCallback(record);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      workspace.close();
      await temp.delete(recursive: true);
    }
  }, skip: !const bool.fromEnvironment('NOVEL_INPUT_PROFILE'));
}
