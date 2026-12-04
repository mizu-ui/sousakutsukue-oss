import 'dart:convert';
import 'dart:io';

import 'package:mvp/reference_store.dart' show referenceSchema;
import 'package:mvp/store.dart' show applicationId, decorationSchema, schema;
import 'package:sqlite3/sqlite3.dart';

const firstBody = '猫😀か\u3099 \r\n';
const secondBody = '同じ見出し';
const oldFingerprint =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

File syntheticDatabase(Directory root, String name, {int version = 3}) {
  final file = File.fromUri(root.uri.resolve(name));
  final db = sqlite3.open(file.path);
  try {
    db.execute('PRAGMA foreign_keys=ON');
    db.execute(schema);
    if (version >= 2) db.execute(decorationSchema);
    if (version >= 3) db.execute(referenceSchema);
    db.execute('PRAGMA application_id=$applicationId');
    db.execute('PRAGMA user_version=$version');
    db.execute('BEGIN');
    db.execute(
      "INSERT INTO works VALUES ('w1','同名',0,0),('w2','同名',1,0),('w3','削除',2,1)",
    );
    db.execute('''
      INSERT INTO nodes VALUES
        ('f1','w1',NULL,'分類','folder',0,0),
        ('deleted','w1',NULL,'ゴミ箱','folder',1,1),
        ('d1','w1','f1','同名','document',0,0),
        ('d2','w2',NULL,'同名','document',0,0)
    ''');
    db.execute("INSERT INTO documents VALUES ('d1',2),('d2',0)");
    db.execute(
      "INSERT INTO revisions VALUES ('d1',0,NULL,'created'),('d1',1,'','middle'),"
      "('d1',2,?,'current'),('d2',0,?,'created')",
      [firstBody, secondBody],
    );
    db.execute(
      "INSERT INTO drafts VALUES ('old','d1',1,'古い下書き','old-time'),"
      "('open','d1',2,?,'new-time')",
      [firstBody],
    );
    db.execute(
      "INSERT INTO settings VALUES ('template','[\"本文\"]'),('work','w1'),('document','d1')",
    );
    db.execute("INSERT INTO import_intent VALUES ('request',?)", [
      jsonEncode([1, oldFingerprint, 'normal']),
    ]);
    db.execute(
      "INSERT INTO import_receipt VALUES ('request','[\"w1\",\"w2\"]')",
    );
    db.execute("INSERT INTO normal_import VALUES (?,'request')", [
      oldFingerprint,
    ]);
    db.execute(
      "INSERT INTO legacy_raw VALUES ('request','chapter',12,'d1',?)",
      [
        jsonEncode({
          'id': 12,
          'name': '同名',
          'category': 'chapter',
          'number': 2,
          'version': 4,
          'committime': 'raw date',
          'parent_id': 7,
          'body': firstBody,
          'extra': {'blob': 'AAE='},
        }),
      ],
    );
    if (version >= 2) {
      final marks = jsonEncode([
        {
          'id': 'decor',
          'kind': 'ruby',
          'start': 0,
          'end': 1,
          'anchor': '猫',
          'reading': 'ねこ',
          'status': 'active',
        },
      ]);
      db.execute("INSERT INTO revision_decoration VALUES ('d1',2,?)", [marks]);
      db.execute("INSERT INTO draft_decoration VALUES ('open',?)", [marks]);
    }
    if (version >= 3) {
      db.execute('''
        INSERT INTO revision_reference VALUES
          ('d2',0,'anchor','項目',NULL,NULL,0,2,'同じ','active'),
          ('d1',2,'link',NULL,'d2','anchor',0,1,'猫','active')
      ''');
      db.execute('''
        INSERT INTO draft_reference VALUES
          ('open','link',NULL,'d2','anchor',0,1,'猫','active')
      ''');
    }
    db.execute('COMMIT');
  } finally {
    db.close();
  }
  return file;
}

void changeDatabase(File file, void Function(Database) change) {
  final db = sqlite3.open(file.path);
  try {
    change(db);
  } finally {
    db.close();
  }
}
