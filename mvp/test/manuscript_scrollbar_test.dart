import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/manuscript_scrollbar_case.dart';

void main() {
  for (final (platform, brightness, ratio, scale) in [
    (TargetPlatform.windows, Brightness.light, 1.0, 1.0),
    (TargetPlatform.windows, Brightness.dark, 1.5, 1.6),
    (TargetPlatform.android, Brightness.light, 2.5, 1.3),
  ]) {
    testWidgets('本文とスクロールバーの領域を分離する $platform $ratio $scale', (tester) async {
      tester.view.devicePixelRatio = ratio;
      tester.view.physicalSize = Size(800 * ratio, 600 * ratio);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final root = Directory.systemTemp.createTempSync('editor-gutter-');
      try {
        await checkManuscriptScrollbar(
          tester,
          platform: platform,
          brightness: brightness,
          scale: scale,
          scratch: root,
        );
      } finally {
        root.deleteSync(recursive: true);
      }
    });
  }
}
