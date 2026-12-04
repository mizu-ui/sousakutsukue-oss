import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_reference.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory temp;
  late Store store;
  late String source;
  late String target;
  late String sibling;
  late String second;
  late String folder;
  const body = '前😀猫猫か\u3099後';
  const targetBody = '導入\n本来の姿を記す';
  setUp(() {
    temp = Directory.systemTemp.createTempSync('novel-links-');
    store = Store.open(
      File.fromUri(temp.uri.resolve('library.db')).path,
      create: true,
    );
    final one = store.createWork('本文側', useTemplate: false);
    final two = store.createWork('設定側', useTemplate: false);
    final firstFolder = store.createNode(two, null, '資料', true);
    folder = store.createNode(two, null, '移動先', true);
    source = store.createNode(one, null, '同名', false);
    sibling = store.createNode(two, firstFolder, '同名', false);
    second = store.createNode(one, null, 'もう一つの参照元', false);
    target = store.createNode(two, firstFolder, '人物設定', false);
    store.save('first', source, 0, body);
    store.save('second', second, 0, '別の参照');
    store.save('target', target, 0, targetBody);
    store.save('same', sibling, 0, body);
  });
  tearDown(() {
    store.close();
    temp.deleteSync(recursive: true);
  });

  ManuscriptReference anchor(Manuscript editor) {
    editor.setReference(
      name: '本来の姿',
      selection: const TextRange(start: 3, end: 7),
    );
    return editor.references.single;
  }

  testWidgets(
    'anchors and sources share edit, undo, uncertainty and durable IDs',
    (tester) async {
      final editor = Manuscript(store, source);
      try {
        editor.setReference(
          name: '最初の猫',
          selection: const TextRange(start: 3, end: 4),
        );
        editor.setReference(
          target: (document: target, anchor: null, project: null),
          selection: const TextRange(start: 4, end: 5),
        );

        final first = editor.references.first.id;
        final link = editor.references.last.id;
        editor.setReference(id: first, name: '改名');
        expect(editor.reference(first)!.name, '改名');
        expect(
          () => editor.setReference(
            id: first,
            name: '改名',
            selection: const TextRange(start: 2, end: 4),
          ),
          throwsStateError,
        );

        void edit(int start, int end, String inserted) {
          final next = TextEditingValue(
            text: editor.controller.text.replaceRange(start, end, inserted),
          );
          editor.applyTrackedInput(next, [
            (
              operation: (start: start, end: end, inserted: inserted),
              composingBefore: TextRange.empty,
            ),
          ], () => editor.controller.value = next);
        }

        edit(0, 0, '先頭');
        expect(editor.reference(first)!.range.start, 5);
        expect(editor.reference(link)!.range.start, 6);
        edit(5, 6, '');
        expect(
          editor.reference(first)!.range.status,
          DecorationStatus.rangeLost,
        );
        expect(editor.reference(link)!.range.start, 5);
        editor.undoEdit();
        expect(editor.reference(first)!.range.status, DecorationStatus.active);
        editor.redoEdit();
        expect(
          editor.reference(first)!.range.status,
          DecorationStatus.rangeLost,
        );
        editor.undoEdit();

        editor.applyUncertainInput(
          editor.controller.value,
          () {},
          affected: const TextRange(start: 5, end: 6),
        );
        expect(
          editor.reference(first)!.range.status,
          DecorationStatus.needsReview,
        );
        expect(editor.reference(link)!.range.status, DecorationStatus.active);
        editor.setReference(
          id: first,
          name: '改名',
          selection: const TextRange(start: 6, end: 7),
        );
        expect(editor.reference(first)!.range.status, DecorationStatus.active);
        expect(editor.save(), isTrue);

        final reopened = Manuscript(store, source);
        try {
          expect(reopened.controller.text, '先頭$body');
          expect(reopened.reference(first)!.range.start, 6);
          expect(reopened.reference(link)!.id, link);
        } finally {
          reopened.dispose();
        }
        editor.removeReference(first);
        expect(editor.reference(first), isNull);
        editor.undoEdit();
        expect(editor.reference(first)!.id, first);
        edit(6, 7, '犬');
        expect(
          editor.reference(first)!.range.status,
          DecorationStatus.rangeLost,
        );
      } finally {
        editor.dispose();
      }
    },
  );

  testWidgets('backlinks distinguish targets, drafts and identical documents', (
    tester,
  ) async {
    final destination = Manuscript(store, target);
    final sender = Manuscript(store, source);
    final another = Manuscript(store, second);
    try {
      final mark = anchor(destination);
      final toAnchor = (document: target, anchor: mark.id, project: null);
      final toDocument = (document: target, anchor: null, project: null);
      sender.setReference(
        target: toAnchor,
        selection: const TextRange(start: 3, end: 4),
      );
      sender.setReference(
        target: toDocument,
        selection: const TextRange(start: 4, end: 5),
      );
      another.setReference(
        target: toAnchor,
        selection: const TextRange(start: 0, end: 2),
      );
      expect(store.references.forOpen(target).single.id, mark.id);
      expect(store.references.backlinkCount(target), 3);
      final incoming = store.references.backlinks(target);
      expect(
        incoming.map((link) => link.document),
        containsAll([source, second]),
      );
      expect(incoming.where((row) => row.document == sibling), isEmpty);
      expect(
        incoming
            .where((row) => row.document == source)
            .map((row) => row.link.range.start),
        [3, 4],
      );
      expect(store.references.backlinks(target, anchor: mark.id).length, 2);
      expect(incoming.first.excerpt, isNotEmpty);
      sender.save();
      another.save();
      destination.save();
      expect(store.references.backlinkCount(target), 3);

      store.renameNode(target, '人物設定（改名）');
      store.move(target, folder);
      expect(store.references.locate(target)!.node['name'], '人物設定（改名）');
      expect(store.references.locate(target)!.ancestors, [folder]);
      expect(store.references.backlinkCount(target), 3);
      store.trashNode(folder, true);
      expect(store.references.locate(target), isNull);
      store.trashNode(folder, false);
      expect(store.references.locate(target), isNotNull);

      final original = sender.references.first;
      sender.setReference(
        id: original.id,
        target: (document: sibling, anchor: null, project: null),
      );
      expect(store.references.backlinkCount(target), 2);
      expect(store.references.backlinks(sibling).single.link.id, original.id);
      sender.removeReference(original.id);
      expect(store.references.backlinkCount(sibling), 0);
      destination.removeReference(mark.id);
      expect(store.references.forOpen(target), isEmpty);
      expect(
        store.references.backlinks(target, anchor: mark.id).single.link.target,
        toAnchor,
      );
      expect(store.document(source)['body'], body);
    } finally {
      destination.dispose();
      sender.dispose();
      another.dispose();
    }
  });

  test(
    'rollback, version 2 restoration, and v3 exports retain stable references',
    () async {
      final old = File.fromUri(temp.uri.resolve('old.db'));
      await store.export(old);
      final legacy = sqlite3.open(old.path);
      try {
        legacy.execute('DROP TABLE draft_reference');
        legacy.execute('DROP TABLE revision_reference');
        legacy.execute('DROP INDEX draft_for_document');
        legacy.execute('PRAGMA user_version=2');
      } finally {
        legacy.close();
      }
      final bytes = old.readAsBytesSync();
      final copy = File.fromUri(temp.uri.resolve('copy.db'));
      await Store.restore(old, copy);
      expect(old.readAsBytesSync(), bytes);
      final migrated = Store.open(copy.path);
      try {
        expect(Store.verifySchema(migrated.db), schemaVersion);
        expect(migrated.document(source)['body'], body);
        expect(migrated.references.forOpen(source), isEmpty);
      } finally {
        migrated.close();
      }

      const storedAnchor = (
        id: 'target-anchor',
        name: '本来の姿',
        target: null,
        range: (
          start: 3,
          end: 7,
          anchor: '本来の姿',
          status: DecorationStatus.active,
        ),
      );
      store.save(
        'anchor',
        target,
        1,
        targetBody,
        manuscriptReferences: [storedAnchor],
      );
      const mark = (
        id: 'test-link',
        name: null,
        range: (start: 3, end: 4, anchor: '猫', status: DecorationStatus.active),
      );
      final link = (
        id: mark.id,
        name: mark.name,
        range: mark.range,
        target: (document: target, anchor: storedAnchor.id, project: null),
      );
      expect(
        () => store.save(
          'failed',
          source,
          1,
          body,
          manuscriptReferences: [link],
          afterRevision: () => throw StateError('rollback'),
        ),
        throwsStateError,
      );
      expect(store.document(source)['rev'], 1);
      expect(store.references.revision(source, 2), isEmpty);
      expect(store.references.draft('failed').single.id, 'test-link');
      expect(
        store.save('failed', source, 1, body, manuscriptReferences: [link]),
        2,
      );
      expect(store.references.draft('failed'), isEmpty);
      final export = File.fromUri(temp.uri.resolve('export.db'));
      final restored = File.fromUri(temp.uri.resolve('restored.db'));
      await store.export(export);
      await Store.restore(export, restored);
      final recovered = Store.open(restored.path);
      try {
        expect(recovered.references.backlinks(target).single.link, link);
        expect(recovered.document(source)['body'], body);
        expect(recovered.references.forOpen(target).single, storedAnchor);
        expect(recovered.references.locate(target), isNotNull);
      } finally {
        recovered.close();
      }
    },
  );
}
