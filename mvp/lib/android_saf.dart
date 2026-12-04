import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Transfers one document between the system picker and a private scratch file.
abstract final class AndroidSaf {
  static const _channel = MethodChannel('jp.novelwork.mvp/saf_files');

  static Future<T?> read<T>(
    Future<T> Function(File file) consume, {
    bool zip = false,
  }) => _staged((file) async {
    final selected = await _transfer('receive', file, zip: zip);
    return selected ? await consume(file) : null;
  });

  static Future<bool> write(
    String name,
    Future<void> Function(File file) prepare, {
    bool zip = false,
  }) => _staged((file) async {
    await prepare(file);
    return _transfer('send', file, zip: zip, name: name);
  });

  static Future<T> _staged<T>(Future<T> Function(File file) action) async {
    final cache = await getTemporaryDirectory();
    final stage = await cache.createTemp('saf-');
    try {
      return await action(File.fromUri(stage.uri.resolve('document')));
    } finally {
      await stage.delete(recursive: true);
    }
  }

  static Future<bool> _transfer(
    String action,
    File file, {
    required bool zip,
    String? name,
  }) async {
    try {
      return (await _channel.invokeMethod<bool>(action, {
        'path': file.path,
        'zip': zip,
        if (name != null) 'name': name,
      }))!;
    } on PlatformException catch (error) {
      throw FileSystemException(switch (error.code) {
        'saf_denied' when error.details == true =>
          '保存先にアクセスできず、外部のファイルも削除できませんでした。',
        'saf_denied' => '選択したファイルにアクセスできません。選び直してください。',
        'saf_size' => 'ZIPが64 MiBの上限を超えています。',
        'saf_collision' => '保存先が既存ファイルを返したため、変更せずに中止しました。',
        'saf_busy' => '別のファイル操作が進行中です。',
        _ when error.details == true => '転送に失敗し、外部保存先の部分ファイルを削除できませんでした。',
        _ => '選択したファイルを転送できませんでした。',
      });
    }
  }
}
