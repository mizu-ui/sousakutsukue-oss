import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

String _digest(List<int> bytes) => sha256.convert(bytes).toString();

class ZipMutation {
  ZipMutation(Uint8List source) : bytes = Uint8List.fromList(source) {
    var central = u32(bytes.length - 6);
    for (var i = 0; i < 4; i++) {
      final length = u16(central + 28);
      final name = ascii.decode(
        bytes.sublist(central + 46, central + 46 + length),
      );
      directories[name] = central;
      central += 46 + length;
    }
  }

  final Uint8List bytes;
  final directories = <String, int>{};
  ByteData get view => ByteData.sublistView(bytes);
  int u16(int offset) => view.getUint16(offset, Endian.little);
  int u32(int offset) => view.getUint32(offset, Endian.little);
  void setCentral(String name, int offset, int value) =>
      view.setUint32(directories[name]! + offset, value, Endian.little);
  void setCentral16(String name, int offset, int value) =>
      view.setUint16(directories[name]! + offset, value, Endian.little);

  int local(String name) => u32(directories[name]! + 42);
  int start(String name) => local(name) + 30 + name.length;
  Uint8List data(String name) =>
      bytes.sublist(start(name), start(name) + u32(local(name) + 18));

  void rename(String name, String replacement) {
    expect(name.length, replacement.length);
    bytes.setRange(
      local(name) + 30,
      local(name) + 30 + name.length,
      ascii.encode(replacement),
    );
    final central = directories[name]! + 46;
    bytes.setRange(central, central + name.length, ascii.encode(replacement));
  }

  void corrupt(String name) => bytes[start(name)] ^= 1;

  void replace(String name, List<int> changed) {
    expect(changed.length, data(name).length);
    bytes.setRange(start(name), start(name) + changed.length, changed);
    var crc = 0xffffffff;
    for (final byte in changed) {
      crc ^= byte;
      for (var bit = 0; bit < 8; bit++) {
        crc = (crc >>> 1) ^ (crc.isOdd ? 0xedb88320 : 0);
      }
    }
    final result = crc ^ 0xffffffff;
    view.setUint32(local(name) + 14, result, Endian.little);
    setCentral(name, 16, result);
  }

  void editManifest(void Function(Map<String, dynamic>) edit) {
    final document =
        jsonDecode(utf8.decode(data('manifest.json'))) as Map<String, dynamic>;
    edit(document);
    replace('manifest.json', utf8.encode(jsonEncode(document)));
  }

  void replaceJsonPayload(String name, String oldValue, String newValue) {
    final text = utf8.decode(data(name));
    expect(text, contains(oldValue));
    final changed = utf8.encode(text.replaceAll(oldValue, newValue));
    replace(name, changed);
    editManifest(
      (manifest) => manifest['files'][name]['sha256'] = _digest(changed),
    );
  }

  void corruptSqlite(void Function(Uint8List) edit) {
    final database = data('project.sqlite');
    edit(database);
    replace('project.sqlite', database);
    final brokenHash = _digest(database);
    editManifest((manifest) {
      manifest['origin']['originalDatabaseSha256'] = brokenHash;
      manifest['generations'][0]['databaseSha256'] = brokenHash;
      manifest['generations'][0]['previousSha256'] = _digest(
        utf8.encode(jsonEncode(manifest['origin'])),
      );
      manifest['files']['project.sqlite']['sha256'] = brokenHash;
    });
  }
}
