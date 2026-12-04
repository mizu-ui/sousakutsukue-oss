import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// Existing widget tests were authored against a Japanese OS locale.
/// Multi-language tests in `i18n_test.dart` explicitly override
/// `platformDispatcher.localesTestValue` per test case.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
      const [Locale('ja', 'JP')];
  await testMain();
}
