part of 'store.dart';

enum LibraryWritePoint {
  creating,
  copying,
  converting,
  beforePublish,
  beforeActive,
  afterActive,
  beforeCatalogPublish,
  afterCatalogPublish,
}

FileSystemEntityType _fileKind(File file) =>
    FileSystemEntity.typeSync(file.path, followLinks: false);

void _checkLibraryDestination(File file) {
  for (final suffix in ['', '-wal', '-journal', '-shm']) {
    if (_fileKind(File('${file.path}$suffix')) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException('同名のファイルがあるため確定できません。', file.path);
    }
  }
}

({Database connection, int version}) _openCheckedLibrary(File file) {
  final type = _fileKind(file);
  if (type != FileSystemEntityType.file) {
    throw const FormatException('通常のSQLiteファイルが見つかりません。');
  }
  if (file.lengthSync() == 0) {
    throw const FormatException('0バイトのSQLiteファイルです。作成が中断された可能性があります。');
  }
  try {
    final db = openSqliteDatabase(file.path, mode: OpenMode.readOnly);
    try {
      _libraryPragmas(db);
      db.execute('PRAGMA query_only=ON; BEGIN');
      final version = Store.verifySchema(db);
      Store.integrity(db);
      return (connection: db, version: version);
    } catch (_) {
      db.close();
      rethrow;
    }
  } on SqliteException {
    throw const FormatException('SQLiteを読み取り専用で検査できませんでした。破損や使用状況を確認してください。');
  }
}

T _checkedLibraryRead<T>(File file, T Function(Database, int) read) {
  final checked = _openCheckedLibrary(file);
  try {
    return read(checked.connection, checked.version);
  } finally {
    checked.connection.close();
  }
}

void _libraryPragmas(Database db) => db.execute(
  'PRAGMA trusted_schema=OFF; PRAGMA foreign_keys=ON; PRAGMA busy_timeout=4000',
);

void _requireCurrentLibrary(int version) {
  if (version != schemaVersion &&
      version != legacyProposalSchemaVersion &&
      version != legacyAuthorReviewSchemaVersion) {
    throw const FormatException('旧版はライブラリ画面から変換して開いてください。');
  }
}

void _discardOwnedStage(Directory stage) {
  try {
    stage.deleteSync(recursive: true);
  } on FileSystemException {
    // A retained staging directory is never presented as a library.
  }
}

void _publishLibrary(
  File staged,
  File destination,
  void Function(LibraryWritePoint)? checkpoint,
) {
  _checkedLibraryRead(staged, (_, version) => _requireCurrentLibrary(version));
  _checkLibraryDestination(destination);
  checkpoint?.call(LibraryWritePoint.beforePublish);
  publishFileExclusive(staged, destination);
}

void _createLibrary(
  File destination,
  void Function(LibraryWritePoint)? checkpoint,
) {
  _checkLibraryDestination(destination);
  final stage = destination.parent.createTempSync('.legacy-stage-');
  try {
    final file = File.fromUri(stage.uri.resolve('library.sqlite'));
    final db = openSqliteDatabase(file.path);
    try {
      _libraryPragmas(db);
      db.execute('PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL');
      atomic(db, () {
        db.execute(schema);
        checkpoint?.call(LibraryWritePoint.creating);
        db.execute(decorationSchema);
        db.execute(referenceSchema);
        db.execute(
          'PRAGMA application_id=$applicationId; PRAGMA user_version=$schemaVersion',
        );
      });
    } finally {
      db.close();
    }
    _publishLibrary(file, destination, checkpoint);
  } finally {
    _discardOwnedStage(stage);
  }
}

Future<void> _restoreLibrary(
  File source,
  File destination,
  void Function(LibraryWritePoint)? checkpoint,
) async {
  _checkLibraryDestination(destination);
  final stage = destination.parent.createTempSync('.legacy-stage-');
  try {
    final file = File.fromUri(stage.uri.resolve('library.sqlite'));
    final output = openSqliteDatabase(file.path);
    try {
      // Keep the connection validating the source alive until its snapshot is copied.
      await _copyVerifiedLibrary(source, output, checkpoint);
      output.execute('PRAGMA journal_mode=DELETE; PRAGMA synchronous=FULL');
      _libraryPragmas(output);
      atomic(output, () {
        final version = Store.verifySchema(output);
        if (version == 1) output.execute(decorationSchema);
        if (version < schemaVersion) {
          output.execute(referenceSchema);
          checkpoint?.call(LibraryWritePoint.converting);
          output.execute('PRAGMA user_version=$schemaVersion');
        }
      });
      output.execute('PRAGMA journal_mode=WAL');
    } finally {
      output.close();
    }
    _publishLibrary(file, destination, checkpoint);
  } finally {
    _discardOwnedStage(stage);
  }
}

Future<void> _copyVerifiedLibrary(
  File source,
  Database output,
  void Function(LibraryWritePoint)? checkpoint,
) async {
  final input = _openCheckedLibrary(source).connection;
  try {
    var reported = false;
    final deadline = Stopwatch()..start();
    await for (final _ in input.backup(output, nPage: 64)) {
      if (deadline.elapsed > const Duration(seconds: 60)) {
        throw const FormatException('SQLiteスナップショットを時間内に作成できませんでした。');
      }
      if (!reported) {
        reported = true;
        checkpoint?.call(LibraryWritePoint.copying);
      }
    }
  } finally {
    input.close();
  }
}
