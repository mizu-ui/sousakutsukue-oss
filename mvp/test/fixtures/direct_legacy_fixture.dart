import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

const syntheticLegacyBody = '\ufeff架空の本文😀\r\n\t  末尾\u0000 \n';

File createDirectLegacyFixture(File file) {
  final db = sqlite3.open(file.path);
  try {
    db.execute('''
      PRAGMA user_version=10;
      CREATE TABLE novel (
        id INTEGER PRIMARY KEY, title TEXT NOT NULL, number INTEGER NOT NULL,
        lwt TEXT NOT NULL, ct TEXT NOT NULL
      );
      CREATE TABLE chapter (
        id INTEGER PRIMARY KEY, name TEXT NOT NULL, category TEXT,
        number INTEGER NOT NULL, version INTEGER NOT NULL,
        committime TEXT NOT NULL, parent_id INTEGER NOT NULL, body TEXT,
        extra BLOB
      );
      CREATE TABLE android_metadata (locale TEXT);
      INSERT INTO android_metadata VALUES ('ja_JP');
      INSERT INTO novel VALUES
        (51,'架空の同名作品',30,'2001-01-01','2000-01-01'),
        (3,'架空の同名作品',10,'2002-01-01','2000-06-01');
      INSERT INTO chapter VALUES
        (72,'架空の同名文書','chapter',4,12,'2002-05-01',3,'',X'0900'),
        (12,'架空の同名文書','chapter',4,19,'2002-04-01',3,NULL,0.125),
        (13,'架空のメモ',NULL,3,0,'2000-06-15',3,'仮のメモ',NULL),
        (24,'架空の文書','未知の分類',0,42,'2001-01-01',51,'試験だけの文章',42);
    ''');
    db.execute('INSERT INTO chapter VALUES (?,?,?,?,?,?,?,?,?)', [
      6,
      '架空の本文',
      'chapter',
      2,
      123,
      '架空の日時表記',
      3,
      syntheticLegacyBody,
      '追加列の架空の値',
    ]);
    for (var i = 100; i < 140; i++) {
      db.execute('INSERT INTO chapter VALUES (?,?,?,?,?,?,?,?,?)', [
        i,
        '架空の章 $i',
        'chapter',
        i,
        7,
        '2002-01-01',
        51,
        '架空の日本語😀 $i',
        null,
      ]);
    }
  } finally {
    db.close();
  }
  return file;
}

void main(List<String> arguments) =>
    createDirectLegacyFixture(File(arguments.single));
