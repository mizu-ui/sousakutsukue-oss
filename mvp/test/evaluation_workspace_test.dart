import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/evaluation_workspace.dart';

void main() {
  late Directory base;
  late Directory ordinary;
  late File manuscript;

  setUp(() async {
    base = await Directory.systemTemp.createTemp('eval-');
    ordinary = await Directory.fromUri(base.uri.resolve('library/')).create();
    manuscript = File.fromUri(ordinary.uri.resolve('執筆.db'))
      ..writeAsBytesSync([6, 24, 37]);
  });

  tearDown(() => base.delete(recursive: true));

  test('評価版は通常版の保存先と別の固定領域へ起動して再起動できる', () async {
    for (var count = 0; count < 2; count++) {
      final workspace = await openEvaluationWorkspace(
        android: false,
        applicationId: null,
        resolveBase: () async => base,
      );
      try {
        expect(
          workspace.root.uri.pathSegments.where((p) => p.isNotEmpty).last,
          evaluationFolder,
        );
        expect((await workspace.scan()).projects, isEmpty);
      } finally {
        workspace.close();
      }
    }
    expect(await manuscript.readAsBytes(), [6, 24, 37]);
    expect(await ordinary.list().length, 1);
  });

  test('通常パッケージと取得不能なパッケージは保存先の照会前に拒否する', () async {
    for (final id in ['jp.novelwork.mvp', null]) {
      var requested = false;
      await expectLater(
        openEvaluationWorkspace(
          android: true,
          applicationId: id,
          resolveBase: () async {
            requested = true;
            return base;
          },
        ),
        throwsStateError,
      );
      expect(requested, isFalse);
    }
    expect(await base.list().length, 1);
    expect(await manuscript.readAsBytes(), [6, 24, 37]);
  });

  test('正しい評価パッケージだけがAndroid用の保存領域を作成できる', () async {
    final workspace = await openEvaluationWorkspace(
      android: true,
      applicationId: evaluationAndroidId,
      resolveBase: () async => base,
    );
    try {
      expect((await workspace.scan()).projects, isEmpty);
      expect(await manuscript.readAsBytes(), [6, 24, 37]);
    } finally {
      workspace.close();
    }
  });

  test('未識別の既存フォルダーを評価領域として採用しない', () async {
    final occupied = await Directory.fromUri(
      base.uri.resolve('$evaluationFolder/'),
    ).create();
    final existing = File.fromUri(occupied.uri.resolve('old.db'))
      ..writeAsStringSync('合成原稿');
    await expectLater(
      openEvaluationWorkspace(
        android: false,
        applicationId: null,
        resolveBase: () async => base,
      ),
      throwsStateError,
    );
    expect(await occupied.list().length, 1);
    expect(await existing.readAsString(), '合成原稿');
  });
}
