import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show FrameTiming;

import 'package:crypto/crypto.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugProfileLayoutsEnabled;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/store.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/manuscript_reference_pane.dart';

import '../tool/project_ui_workspace.dart';

bool get _notationCorpus =>
    Platform.environment['NOVEL_STAGE18_PROFILE_NOTATION'] == '1';

bool get _layoutTrace => Platform.environment['NOVEL_G04_TRACE'] == '1';

Future<Map<String, dynamic>> _vmQuery(
  String method,
  Map<String, Object> params, {
  bool isolateScoped = true,
}) async {
  final uri = (await developer.Service.getInfo()).serverUri!;
  final socket = await WebSocket.connect(
    uri.replace(scheme: 'ws', path: '${uri.path}ws').toString(),
  );
  try {
    socket.add(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': method,
        'params': {
          if (isolateScoped)
            'isolateId': developer.Service.getIsolateId(Isolate.current)!,
          ...params,
        },
      }),
    );
    final response = jsonDecode(
      await socket.first.timeout(const Duration(seconds: 15)),
    ) as Map<String, dynamic>;
    return response['result'] as Map<String, dynamic>? ??
        {'rpcError': response['error']};
  } finally {
    await socket.close();
  }
}

Future<Map<String, Object?>> allocation(bool gc, {bool paths = false}) async {
  final profile = await _vmQuery('getAllocationProfile', {if (gc) 'gc': true});
  if (profile.containsKey('rpcError')) return profile;
  String? manuscriptClass;
  final counts = <String, int>{};
  var instances = 0;
  for (final member in profile['members'] as List<dynamic>) {
    final name = member['class']['name'] as String;
    final count = member['instancesCurrent'] as int;
    instances += count;
    if (name == 'Manuscript' && count > 0) {
      manuscriptClass = member['class']['id'] as String;
    }
    if (RegExp(
          r'Controller|FocusNode|Timer|Listener|RenderEditable|ReferencePaneState|Manuscript$',
        ).hasMatch(name) &&
        count > 0) {
      counts[name] = (counts[name] ?? 0) + count;
    }
  }
  return {
    'memory': profile['memoryUsage'],
    'instances': instances,
    'classes': counts,
    if (paths && manuscriptClass != null)
      'manuscriptRetainingPaths': await _retainingPaths(manuscriptClass),
  };
}

