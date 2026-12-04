import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> showEditorKeyboard(WidgetTester tester, Finder field) async {
  tester.state<EditableTextState>(field).requestKeyboard();
  await tester.pump();
}

Future<void> enterEditorText(
  WidgetTester tester,
  Finder field,
  String text,
) async {
  await showEditorKeyboard(tester, field);
  tester.testTextInput.enterText(text);
  await tester.pump();
}
