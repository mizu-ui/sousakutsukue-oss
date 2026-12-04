part of 'sqlite_audit.dart';

const _exchangeNames = {
  'manifest.json',
  'project.sqlite',
  'provenance.json',
  'references.json',
};
const exchangeMaxBytes = 64 * 1024 * 1024;
const _metadataMax = 4 * 1024 * 1024;

final _crcTable = List.generate(256, (index) {
  var value = index;
  for (var bit = 0; bit < 8; bit++) {
    value = (value >>> 1) ^ (value.isOdd ? 0xedb88320 : 0);
  }
  return value;
});

int _crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc = (crc >>> 8) ^ _crcTable[(crc ^ byte) & 255];
  }
  return crc ^ 0xffffffff;
}

Never _exchangeFail(String code) => throw ExchangeException(code);

/// ZIP32 v1 accepts exactly the listed ASCII files, uncompressed, with
/// matching local/central records and no extra fields or trailing bytes.
Map<String, Uint8List> _decodeExchangeZip(Uint8List bytes) {
  if (bytes.length < 22 || bytes.length > exchangeMaxBytes) {
    _exchangeFail('invalid_zip_size');
  }
  final view = ByteData.sublistView(bytes);
  int u16(int offset) => view.getUint16(offset, Endian.little);
  int u32(int offset) => view.getUint32(offset, Endian.little);
  final end = bytes.length - 22;
  if (u32(end) != 0x06054b50 ||
      u32(end + 4) != 0 ||
      u16(end + 20) != 0 ||
      u16(end + 8) != _exchangeNames.length ||
      u16(end + 10) != _exchangeNames.length) {
    _exchangeFail('invalid_zip_directory');
  }

  var central = u32(end + 16);
  final centralStart = central;
  if (central > end || central + u32(end + 12) != end) {
    _exchangeFail('invalid_zip_directory');
  }
  var local = 0;
  final result = <String, Uint8List>{};
  final folded = <String>{};
  for (var index = 0; index < _exchangeNames.length; index++) {
    if (central + 46 > end || u32(central) != 0x02014b50) {
      _exchangeFail('invalid_zip_directory');
    }
    final flags = u16(central + 8);
    final method = u16(central + 10);
    final size = u32(central + 24);
    final crc = u32(central + 16);
    final nameSize = u16(central + 28);
    final attrs = u32(central + 38);
    final unixType = (attrs >>> 28) & 15;
    final next = central + 46 + nameSize;
    if (next > end ||
        nameSize == 0 ||
        u16(central + 30) != 0 ||
        u16(central + 32) != 0 ||
        u16(central + 34) != 0 ||
        flags != 0) {
      _exchangeFail('unsupported_zip_feature');
    }
    if ((unixType != 0 && unixType != 8) || attrs & 0x410 != 0) {
      _exchangeFail('unsafe_zip_entry');
    }
    if (method != 0 || size != u32(central + 20)) {
      _exchangeFail('unsupported_zip_compression');
    }
    if (size == 0 || size > exchangeMaxBytes) {
      _exchangeFail('zip_entry_size_exceeded');
    }
    final name = String.fromCharCodes(bytes.sublist(central + 46, next));
    if (!RegExp(r'^[a-zA-Z0-9.]+$').hasMatch(name) || name.contains('..')) {
      _exchangeFail('unsafe_zip_path');
    }
    if (!folded.add(name.toLowerCase())) _exchangeFail('duplicate_zip_entry');
    if (name != 'project.sqlite' && size > _metadataMax) {
      _exchangeFail('zip_entry_size_exceeded');
    }
    final dataStart = local + 30 + nameSize;
    if (dataStart + size > centralStart ||
        u32(central + 42) != local ||
        u32(local) != 0x04034b50 ||
        u16(local + 6) != flags ||
        u16(local + 8) != method ||
        u32(local + 14) != crc ||
        u32(local + 18) != size ||
        u32(local + 22) != size ||
        u16(local + 26) != nameSize ||
        u16(local + 28) != 0 ||
        String.fromCharCodes(bytes.sublist(local + 30, dataStart)) != name) {
      _exchangeFail('zip_local_header_mismatch');
    }
    final data = Uint8List.sublistView(bytes, dataStart, dataStart + size);
    if (_crc32(data) != crc) _exchangeFail('zip_crc_mismatch');
    result[name] = data;
    local = dataStart + size;
    central = next;
  }
  if (local != centralStart ||
      central != end ||
      !_sameMembers(result.keys.toSet(), _exchangeNames)) {
    _exchangeFail('invalid_zip_membership');
  }
  return result;
}

Uint8List _encodeExchangeZip(Map<String, Uint8List> entries) {
  final chunks = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  for (final MapEntry(key: name, value: payload) in entries.entries) {
    final offset = chunks.length;
    final length = payload.length;
    final checksum = _crc32(payload);
    final path = ascii.encode(name);
    final local = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(12, 33, Endian.little)
      ..setUint32(14, checksum, Endian.little)
      ..setUint32(18, length, Endian.little)
      ..setUint32(22, length, Endian.little)
      ..setUint16(26, path.length, Endian.little);
    chunks
      ..add(local.buffer.asUint8List())
      ..add(path)
      ..add(payload);
    final record = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, 0x0314, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(14, 33, Endian.little)
      ..setUint32(16, checksum, Endian.little)
      ..setUint32(20, length, Endian.little)
      ..setUint32(24, length, Endian.little)
      ..setUint16(28, path.length, Endian.little)
      ..setUint32(38, 0x81a40000, Endian.little)
      ..setUint32(42, offset, Endian.little);
    central
      ..add(record.buffer.asUint8List())
      ..add(path);
  }
  final end = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(8, entries.length, Endian.little)
    ..setUint16(10, entries.length, Endian.little)
    ..setUint32(12, central.length, Endian.little)
    ..setUint32(16, chunks.length, Endian.little);
  if (chunks.length + central.length + end.lengthInBytes > exchangeMaxBytes) {
    _exchangeFail('invalid_zip_size');
  }
  chunks
    ..add(central.takeBytes())
    ..add(end.buffer.asUint8List());
  return chunks.takeBytes();
}
