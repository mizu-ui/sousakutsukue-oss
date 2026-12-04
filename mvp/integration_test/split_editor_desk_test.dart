import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/split_editor_case.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('実画面でタブと読み取り専用の参照を操作する', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final work = await base.createTemp('split-editor-ui-');
    try {
      await checkSplitEditor(tester, work, narrow: Platform.isAndroid);
    } finally {
      await work.delete(recursive: true);
    }
  });
}
