import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/sqlite_open.dart';

import '../tool/project_ui.dart';
import '../tool/project_ui_workspace.dart';
import '../tool/src/sqlite_audit.dart';
import 'fixtures/direct_legacy_fixture.dart';
import 'fixtures/project_exchange_fixture.dart';
import 'fixtures/sqlite_audit_fixture.dart';

class _SingleFilePicker implements WorkspaceFiles {
  _SingleFilePicker(this.file);
  final File file;

  @override
  Future<T?> read<T>(
    Future<T> Function(File) consume, {
    bool zip = false,
  }) => consume(file);

  @override
  Future<bool> write(
    String filename,
    Future<EditorProjectExchange> Function() build,
  ) async => false;
}

Directory _deepWorkspaceRoot(Directory base, String tag, {int targetRootLen = 126}) {
  // Construct a workspace root >= 126 chars so migration staging paths
  // (<root>/.m-<16>/data/.staging/<36>/.project-migration-<8>/<36>/project.sqlite)
  // exceed both Windows directory (248) and MAX_PATH (260) limits.
  final suffix =
      '${Platform.pathSeparator}localappdata${Platform.pathSeparator}Novelwork-Eval013';
  final needed =
      targetRootLen - base.path.length - suffix.length - tag.length - 1;
  final pad = needed > 0 ? 'p' * needed : '';
  return Directory('${base.path}${Platform.pathSeparator}$tag$pad$suffix');
}

