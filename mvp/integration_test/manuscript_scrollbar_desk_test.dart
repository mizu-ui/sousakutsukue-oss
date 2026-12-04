import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/manuscript_scrollbar_case.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('実レンダラーで本文右端と縦スクロールバーを操作', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final scratch = await base.createTemp('editor-gutter-');
    try {
      await checkManuscriptScrollbar(
        tester,
        platform: Platform.isAndroid
            ? TargetPlatform.android
            : TargetPlatform.windows,
        brightness: Brightness.dark,
        scale: 1.35,
        scratch: scratch,
      );
    } finally {
      await scratch.delete(recursive: true);
    }
  });
}
