import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/stage18_notation_case.dart';

void main() {
  for (final width in [1280.0, 390.0]) {
    testWidgets('記法の表示・コピーと変換・履歴保持 $width', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = Directory.systemTemp.createTempSync(
        'stage18-notation-desk-',
      );
      try {
        await checkNotationDesk(tester, root, narrow: width < 740);
      } finally {
        root.deleteSync(recursive: true);
      }
    });
  }
}
