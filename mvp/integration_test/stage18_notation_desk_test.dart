import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/stage18_notation_case.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('記法・変換・保存・再起動を実レンダラーで照合', (tester) async {
    final android = Platform.isAndroid;
    final base = android ? await getTemporaryDirectory() : Directory.systemTemp;
    final root = await base.createTemp('stage18-notation-desk-');
    try {
      await checkNotationDesk(tester, root, narrow: android, txt: android);
    } finally {
      await root.delete(recursive: true);
    }
  });
}
