import 'package:sqlite3/sqlite3.dart';

const editorProjectApplicationId = 0x53545052;
const editorProjectVersion = 2;

enum ProjectWritePoint {
  draftBody,
  draftAnchor,
  draftLink,
  revisionBody,
  revisionAnchor,
  revisionLink,
}

/// Installed only in the isolated writable project format. SQLite rolls the
/// observations back along with all other rows on a failed transaction.
void createEditorProjectState(Database db, String originSeal) {
  db.execute('''
    PRAGMA user_version=$editorProjectVersion;
    CREATE TABLE editor_state(
      slot INTEGER PRIMARY KEY CHECK(slot=1),
      origin_seal TEXT NOT NULL,
      ticket INTEGER NOT NULL CHECK(ticket>=0),
      dirty INTEGER NOT NULL CHECK(dirty IN (0,1))
    ) STRICT;
    CREATE INDEX editor_draft_open ON drafts(doc,base,updated DESC,id);
  ''');
  db.execute('INSERT INTO editor_state VALUES(1,?,0,0)', [originSeal]);

  for (final table in const [
    'works',
    'nodes',
    'documents',
    'revisions',
    'drafts',
    'revision_decoration',
    'draft_decoration',
    'revision_reference',
    'draft_reference',
    'settings',
    'migration_metadata',
    'project_import',
    'import_intent',
    'import_receipt',
    'normal_import',
    'legacy_raw',
  ]) {
    for (final verb in const ['insert', 'update', 'delete']) {
      db.execute('''
        CREATE TRIGGER editor_touch_${table}_$verb AFTER $verb ON "$table"
        BEGIN
          UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
        END;
      ''');
    }
  }
}

int verifiedEditorTicket(Database db, {String? originSeal}) {
  final rows = db.select('SELECT * FROM editor_state');
  if (rows.length != 1 ||
      rows.single['slot'] != 1 ||
      rows.single['dirty'] != 0 ||
      (originSeal != null && rows.single['origin_seal'] != originSeal)) {
    throw const FormatException('プロジェクトDBの保存状態を確認できません。');
  }
  return rows.single['ticket'] as int;
}
