import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/android_saf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('jp.novelwork.mvp/saf_files');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late File staged;

  void mock(Future<bool> Function(MethodCall) respond) {
    messenger.setMockMethodCallHandler(channel, (call) {
      staged = File(call.arguments['path'] as String);
      return respond(call);
    });
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  const paths = MethodChannel('plugins.flutter.io/path_provider');
  late Directory temp;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('android-saf-test-');
    messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(paths, null);
    temp.deleteSync(recursive: true);
  });

  test('cancelled selection leaves the input consumer untouched', () async {
    mock((call) async {
      expect(call.method, 'receive');
      expect(staged.existsSync(), false);
      return false;
    });
    expect(
      await AndroidSaf.read((_) async => fail('cancelled consumer')),
      isNull,
    );
    expect(staged.parent.existsSync(), false);
  });

  test(
    'provider denial discards the stage and never opens a partial database',
    () async {
      mock((_) async {
        staged.writeAsStringSync('synthetic partial file');
        throw PlatformException(code: 'saf_denied');
      });
      await expectLater(
        AndroidSaf.read((_) async => fail('denied consumer')),
        throwsA(isA<FileSystemException>()),
      );
      expect(staged.parent.existsSync(), false);
    },
  );

  test('successful input reaches validation as a private file', () async {
    mock((call) async {
      expect(call.arguments['zip'], true);
      staged.writeAsBytesSync([4, 2]);
      return true;
    });
    final input = await AndroidSaf.read(
      (file) => file.readAsBytes(),
      zip: true,
    );
    expect(input, [4, 2]);
    expect(staged.parent.existsSync(), false);
  });

  test(
    'output is prepared before the picker and discarded when cancelled',
    () async {
      mock((call) async {
        expect(call.method, 'send');
        expect(call.arguments['name'], 'test.db');
        expect(staged.readAsStringSync(), 'synthetic');
        return false;
      });
      expect(
        await AndroidSaf.write('test.db', (file) async {
          await file.writeAsString('synthetic');
        }),
        false,
      );
      expect(staged.parent.existsSync(), false);
    },
  );
}