Future<List<Object?>> _retainingPaths(String classId) async {
  final instances = await _vmQuery('getInstances', {
    'objectId': classId,
    'limit': 4,
  });
  if (instances.containsKey('rpcError')) return [instances];
  final paths = <Object?>[];
  for (final instance in instances['instances'] as List<dynamic>) {
    final path = await _vmQuery('getRetainingPath', {
      'targetId': instance['id'] as String,
      'limit': 160,
    });
    if (path.containsKey('rpcError')) {
      paths.add({'rpcUnavailable': true});
      continue;
    }
    paths.add({
      'rootType': path['gcRootType'],
      'length': path['length'],
      'elements': [
        for (final element in path['elements'] as List<dynamic>)
          {
            'class': element['value']['class']?['name'],
            if (element['parentField'] case final String field) 'field': field,
          },
      ],
    });
  }
  return paths;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final mode = Platform.environment['NOVEL_STAGE16_SCENARIO'];
  testWidgets(
    'Windowsの長文・タブ・保存の診断',
    (tester) async {
      final output = File(Platform.environment['NOVEL_STAGE16_OUTPUT']!);
      final switching = mode == 'work' || mode == 'workNoMenu';
      final root = await Directory.systemTemp.createTemp('novel-stage16-');
      final workspace = ProjectUiWorkspace.open(
        Directory.fromUri(root.uri.resolve('isolated/')),
      );
      final frames = <FrameTiming>[];
      final observed = <String, WeakReference<Object>>{};
      final watch = Stopwatch()..start();
      void onFrames(List<FrameTiming> batch) => frames.addAll(batch);
      void line(Map<String, Object?> row) => output.writeAsStringSync(
        '${jsonEncode({'pid': pid, 'utc': DateTime.now().toUtc().toIso8601String(), ...row})}\n',
        mode: FileMode.append,
        flush: true,
      );
      List<int> maximumAndP95(Iterable<Duration> durations) {
        final samples = durations.map((d) => d.inMicroseconds).toList()..sort();
        return samples.isEmpty
            ? []
            : [
                samples.length,
                samples[(samples.length * .95).ceil() - 1],
                samples.last,
              ];
      }

      Future<void> sample(
        String stage, {
        bool gc = false,
        List<Duration> layouts = const [],
      }) async {
        final rss = ProcessInfo.currentRss;
        line({
          'scenario': mode,
          'stage': stage,
          'elapsedMs': watch.elapsedMilliseconds,
          'rss': rss,
          'build': maximumAndP95(frames.map((f) => f.buildDuration)),
          'raster': maximumAndP95(frames.map((f) => f.rasterDuration)),
          if (layouts.isNotEmpty) 'layout': maximumAndP95(layouts),
          'dart': await allocation(gc, paths: stage == 'afterUnmountGc'),
          if (gc && observed.isNotEmpty)
            'trackedReachable': {
              for (final entry in observed.entries)
                entry.key: entry.value.target != null,
            },
        });
        frames.clear();
      }

      try {
        await workspace.migrate(await workspace.preview(await _seed(root)));
        final projects = (await workspace.scan()).projects.values;
        final primary = projects
            .singleWhere((p) => p.record.name == '合成作品A')
            .record
            .project;
        final alternate = projects
            .singleWhere((p) => p.record.name == '合成作品B')
            .record
            .project;
        var library = await workspace.openProject(primary);
        var left = false;
        NovelApp desk() =>
            NovelApp(library, openProjectList: () => left = true);
        final docs = {
          for (final row in library.store.db.select(
            "SELECT id,name FROM nodes WHERE kind='document'",
          ))
            row['name'] as String: row['id'] as String,
        };
        await tester.pumpWidget(desk());
        await tester.pumpAndSettle();
        await sample('start', gc: true);
        if (Platform.environment['NOVEL_STAGE16_MEMORY_GATE']
            case final gate?) {
          final ready = File(gate);
          final wait = Stopwatch()..start();
          while (!ready.existsSync() &&
              wait.elapsed < const Duration(seconds: 30)) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          expect(
            ready.existsSync(),
            isTrue,
            reason: 'Windows job memory limit was not assigned',
          );
        }
        if (mode == 'paragraphSame' ||
            mode == 'paragraphVaried' ||
            mode == 'paragraphFonts') {
          final body = library.store.document(docs['長A']!)['body'] as String;
          if (mode == 'paragraphFonts') {
            for (var cycle = 0; cycle < 4; cycle++) {
              final families = <String?>[
                null,
                'Yu Gothic UI',
                'Meiryo',
                'MS Gothic',
              ];
              for (var index = 0; index < families.length; index++) {
                final family = families[(index + cycle) % families.length];
                final text = body.replaceRange(2, 4, '0${cycle + 1}');
                final timings = [
                  _layoutParagraph(text, 460, family),
                  _layoutParagraph(text, 330, family),
                ];
                line({
                  'scenario': mode,
                  'stage': 'font',
                  'family': family,
                  'widths': [460, 330],
                  'layoutUs': timings
                      .map((value) => value.inMicroseconds)
                      .toList(),
                  'round': cycle,
                });
              }
            }
            await sample('closedGc', gc: true);
            line({'scenario': mode, 'stage': 'complete'});
            return;
          }
          final layouts = <Duration>[];
          for (var cycle = 1; cycle <= 50; cycle++) {
            final text = mode == 'paragraphSame'
                ? body
                : body.replaceRange(2, 4, cycle.toString().padLeft(2, '0'));
            layouts.add(_layoutParagraph(text, 460));
            layouts.add(_layoutParagraph(text, 330));
            if (cycle % 10 == 0) {
              await sample('cycle$cycle', layouts: layouts);
              layouts.clear();
            }
          }
          await Future<void>.delayed(const Duration(seconds: 5));
          await sample('closedGc', gc: true);
          line({'scenario': mode, 'stage': 'complete'});
          return;
        }
        binding.addTimingsCallback(onFrames);
        final editor = find.byType(ManuscriptField);
        final ref = find.byType(ManuscriptReferencePane);
        final editableType = find.bySubtype<EditableText>();
        final field = find.descendant(of: editor, matching: editableType);
        Finder tree(String name) =>
            find.byKey(ValueKey(('tree-node', docs[name]!)));
        Finder tab(String kind, String name) =>
            find.byKey(ValueKey(('$kind-tab', docs[name]!)));
        void observeEditor(Finder text, String name) {
          final state = tester.state<EditableTextState>(text);
          observed['$name-controller'] = WeakReference(state.widget.controller);
          observed['$name-focus'] = WeakReference(state.widget.focusNode);
          observed['$name-scroll'] = WeakReference(
            state.widget.scrollController!,
          );
          observed['$name-render'] = WeakReference(state.renderEditable);
        }

        void observeReference(String name) {
          final state = tester.state<ManuscriptReferencePaneState>(ref);
          observed['$name-controller'] = WeakReference(
            state.notationController,
          );
          observed['$name-focus'] = WeakReference(state.focusNode);
          observed['$name-scroll'] = WeakReference(state.scrollController);
        }

        final actionTimes = <int>[];
        final inputLaps = <int>[];
        final saves = <int>[];
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          final elapsed = Stopwatch()..start();
          await tester.tap(target);
          await tester.pumpAndSettle();
          actionTimes.add(elapsed.elapsedMilliseconds);
        }

        Future<void> reference(String name) async {
          await tap(
            find.descendant(
              of: tree(name),
              matching: find.byType(PopupMenuButton<String>),
            ),
          );
          await tap(find.text('参照に開く'));
          expect(tester.widget<ManuscriptReferencePane>(ref).title, name);
        }

        Future<void> close(String name, {bool reference = false}) =>
            tap(find.byTooltip('${reference ? '参照' : ''}タブを閉じる · $name'));
        Future<void> openProject(String id) async {
          left = false;
          await tap(find.byTooltip('プロジェクト一覧'));
          expect(left, isTrue);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          library = await workspace.openProject(id);
          await tester.pumpWidget(desk());
          await tester.pumpAndSettle();
        }

        Future<void> edit(
          String name, {
          required bool auto,
          bool dual = false,
        }) async {
          final manuscript = tester.widget<ManuscriptField>(editor).manuscript;
          final editable = tester.state<EditableTextState>(field);
          final old = manuscript.controller.text;
          for (final offset in [old.length, old.length ~/ 2, 0]) {
            final traceStart = _layoutTrace ? developer.Timeline.now : 0;
            final lap = Stopwatch()..start();
            final current = manuscript.controller.text;
            final composing = current.replaceRange(offset, offset, 'かな');
            final delta = editable as DeltaTextInputClient;
            delta.updateEditingValueWithDeltas([
              TextEditingDeltaInsertion(
                oldText: current,
                textInserted: 'かな',
                insertionOffset: offset,
                selection: TextSelection.collapsed(offset: offset + 2),
                composing: TextRange(start: offset, end: offset + 2),
              ),
            ]);
            final composingUs = _layoutTrace ? lap.elapsedMicroseconds : 0;
            expect(manuscript.save(), isFalse);
            final refuseSaveUs = _layoutTrace ? lap.elapsedMicroseconds : 0;
            delta.updateEditingValueWithDeltas([
              TextEditingDeltaReplacement(
                oldText: composing,
                replacementText: '仮名',
                replacedRange: TextRange(start: offset, end: offset + 2),
                selection: TextSelection.collapsed(offset: offset + 2),
                composing: TextRange.empty,
              ),
            ]);
            final commitUs = _layoutTrace ? lap.elapsedMicroseconds : 0;
            expect(
              manuscript.controller.text,
              current.replaceRange(offset, offset, '仮名'),
            );
            final applyUs = _layoutTrace ? lap.elapsedMicroseconds : 0;
            await tester.pump();
            inputLaps.add(lap.elapsedMicroseconds);
            if (_layoutTrace) {
              final events = await _vmQuery('getVMTimeline', {
                'timeOriginMicros': traceStart,
                'timeExtentMicros': developer.Timeline.now - traceStart,
              }, isolateScoped: false);
              line({
                'stage': 'inputLayoutTrace',
                'scenario': mode,
                'offset': offset,
                'composingUs': composingUs,
                'refuseSaveUs': refuseSaveUs - composingUs,
                'commitUs': commitUs - refuseSaveUs,
                'checkUs': applyUs - commitUs,
                'applyUs': applyUs,
                'pumpUs': inputLaps.last - applyUs,
                'events': [
                  for (final event in (events['traceEvents'] as List? ?? []))
                    if (event['name'] == 'RenderEditable' ||
                        event['name'] == 'LAYOUT')
                      {
                        'name': event['name'],
                        'ph': event['ph'],
                        'ts': event['ts'],
                        'dur': event['dur'],
                      },
                ],
                if (events.containsKey('rpcError')) 'error': events['rpcError'],
              });
            }
          }
          final expected = manuscript.controller.text;
          manuscript.undoEdit();
          manuscript.redoEdit();
          expect(manuscript.controller.text, expected);
          if (dual) {
            final editScroll = tester
                .widget<EditableText>(field)
                .scrollController!;
            editScroll.jumpTo(editScroll.position.maxScrollExtent * .5);
            final refScroll = tester
                .state<ManuscriptReferencePaneState>(ref)
                .scrollController;
            refScroll.jumpTo(refScroll.position.maxScrollExtent * .5);
          }
          if (auto) {
            await Future<void>.delayed(const Duration(milliseconds: 2300));
            await tester.pump();
          } else {
            final save = Stopwatch()..start();
            expect(manuscript.save(), isTrue);
            saves.add(save.elapsedMicroseconds);
          }
          final stored = library.store.document(docs[name]!);
          expect(
            sha256.convert(utf8.encode(stored['body'] as String)),
            sha256.convert(utf8.encode(expected)),
          );
          expect(stored['rev'], manuscript.base);
        }

        final writing = switch (mode) {
          'short' => '短A',
          'medium' => '中A',
          _ => '長A',
        };
        if (_layoutTrace) {
          debugProfileLayoutsEnabled = true;
          final result = await _vmQuery('setVMTimelineFlags', {
            'recordedStreams': ['Dart', 'Embedder'],
          }, isolateScoped: false);
          expect(result.containsKey('rpcError'), isFalse, reason: '$result');
        }
        await tap(tree(writing));
        if (mode == 'same') await reference(writing);
        if (mode == 'different') await reference('長B');
        if (mode == 'refTabs') {
          for (final name in ['長A', '長B', '長C']) {
            await reference(name);
          }
          await tap(tab('reference', '長A'));
        }
        if (mode == 'editTabs') {
          await tap(tree('長B'));
          await tap(tree('長C'));
          await tap(tab('editor', '長A'));
        }
        if (mode != 'soak') {
          observed['manuscript'] = WeakReference(
            tester.widget<ManuscriptField>(editor).manuscript,
          );
          observeEditor(field, 'editor');
          if (ref.evaluate().isNotEmpty) {
            observeReference('reference');
          }
        }
        await sample('opened');
        if (_notationCorpus) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          await tester.pumpAndSettle();
          await sample('displayAfterNotationWait');
        }
        final writingStarted = watch.elapsedMilliseconds;
        if (mode == 'refRepeat' || mode == 'editRepeat') {
          for (var cycle = 1; cycle <= 50; cycle++) {
            if (mode == 'refRepeat') {
              await reference('長B');
              await close('長B', reference: true);
              expect(ref, findsNothing);
            } else {
              await tap(tree('長B'));
              await close('長B');
              expect(tab('editor', '長B'), findsNothing);
            }
            if (cycle % 10 == 0) await sample('cycle$cycle');
          }
        }
        if (mode == 'soak') {
          for (var cycle = 1; cycle <= 50; cycle++) {
            await tap(tree('長B'));
            await tap(tree('長C'));
            await tap(tab('editor', '長A'));
            await reference('長A');
            await reference('長B');
            await reference('長C');
            await tap(tab('reference', '長A'));
            await edit('長A', auto: cycle.isEven, dual: true);
            for (final name in ['長C', '長B', '長A']) {
              await close(name, reference: true);
            }
            for (final name in ['長C', '長B']) {
              await close(name);
            }
            expect(ref, findsNothing);
            line({
              'scenario': mode,
              'stage': 'savedCycle$cycle',
              'elapsedMs': watch.elapsedMilliseconds,
            });
            if (cycle % 10 == 0) {
              await sample('cycle$cycle');
              await openProject(alternate);
              expect(tab('editor', '長A'), findsNothing);
              await sample('project$cycle');
              await openProject(primary);
            }
            final next =
                writingStarted +
                cycle * const Duration(minutes: 30).inMilliseconds ~/ 50;
            while (watch.elapsedMilliseconds < next) {
              await Future<void>.delayed(const Duration(seconds: 1));
              await tester.pump();
            }
          }
        } else {
          await edit(
            writing,
            auto: false,
            dual: mode == 'same' || mode == 'different',
          );
        }
        if (switching) {
          if (mode == 'workNoMenu') {
            await tap(find.byKey(const ValueKey('toggle-reference')));
          } else {
            await reference('長B');
          }
          observeReference('old-reference');
          await openProject(alternate);
          expect(tab('editor', '長A'), findsNothing);
          await sample('afterProjectChange');
          await openProject(primary);
        }
        await sample('beforeClose');
        if (_notationCorpus) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          await tester.pumpAndSettle();
          await sample('inputAfterNotationWait');
        }
        if (mode == 'refTabs') {
          for (final name in ['長C', '長B', '長A']) {
            await close(name, reference: true);
          }
        }
        if (mode == 'same') await close(writing, reference: true);
        if (mode == 'different') await close('長B', reference: true);
        if (mode == 'work' && ref.evaluate().isNotEmpty) {
          await close('長B', reference: true);
        }
        if (mode == 'workNoMenu' && ref.evaluate().isNotEmpty) {
          await close(writing, reference: true);
        }
        if (mode == 'editTabs') {
          await close('長C');
          await close('長B');
        }
        await close(writing);
        expect(editor, findsNothing);
        expect(ref, findsNothing);
        await sample('closed');
        await Future<void>.delayed(const Duration(seconds: 5));
        await sample('closed5s');
        if (mode == 'soak') {
          await Future<void>.delayed(const Duration(seconds: 25));
          await sample('closed30s');
          await Future<void>.delayed(const Duration(seconds: 30));
          await sample('closed60s');
        }
        await sample('closedGc', gc: true);
        if (switching) {
          // A composed finder and its child finder each cache Elements.
          field.reset();
          editableType.reset();
          editor.reset();
          ref.reset();
          await tester.pumpAndSettle();
          await sample('afterFinderResetGc', gc: true);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await sample('afterUnmountGc', gc: true);
        }
        line({
          'actionsMs': actionTimes,
          'inputAndFrameUs': inputLaps,
          'manualSaveUs': saves,
          'scenario': mode,
          'stage': 'complete',
        });
      } finally {
        if (_layoutTrace) debugProfileLayoutsEnabled = false;
        binding.removeTimingsCallback(onFrames);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        workspace.close();
        await root.delete(recursive: true);
      }
    },
    skip: mode == null,
    timeout: const Timeout(Duration(minutes: 45)),
  );
}

