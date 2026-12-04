import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/stage20_desk_case.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('しおり・タイトル移動と編集位置履歴を実レンダラーで照合', (tester) async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    final root = await base.createTemp('stage20-desk-');
    try {
      await checkWritingNavigation(tester, root, narrow: Platform.isAndroid);
    } finally {
      await root.delete(recursive: true);
    }
  });
}
