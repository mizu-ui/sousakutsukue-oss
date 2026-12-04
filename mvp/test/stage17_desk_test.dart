import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/stage17_case.dart';

void main() {
  for (final width in [1280.0, 390.0]) {
    testWidgets('行番号と一括置換の操作 幅$width', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = Directory.systemTemp.createTempSync('stage17-desk-');
      try {
        await checkLineNumbersAndReplacement(
          tester,
          root,
          narrow: width < 740,
          resize: true,
        );
      } finally {
        root.deleteSync(recursive: true);
      }
    });
  }
}