Duration _layoutParagraph(String text, double width, [String? family]) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontSize: 17, height: 1.7, fontFamily: family),
    ),
    textDirection: TextDirection.ltr,
  );
  try {
    final watch = Stopwatch()..start();
    painter.layout(maxWidth: width);
    return watch.elapsed;
  } finally {
    painter.dispose();
  }
}

Future<File> _seed(Directory root) async {
  final file = File.fromUri(root.uri.resolve('seed.sqlite'));
  final db = Store.open(file.path, create: true);
  try {
    db.db.execute('PRAGMA journal_mode=DELETE');
    final work = db.createWork('合成作品A', useTemplate: false);
    final other = db.createWork('合成作品B', useTemplate: false);
    db.createNode(other, null, '別作品の文書', false);
    for (final (name, count) in [
      ('短A', 6),
      ('中A', 120),
      ('長A', 1200),
      ('長B', 1200),
      ('長C', 1200),
    ]) {
      final id = db.createNode(work, null, name, false);
      const line = '架空の文章abcd1234。';
      final plain = line * 7;
      const notation = '｜架空《かくう》《《注目》》';
      final marked = plain.replaceRange(0, notation.length, notation);
      db.save(
        'seed',
        id,
        0,
        name +
            List.generate(
              count,
              (index) => _notationCorpus && index % 20 == 0 ? marked : plain,
            ).join('\n'),
      );
    }
    return file;
  } finally {
    db.close();
  }
}
