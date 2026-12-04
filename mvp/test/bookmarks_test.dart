import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/bookmarks.dart';
import 'package:mvp/manuscript_search.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/store.dart';
import 'package:mvp/writing_position.dart';

void main() {
  test('replacement rollback leaves bookmarks intact, committed unknown positions require review', () {
    final root = Directory.systemTemp.createTempSync('stage20-rollback-');
    final store = Store.open(
      File.fromUri(root.uri.resolve('test.db')).path,
      create: true,
    );
    addTearDown(() {
      store.close();
      root.deleteSync(recursive: true);
    });
    final work = store.createWork('合成', useTemplate: false);
    final doc = store.createNode(work, null, '対象', false);
    const body = '合成原稿😀';
    store.save('seed', doc, 0, body);
    final shelf = BookmarkShelf(root, 'book', work);
    final point = WritingPosition.at(doc, body, 2, searchFingerprint(body));
    shelf.change('one', (id: 'one', name: '', position: point));
    final plan = store.previewReplacement(work, '原稿', '下書き');
    store.db.execute(
      "CREATE TEMP TRIGGER stage20_reject BEFORE INSERT ON revisions BEGIN SELECT RAISE(ABORT,'synthetic failure'); END",
    );
    expect(() => store.applyReplacement(plan), throwsA(anything));
    expect(store.document(doc)['body'], body);
    expect(
      BookmarkShelf(root, 'book', work)['one']!.position.matches(body),
      isTrue,
    );
    expect(store.drafts(), isEmpty);
    store.db.execute('DROP TRIGGER stage20_reject');
    final opened = Manuscript(store, doc);
    addTearDown(opened.dispose);
    opened.onBodyChanged = (session, before, after, edits, record) =>
        shelf.tracked(doc, before.text, after.text, edits, composing: false);
    opened.adoptCommittedVersion(store.applyReplacement(plan)[doc]!);
    shelf.flush();
    expect(shelf['one']!.position.valid, isFalse);
    opened.adoptCommittedVersion(
      store.restoreManuscriptVersion(work, doc, 2, 1),
    );
    shelf.flush();
    expect(opened.controller.text, body);
    expect(shelf['one']!.position.valid, isFalse);
  });

  test('shelf reopens, follows explicit edits, rejects uncertainty, and permits reset', () {
    final dir = Directory.systemTemp.createTempSync('stage20-bookmarks-');
    addTearDown(() => dir.deleteSync(recursive: true));
    const body = '前😀本文\r\n終';
    var shelf = BookmarkShelf(dir, 'book', 'work');
    var position = WritingPosition.at('a', body, 2, searchFingerprint(body));
    expect(position.offset, 1);
    expect(position.matches(body), isTrue);
    shelf.change('one', (id: 'one', name: '', position: position));
    shelf.change('two', (
      id: 'two',
      name: '終',
      position: WritingPosition.at(
        'a',
        body,
        body.length,
        searchFingerprint(body),
      ),
    ));
    shelf.change('three', (
      id: 'three',
      name: '別章',
      position: WritingPosition.at('b', body, 0, searchFingerprint(body)),
    ));
    const shifted = '入力$body';
    shelf.tracked('a', body, shifted, [
      (start: 0, end: 0, inserted: '入力'),
    ], composing: false);
    shelf.flush();
    shelf = BookmarkShelf(dir, 'book', 'work');
    position = shelf['one']!.position;
    expect(position.offset, 3);
    expect(position.matches(shifted), isTrue);
    expect(shelf['two']!.position.offset, shifted.length);
    expect(shelf['three']!.position.matches(body), isTrue);
    expect(position.matches('再発行$shifted'), isFalse);
    final removed = shifted.replaceRange(3, 5, '');
    shelf.tracked('a', shifted, removed, [
      (start: 3, end: 5, inserted: ''),
    ], composing: false);
    shelf.flush();
    expect(shelf['one']!.position.valid, isFalse);
    expect(shelf['two']!.position.matches(removed), isTrue);
    final reset = WritingPosition.at(
      'a',
      removed,
      0,
      searchFingerprint(removed),
    );
    shelf.change('one', (id: 'one', name: '変更済み', position: reset));
    shelf.change('two', null);
    shelf = BookmarkShelf(dir, 'book', 'work');
    expect(shelf['one']!.name, '変更済み');
    expect(shelf['one']!.position.matches(removed), isTrue);
    expect(shelf['two'], isNull);
    expect(BookmarkShelf(dir, 'book', 'other').items, isEmpty);
  });

  test('an in-progress IME change does not publish a bookmark checkpoint', () {
    final dir = Directory.systemTemp.createTempSync('stage20-bookmark-ime-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final shelf = BookmarkShelf(dir, 'book', 'work');
    const before = '合成';
    const after = '仮合成';
    final point = WritingPosition.at('a', before, 0, searchFingerprint(before));
    shelf.change('one', (id: 'one', name: '', position: point));
    shelf.tracked('a', before, after, [
      (start: 0, end: 0, inserted: '仮'),
    ], composing: true);
    shelf.flush();
    expect(BookmarkShelf(dir, 'book', 'work')['one']!.position.offset, 0);
    shelf.tracked('a', after, after, null, composing: false);
    shelf.flush();
    expect(
      BookmarkShelf(dir, 'book', 'work')['one']!.position.matches(after),
      isTrue,
    );
  });
}
