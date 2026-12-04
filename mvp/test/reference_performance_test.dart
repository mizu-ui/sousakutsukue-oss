import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_field.dart';

void main() {
  testWidgets(
    'measure edits, reference tracking, backlink listing and a 100k jump',
    (tester) async {
      final temp = Directory.systemTemp.createTempSync('novel-reference-perf-');
      final library = await Library.start(temp);
      final store = library.store;
      final work = store.createWork('測定用作品', useTemplate: false);
      final plain = store.createNode(work, null, '本文のみ', false);
      final linked = store.createNode(work, null, '参照本文', false);
      final target = store.createNode(work, null, '資料', false);
      final line = List.filled(100, '文').join() + '\n';
      final text = List.filled(1000, line).join() + '終端';
      final length = text.length;
      const leaf = '終端';
      final anchorRange = (
        start: length - leaf.length,
        end: length,
        anchor: leaf,
        status: DecorationStatus.active,
      );
      store.save('plain', plain, 0, text);
      store.save(
        'linked',
        linked,
        0,
        text,
        manuscriptReferences: [
          (id: 'anchor', name: '終端', target: null, range: anchorRange),
          for (var i = 0; i < 12; i++)
            (
              id: 'near-$i',
              name: null,
              target: (document: target, anchor: null, project: null),
              range: (
                start: i * 50,
                end: i * 50 + 1,
                anchor: '文',
                status: DecorationStatus.active,
              ),
            ),
        ],
      );
      store.save(
        'target',
        target,
        0,
        '目次',
        manuscriptReferences: [
          (
            id: 'far',
            name: null,
            target: (document: linked, anchor: 'anchor', project: null),
            range: (
              start: 0,
              end: 2,
              anchor: '目次',
              status: DecorationStatus.active,
            ),
          ),
        ],
      );
      store.setSetting('work', work);
      store.setSetting('document', target);

      int median(List<int> values) => (values..sort())[values.length ~/ 2];
      int editSample(String doc) {
        final editor = Manuscript(store, doc);
        try {
          final samples = <int>[];
          for (var i = 0; i < 8; i++) {
            final before = editor.controller.text;
            final edit = (
              start: 0,
              end: i.isOdd ? 1 : 0,
              inserted: i.isOdd ? '' : '始',
            );
            final next = TextEditingValue(
              text: before.replaceRange(edit.start, edit.end, edit.inserted),
            );
            final timer = Stopwatch()..start();
            editor.applyTrackedInput(next, [
              (operation: edit, composingBefore: TextRange.empty),
            ], () => editor.controller.value = next);
            timer.stop();
            if (i > 1) samples.add(timer.elapsedMicroseconds);
          }
          expect(editor.controller.text, text);
          if (doc == linked) {
            expect(editor.reference('anchor')!.range, anchorRange);
            expect(editor.reference('near-0')!.range.start, 0);
          }
          return median(samples);
        } finally {
          editor.dispose();
        }
      }

      final plainUs = editSample(plain);
      final linkedUs = editSample(linked);
      final backlinkSamples = <int>[];
      for (var i = 0; i < 8; i++) {
        final timer = Stopwatch()..start();
        final links = store.references.backlinks(target);
        timer.stop();
        expect(links.length, 12);
        if (i > 1) backlinkSamples.add(timer.elapsedMicroseconds);
      }

      await tester.pumpWidget(NovelApp(library));
      try {
        final field = find.byType(ManuscriptField);
        final editor = tester.widget<ManuscriptField>(field).manuscript;
        editor.controller.selection = const TextSelection(
          baseOffset: 0,
          extentOffset: 2,
        );
        await tester.tap(find.text('参照'));
        await tester.pumpAndSettle();
        final linkButton = find.text('リンクを開く');
        final clock = Stopwatch()..start();
        await tester.tap(linkButton);
        await tester.pumpAndSettle();
        clock.stop();
        final current = tester.widget<ManuscriptField>(field).manuscript;
        expect(current.id, linked);
        expect(current.revealedRange!.start, length - leaf.length);
        final editable = tester.state<EditableTextState>(
          find.bySubtype<EditableText>(),
        );
        expect(editable.renderEditable.offset.pixels, greaterThan(0));
        print(
          'PERF_US units=$length plain_edit=$plainUs reference_edit=$linkedUs '
          'backlink_list=${median(backlinkSamples)} jump=${clock.elapsedMicroseconds}',
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        temp.deleteSync(recursive: true);
      }
    },
  );
}
