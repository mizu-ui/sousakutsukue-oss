import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/stage17_case.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('実レンダラーで行番号・置換・履歴と再オープンを確認', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final root = await base.createTemp('stage17-desk-');
    try {
      await checkLineNumbersAndReplacement(
        tester,
        root,
        narrow: Platform.isAndroid,
      );
    } finally {
      await root.delete(recursive: true);
    }
  });
}
