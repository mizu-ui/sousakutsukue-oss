import 'dart:convert';
import 'dart:io';

import 'package:characters/characters.dart';
import 'package:crypto/crypto.dart';

typedef WorkspaceTab = ({String id, int? cursor, double scroll});

class WorkspaceState {
  const WorkspaceState({
    required this.editors,
    required this.references,
    required this.activeEditor,
    required this.activeReference,
    required this.referenceVisible,
    required this.split,
    required this.expanded,
    required this.showTree,
  });

  final List<WorkspaceTab> editors;
  final List<WorkspaceTab> references;
  final String? activeEditor;
  final String? activeReference;
  final bool referenceVisible;
  final double split;
  final Set<String> expanded;
  final bool showTree;

  String encode() => jsonEncode({
    'version': 1,
    'editors': [for (final tab in editors) _encodeTab(tab)],
    'references': [for (final tab in references) _encodeTab(tab)],
    'activeEditor': activeEditor,
    'activeReference': activeReference,
    'referenceVisible': referenceVisible,
    'split': split,
    'expanded': expanded.toList(),
    'showTree': showTree,
  });

  static Map<String, Object?> _encodeTab(WorkspaceTab tab) => {
    'id': tab.id,
    'cursor': tab.cursor,
    'scroll': tab.scroll,
  };

  static WorkspaceState? decode(String source) {
    final value = jsonDecode(source);
    if (value is! Map<String, dynamic> || value['version'] != 1) return null;
    Iterable<dynamic> items(String key) =>
        value[key] is List ? (value[key] as List).take(1024) : const [];
    List<WorkspaceTab> tabs(String key) {
      final seen = <String>{};
      return [
        for (final item in items(key))
          if (item case {'id': final String id}
              when _id(id) != null && seen.add(id))
            (
              id: id,
              cursor: item['cursor'] is int && (item['cursor'] as int) >= 0
                  ? item['cursor'] as int
                  : null,
              scroll: _number(item['scroll'], 0).clamp(0.0, 1000000000.0),
            ),
      ];
    }

    return WorkspaceState(
      editors: tabs('editors'),
      references: tabs('references'),
      activeEditor: _id(value['activeEditor']),
      activeReference: _id(value['activeReference']),
      referenceVisible: value['referenceVisible'] == true,
      split: _number(value['split'], .57).clamp(0.0, 1.0),
      expanded: {
        for (final value in items('expanded'))
          if (_id(value) case final id?) id,
      },
      showTree: value['showTree'] == true,
    );
  }

  static String? _id(Object? value) =>
      value is String && value.isNotEmpty && value.length <= 128 ? value : null;

  static double _number(Object? value, double fallback) =>
      value is num && value.isFinite ? value.toDouble() : fallback;
}

/// A sidecar per library/project and work. The manuscript database is never written here.
class WorkspacePreferences {
  WorkspacePreferences(
    Directory directory,
    String library,
    String work, {
    String prefix = 'desk',
  }) : file = File.fromUri(
         directory.absolute.uri.resolve(
           '$prefix-${sha256.convert(utf8.encode(jsonEncode([library, work])))}.json',
         ),
       );

  final File file;
  static const _maxBytes = 256 * 1024;

  String? readRaw() {
    try {
      if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
              FileSystemEntityType.file ||
          file.lengthSync() > _maxBytes)
        return null;
      return file.readAsStringSync();
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  WorkspaceState? read() {
    final raw = readRaw();
    if (raw == null) return null;
    try {
      return WorkspaceState.decode(raw);
    } on FormatException {
      return null;
    }
  }

  void write(String encoded) {
    final type = FileSystemEntity.typeSync(file.path, followLinks: false);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound) {
      throw FileSystemException('作業状態の保存先を開けません。', file.path);
    }
    final bytes = utf8.encode(encoded);
    if (bytes.length > _maxBytes) throw const FormatException('作業状態が大きすぎます。');
    final temporary = file.parent.createTempSync('.desk-');
    final staged = File.fromUri(temporary.uri.resolve('state'));
    try {
      staged.writeAsBytesSync(bytes, flush: true);
      staged.renameSync(file.path);
    } finally {
      try {
        if (staged.existsSync()) staged.deleteSync();
        temporary.deleteSync();
      } on FileSystemException {
        // Interrupted cleanup cannot invalidate the published state.
      }
    }
  }
}

/// Use the nearest grapheme boundary at or before the clamped UTF-16 offset.
int workspaceCaret(String body, int offset) {
  final target = offset.clamp(0, body.length);
  if (target == 0 || target == body.length) return target;
  var boundary = 0;
  for (final cluster in body.characters) {
    final end = boundary + cluster.length;
    if (end > target) break;
    boundary = end;
  }
  return boundary;
}
