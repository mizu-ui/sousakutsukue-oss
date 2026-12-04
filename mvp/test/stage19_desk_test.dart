import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/stage19_desk_case.dart';

Future<void> _search(
  WidgetTester tester,
  Directory root, {
  required bool narrow,
}) => checkSearchDesk(tester, root, narrow: narrow, simulateKeyboard: narrow);

void main() {
  for (final width in [1280.0, 390.0]) {
    for (final (name, scenario) in [
      ('文書内検索と参照へ移動', _search),
      ('作業状態の復元と破損状態からの起動', checkWorkspaceDesk),
    ]) {
      testWidgets('$name $width', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        final root = Directory.systemTemp.createTempSync('stage19-desk-');
        try {
          await scenario(tester, root, narrow: width < 740);
        } finally {
          root.deleteSync(recursive: true);
        }
      });
    }
  }
}