void main() {
  test(
    'sqlitePlatformPath and openSqliteDatabase handle Windows local, Unicode UNC, and long file URIs',
    () {
      expect(sqlitePlatformPath(''), '');
      expect(sqlitePlatformPath(':memory:'), ':memory:');
      if (!Platform.isWindows) return;

      expect(
        sqlitePlatformPath(r'C:\Users\test\dir\..\project.sqlite'),
        r'\\?\C:\Users\test\project.sqlite',
      );
      expect(
        sqlitePlatformPath(r'\\?\C:\Users\test\project.sqlite'),
        r'\\?\C:\Users\test\project.sqlite',
      );
      expect(
        sqlitePlatformPath(r'\\server\share\dir\project.sqlite'),
        r'\\?\UNC\server\share\dir\project.sqlite',
      );
      expect(
        sqlitePlatformPath(r'\\日本語\共有\a'),
        r'\\?\UNC\日本語\共有\a',
      );

      final temp = Directory.systemTemp.createTempSync('win-uri-long-');
      try {
        final pad = 'u' * (276 - temp.path.length - 16);
        final dir = Directory('${temp.path}\\$pad')..createSync(recursive: true);
        final dbFile = File('${dir.path}\\project.sqlite');
        expect(dbFile.path.length, greaterThanOrEqualTo(268));
        final fileUri = Uri.file(dbFile.path, windows: true).toString();
        final db = openSqliteDatabase(fileUri, uri: true);
        try {
          db.execute('CREATE TABLE t(v TEXT); INSERT INTO t VALUES (\'ok\');');
          expect(db.select('SELECT v FROM t').single['v'], 'ok');
        } finally {
          db.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  test(
    'both legacy .db and .bak fixtures migrate, register, save, and reopen across workspace restart at 126-char root',
    () async {
      final temp = Directory.systemTemp.createTempSync('win-long-mig-');
      try {
        final seedDir = Directory('${temp.path}${Platform.pathSeparator}seed')
          ..createSync();
        final sampleDb = syntheticDatabase(seedDir, 'sample.db');
        changeDatabase(sampleDb, useEditorDates);
        final sampleBak = createDirectLegacyFixture(
          File('${seedDir.path}${Platform.pathSeparator}legacy.bak'),
        );

        final root = _deepWorkspaceRoot(temp, 'g02-126-', targetRootLen: 126);
        expect(root.path.length, greaterThanOrEqualTo(126));

        String? openedProjectId;
        String? editedDocId;
        const savedMarker = 'G02実機長パス回帰テスト保存本文\n改行確認。';

        // 1. Migrate both .db (3 works) and .bak (2 works) under the 126-char root.
        final workspace = ProjectUiWorkspace.open(root);
        try {
          final previewDb = await workspace.preview(sampleDb);
          expect(previewDb.direct, isNull);
          expect(previewDb.plan.passed, isTrue);
          await workspace.migrate(previewDb);

          final previewBak = await workspace.preview(sampleBak);
          expect(previewBak.direct, isNotNull);
          await workspace.migrate(previewBak);

          final catalog = await workspace.scan();
          expect(catalog.projects.length, 5);
          expect(catalog.pending, 0);
          expect(catalog.rejected, isEmpty);

          for (final id in catalog.projects.keys) {
            final lib = await workspace.openProject(id);
            try {
              final docNodes = lib.store
                  .works()
                  .expand((w) => lib.store.nodes(w['id'] as String))
                  .where((n) => n['kind'] == 'document')
                  .toList();
              if (docNodes.isNotEmpty) {
                openedProjectId = id;
                final docId = docNodes.first['id'] as String;
                final current = lib.store.document(docId);
                editedDocId = docId;
                lib.store.save(
                  'g02-long-path-draft',
                  docId,
                  current['rev'] as int,
                  savedMarker,
                );
                break;
              }
            } finally {
              lib.close();
            }
          }
          expect(openedProjectId, isNotNull);
          expect(editedDocId, isNotNull);
        } finally {
          workspace.close();
        }

        // 2. Simulate full app restart with a brand-new ProjectUiWorkspace instance.
        final restarted = ProjectUiWorkspace.open(root);
        try {
          final catalog = await restarted.scan();
          expect(catalog.projects.length, 5);
          expect(catalog.pending, 0);
          expect(catalog.rejected, isEmpty);

          final reopened = await restarted.openProject(openedProjectId!);
          try {
            expect(reopened.store.document(editedDocId!)['body'], savedMarker);
          } finally {
            reopened.close();
          }
        } finally {
          restarted.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  test(
    'retry recovers cleanly from pending .m-* state at 126-char root',
    () async {
      final temp = Directory.systemTemp.createTempSync('win-long-retry-');
      try {
        final seedDir = Directory('${temp.path}${Platform.pathSeparator}seed')
          ..createSync();
        final sample = syntheticDatabase(seedDir, 'sample.db');
        changeDatabase(sample, useEditorDates);

        final root = _deepWorkspaceRoot(temp, 'g02-retry-', targetRootLen: 126);
        expect(root.path.length, greaterThanOrEqualTo(126));

        final workspace = ProjectUiWorkspace.open(root);
        try {
          final firstPreview = await workspace.preview(sample);
          await expectLater(
            workspace.migrate(
              firstPreview,
              publicationCheckpoint: (point) async {
                if (point == PublicationCheckpoint.beforeStage) {
                  throw const FileSystemException('simulated stage failure');
                }
              },
            ),
            throwsA(isA<FormatException>()),
          );

          final afterFailure = await workspace.scan();
          expect(afterFailure.projects, isEmpty);
          expect(afterFailure.pending, 1);

          final retryPreview = await workspace.preview(sample);
          await workspace.migrate(retryPreview);

          final recovered = await workspace.scan();
          expect(recovered.projects.length, 3);
          expect(recovered.pending, 0);
          expect(recovered.rejected, isEmpty);
        } finally {
          workspace.close();
        }
      } finally {
        Directory(windowsLongPath(temp.path)).deleteSync(recursive: true);
      }
    },
  );

  testWidgets(
    'ProjectValidationApp displays styled error card when legacy input fails',
    (tester) async {
      final temp = Directory.systemTemp.createTempSync('win-ui-err-');
      final badFile = File('${temp.path}${Platform.pathSeparator}not_sqlite.db')
        ..writeAsStringSync('not a sqlite database');
      final workspace = ProjectUiWorkspace.open(
        Directory('${temp.path}${Platform.pathSeparator}ws'),
      );
      try {
        await tester.pumpWidget(
          ProjectValidationApp(workspace, _SingleFilePicker(badFile)),
        );
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
          if (find.byKey(const ValueKey('workspace-busy')).evaluate().isEmpty) {
            break;
          }
        }

        await tester.tap(find.text('旧SQLiteから移行'));
        await tester.pump();
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
          if (find.byKey(const ValueKey('workspace-busy')).evaluate().isEmpty) {
            break;
          }
        }

        expect(
          find.byKey(const ValueKey('workspace-notice-error')),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.error_outline), findsOneWidget);
      } finally {
        workspace.close();
        temp.deleteSync(recursive: true);
      }
    },
  );
}
