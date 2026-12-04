import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import '../test/fixtures/stage19_desk_case.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final (name, scenario) in [
    ('文書内検索と参照へ移動', checkSearchDesk),
    ('複数タブの作業状態を再起動復元', checkWorkspaceDesk),
  ]) {
    testWidgets(name, (tester) async {
      final base = Platform.isAndroid
          ? await getTemporaryDirectory()
          : Directory.systemTemp;
      final root = await base.createTemp('stage19-desk-');
      try {
        await scenario(tester, root, narrow: Platform.isAndroid);
      } finally {
        await root.delete(recursive: true);
      }
    });
  }
}
