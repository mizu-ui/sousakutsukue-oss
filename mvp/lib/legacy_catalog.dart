part of 'library.dart';

const _catalogName = 'catalog.sqlite';
const _recoveredCatalogName = 'catalog.recovered.sqlite';
const _activeSchema =
    'CREATE TABLE active(slot INTEGER PRIMARY KEY CHECK(slot=1), name TEXT NOT NULL)';

/// A confirmed invalid catalog. A sharing or permission failure is separate.
class LibraryCatalogFailure extends LibraryStartupFailure {
  LibraryCatalogFailure(Directory directory, String name)
    : super(directory, name, const FormatException('台帳の構造または整合性を確認できません。'));
}

File _catalogMember(Directory root, String name) =>
    File.fromUri(root.uri.resolve(name));

FileSystemEntityType _catalogType(File file) =>
    FileSystemEntity.typeSync(file.path, followLinks: false);

File _selectedCatalog(Directory root) {
  final recovered = _catalogMember(root, _recoveredCatalogName);
  return _catalogType(recovered) == FileSystemEntityType.notFound
      ? _catalogMember(root, _catalogName)
      : recovered;
}

void _validateCatalog(File file) {
  final label = file.uri.pathSegments.last;
  try {
    final reader = openSqliteDatabase(file.path, mode: OpenMode.readOnly);
    try {
      reader.execute('PRAGMA trusted_schema=OFF; PRAGMA query_only=ON; BEGIN');
      final schema = reader.select(
        'SELECT sql FROM sqlite_schema WHERE sql IS NOT NULL ORDER BY name',
      );
      final contents = reader.select('PRAGMA quick_check');
      if (schema.length != 1 ||
          schema.single['sql'] != _activeSchema ||
          contents.length != 1 ||
          contents.single.values.single != 'ok') {
        throw LibraryCatalogFailure(file.parent, label);
      }
      final rows = reader.select('SELECT slot,name FROM active');
      if (rows.length > 1 ||
          rows.any((row) => row['slot'] != 1 || row['name'] is! String)) {
        throw LibraryCatalogFailure(file.parent, label);
      }
    } finally {
      reader.close();
    }
  } on SqliteException catch (error) {
    // SQLITE_CORRUPT / SQLITE_NOTADB, including their extended result codes.
    if (const {11, 26}.contains(error.extendedResultCode & 0xff)) {
      throw LibraryCatalogFailure(file.parent, label);
    }
    rethrow;
  }
}

Database _openCatalog(Directory root) {
  final file = _selectedCatalog(root);
  final label = file.uri.pathSegments.last;
  try {
    if (_catalogType(file) == FileSystemEntityType.notFound) {
      try {
        _publishCatalog(root, file);
      } on FileSystemException {
        if (_catalogType(file) != FileSystemEntityType.file) rethrow;
        // A concurrent bootstrap may have published the first catalog.
      }
    }
    if (_catalogType(file) != FileSystemEntityType.file) {
      throw const FormatException('台帳が通常のファイルではありません。');
    }
    _validateCatalog(file);
    final db = openSqliteDatabase(file.path, mode: OpenMode.readWrite);
    try {
      db.execute(
        'PRAGMA trusted_schema=OFF; PRAGMA busy_timeout=4000; PRAGMA synchronous=FULL',
      );
      return db;
    } catch (_) {
      db.close();
      rethrow;
    }
  } on LibraryCatalogFailure {
    rethrow;
  } catch (error) {
    throw LibraryStartupFailure(root, label, error);
  }
}

Future<Library> _rebuildLegacyCatalog(
  Directory root,
  String name,
  void Function(LibraryWritePoint)? checkpoint,
) async {
  final original = _catalogMember(root, _catalogName);
  final destination = _catalogMember(root, _recoveredCatalogName);
  if (['', '-wal', '-journal', '-shm'].any(
    (extension) =>
        _catalogType(File('${destination.path}$extension')) !=
        FileSystemEntityType.notFound,
  )) {
    throw StateError('復旧台帳またはその作業ファイルが既にあるため確定できません。');
  }
  if (_catalogType(original) != FileSystemEntityType.file) {
    throw StateError('確認できる破損台帳がありません。');
  }
  try {
    _validateCatalog(original);
    throw StateError('既存の台帳を開けるため、選択先を復旧台帳で置き換えません。');
  } on LibraryCatalogFailure {
    // Retain the confirmed damaged bytes under their original name.
  }

  final target = Library._(root, null, checkpoint);
  target.validateName(name);
  final candidates = Library.namesIn(root);
  if (!candidates.contains(name) ||
      candidates
              .where(
                (candidate) => candidate.toLowerCase() == name.toLowerCase(),
              )
              .length !=
          1) {
    throw const FormatException('指定したDBが存在しないか、名前が衝突しています。');
  }
  final selected = await target._workingName(name);
  _publishCatalog(
    root,
    destination,
    selected: selected,
    checkpoint: checkpoint,
  );
  return Library.start(root);
}

void _publishCatalog(
  Directory root,
  File destination, {
  String? selected,
  void Function(LibraryWritePoint)? checkpoint,
}) {
  for (final suffix in ['-wal', '-journal', '-shm']) {
    if (_catalogType(File('${destination.path}$suffix')) !=
        FileSystemEntityType.notFound) {
      throw const FileSystemException('台帳の同名の作業ファイルがあるため確定できません。');
    }
  }
  final stage = root.createTempSync('.legacy-catalog-stage-');
  try {
    final file = _catalogMember(stage, _catalogName);
    final db = openSqliteDatabase(file.path);
    try {
      db.execute('PRAGMA synchronous=FULL');
      atomic(db, () {
        db.execute(_activeSchema);
        if (selected != null)
          db.execute('INSERT INTO active VALUES(1, ?)', [selected]);
      });
    } finally {
      db.close();
    }
    _validateCatalog(file);
    checkpoint?.call(LibraryWritePoint.beforeCatalogPublish);
    publishFileExclusive(file, destination);
    checkpoint?.call(LibraryWritePoint.afterCatalogPublish);
  } finally {
    try {
      stage.deleteSync(recursive: true);
    } on FileSystemException {
      // Internal staging directories are not catalog candidates.
    }
  }
}
