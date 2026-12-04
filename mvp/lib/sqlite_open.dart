import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

String _normalizeWindowsSegments(List<String> segments) {
  final out = <String>[];
  for (final raw in segments) {
    if (raw.isEmpty || raw == '.') continue;
    if (raw == '..') {
      if (out.isNotEmpty) out.removeLast();
      continue;
    }
    out.add(raw);
  }
  return out.join(r'\');
}

/// Converts a Windows file or directory path into a normalized extended-length
/// path (`\\?\C:\...` or `\\?\UNC\server\share\...`) without percent-encoding
/// Unicode host or directory names.
String windowsLongPath(String path) {
  if (!Platform.isWindows || path.isEmpty) return path;
  if (path.startsWith(r'\\?\')) return path;
  final slashNormalized = path.replaceAll('/', r'\');
  if (slashNormalized.startsWith(r'\\')) {
    final rest = slashNormalized.substring(2);
    final parts = rest.split(r'\').where((p) => p.isNotEmpty).toList();
    if (parts.length < 2) return slashNormalized;
    final server = parts[0];
    final share = parts[1];
    final tail = _normalizeWindowsSegments(parts.sublist(2));
    final prefix = r'\\?\UNC\' + '$server\\$share';
    return tail.isEmpty ? prefix : '$prefix\\$tail';
  }
  final abs = File(path).absolute.path.replaceAll('/', r'\');
  if (abs.startsWith(r'\\?\')) return abs;
  if (abs.startsWith(r'\\')) return windowsLongPath(abs);
  if (abs.length >= 2 && abs[1] == ':') {
    final drive = abs.substring(0, 2);
    final tail = _normalizeWindowsSegments(abs.substring(2).split(r'\'));
    return tail.isEmpty ? r'\\?\' + '$drive\\' : r'\\?\' + '$drive\\$tail';
  }
  return abs;
}

/// Returns a path safe for SQLite's Win32 file APIs even when the path (or its
/// `-journal` / `-wal` / `-shm` companion files) exceeds Windows `MAX_PATH`
/// (260 characters).
String sqlitePlatformPath(String path) {
  if (!Platform.isWindows || path.isEmpty || path == ':memory:') {
    return path;
  }
  return windowsLongPath(path);
}

/// Opens a SQLite database using [sqlitePlatformPath] on Windows so deeply
/// nested workspace or staging paths do not fail with `SQLITE_CANTOPEN` (14).
Database openSqliteDatabase(
  String path, {
  String? vfs,
  OpenMode mode = OpenMode.readWriteCreate,
  bool uri = false,
  bool mutex = true,
}) {
  if (uri && Platform.isWindows && path.startsWith('file:')) {
    final parsed = Uri.tryParse(path);
    if (parsed != null && parsed.query.isEmpty) {
      return sqlite3.open(
        sqlitePlatformPath(parsed.toFilePath(windows: true)),
        vfs: vfs,
        mode: mode,
        uri: false,
        mutex: mutex,
      );
    }
  }
  return sqlite3.open(
    uri ? path : sqlitePlatformPath(path),
    vfs: vfs,
    mode: mode,
    uri: uri,
    mutex: mutex,
  );
}
