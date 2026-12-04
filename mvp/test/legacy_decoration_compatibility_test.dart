import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/store.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('v1のバックアップのバイト列を保ち、コピー側の本文・下書きを移行する', () async {
    final temp = Directory.systemTemp.createTempSync('stage18-v1-');
    final original = File.fromUri(temp.uri.resolve('v1.sqlite'));
    final destination = File.fromUri(temp.uri.resolve('copy.sqlite'));
    const body = '｜海《うみ》\r\n《《合成》》😀';
    try {
      final writer = Store.open(original.path, create: true);
      late final String doc;
      try {
        final work = writer.createWork('旧形式', useTemplate: false);
        doc = writer.createNode(work, null, '本文', false);
        writer.save('text', doc, 0, body);
        writer.keepDraft('legacy-draft', doc, 1, body);
        writer.db.execute('''
          DROP TABLE draft_reference;
          DROP TABLE revision_reference;
          DROP INDEX draft_for_document;
          DROP TABLE revision_decoration;
          DROP TABLE draft_decoration;
          PRAGMA user_version=1;
        ''');
      } finally {
        writer.close();
      }
      final before = original.readAsBytesSync();
      await Store.restore(original, destination);
      expect(original.readAsBytesSync(), before);
      final copy = Store.open(destination.path);
      try {
        expect(Store.verifySchema(copy.db), schemaVersion);
        expect(copy.document(doc), {'rev': 1, 'body': body});
        expect(copy.pendingDraft(doc, 1)?['body'], body);
        expect(copy.db.select('SELECT * FROM revision_decoration'), isEmpty);
      } finally {
        copy.close();
      }
      final readOnly = sqlite3.open(original.path, mode: OpenMode.readOnly);
      try {
        expect(Store.verifySchema(readOnly), 1);
      } finally {
        readOnly.close();
      }
    } finally {
      temp.deleteSync(recursive: true);
    }
  });

  test('旧テーブルを持つSQLiteの本文と旧下書きを保持し、新しい装飾行を作らない', () {
    final temp = Directory.systemTemp.createTempSync('stage18-legacy-');
    final path = File.fromUri(temp.uri.resolve('synthetic.sqlite')).path;
    const saved = '\ufeff猫（ねこ）😀\r\nそのまま\u0000';
    const pending = '｜猫《ねこ》\r\n$saved';
    const old = '別の下書き《《記法》》';
    const payload =
        '[{"id":"old","kind":"ruby","start":1,"end":2,"anchor":"猫","reading":"旧","status":"active"}]';
    final seed = Store.open(path, create: true);
    final work = seed.createWork('合成作品', useTemplate: false);
    final id = seed.createNode(work, null, '合成章', false);
    seed.save('seed', id, 0, saved);
    seed.keepDraft('old', id, 0, old);
    seed.keepDraft('open', id, 1, pending);
    seed.db.execute('INSERT INTO revision_decoration VALUES(?,1,?)', [
      id,
      payload,
    ]);
    seed.db.execute('INSERT INTO draft_decoration VALUES(?,?),(?,?)', [
      'old',
      payload,
      'open',
      payload,
    ]);
    seed.close();

    final store = Store.open(path);
    final editor = Manuscript(store, id);
    try {
      expect(store.document(id), {'rev': 1, 'body': saved});
      expect(editor.controller.text, pending);
      expect(store.pendingDraft(id, 0)?['body'], old);
      expect(editor.save(), isTrue);
      expect(store.document(id), {'rev': 2, 'body': pending});
      expect(store.manuscriptVersion(id, 1).body, saved);
      final historical = store.db
          .select('SELECT rev,payload FROM revision_decoration')
          .single;
      expect(historical['rev'], 1);
      expect(historical['payload'], payload);
      expect(
        store.db
            .select('SELECT draft,payload FROM draft_decoration')
            .single['draft'],
        'old',
      );
      expect(store.pendingDraft(id, 0)?['body'], old);
      store.checkIntegrity();
    } finally {
      editor.dispose();
      store.close();
      temp.deleteSync(recursive: true);
    }
  });
}
