part of 'sqlite_audit.dart';

bool _hasZipExtension(File file) =>
    _entryName(file).toLowerCase().endsWith('.zip');

Future<void> writeWindowsProjectExchange(
  ExchangeZip archive,
  File destination, {
  Future<void> Function(ExchangeCheckpoint)? onCheckpoint,
}) => _exchangeOperation('exchange_output_failed', () async {
  if (!Platform.isWindows) _exchangeFail('unsupported_windows_transport');
  if (!_hasZipExtension(destination))
    _exchangeFail('invalid_exchange_extension');
  final parent = Directory(await destination.parent.resolveSymbolicLinks());
  final target = _batchFile(
    parent,
    Uri.encodeComponent(_entryName(destination)),
  );
  if (await _entryType(target) != FileSystemEntityType.notFound) {
    _exchangeFail('exchange_output_exists');
  }
  final pending = _batchFile(parent, '.exchange-${const Uuid().v4()}.part');
  await pending.create(exclusive: true);
  try {
    final handle = await pending.open(mode: FileMode.writeOnly);
    try {
      final midpoint = archive.bytes.length ~/ 2;
      await handle.writeFrom(archive.bytes, 0, midpoint);
      await handle.flush();
      await onCheckpoint?.call(ExchangeCheckpoint.externalWriting);
      await handle.writeFrom(archive.bytes, midpoint);
      await handle.flush();
    } finally {
      await handle.close();
    }
    if (await pending.length() != archive.bytes.length ||
        (await _fileHash(pending)).toString() != _hashBytes(archive.bytes)) {
      _exchangeFail('exchange_transfer_mismatch');
    }
    try {
      publishFileExclusive(pending, target);
    } on FileSystemException catch (error) {
      if (error.osError?.errorCode == 80 || error.osError?.errorCode == 183) {
        _exchangeFail('exchange_output_exists');
      }
      rethrow;
    }
  } finally {
    if (await pending.exists()) await pending.delete();
  }
});

Future<ExchangeReceipt> importWindowsProjectExchange(
  Directory root,
  File input, {
  Future<void> Function(ExchangeCheckpoint)? onCheckpoint,
}) => _exchangeOperation('exchange_input_failed', () async {
  if (!Platform.isWindows) _exchangeFail('unsupported_windows_transport');
  if (!_hasZipExtension(input)) _exchangeFail('invalid_exchange_extension');
  if (await _entryType(input) != FileSystemEntityType.file)
    _exchangeFail('invalid_exchange_file');
  return importProjectExchangeStream(
    root,
    input.openRead(),
    onCheckpoint: onCheckpoint,
  );
});

/// Contract for a freshly created SAF document or a provider test double.
abstract interface class ExchangeDocumentOutput {
  Future<void> write(Stream<List<int>> bytes);
  Stream<List<int>> readBack();
  Future<void> discard();
}

enum ExchangeTransferStatus { written, cancelled }

Future<ExchangeTransferStatus> writeProjectExchangeDocument(
  ExchangeZip archive,
  ExchangeDocumentOutput? output,
) => _exchangeOperation('exchange_document_write_failed', () async {
  if (output == null) return ExchangeTransferStatus.cancelled;
  const chunkSize = 64 * 1024;
  Stream<List<int>> chunks() async* {
    for (var start = 0; start < archive.bytes.length; start += chunkSize) {
      final end = start + chunkSize;
      yield Uint8List.sublistView(
        archive.bytes,
        start,
        end < archive.bytes.length ? end : archive.bytes.length,
      );
    }
  }

  try {
    await output.write(chunks());
    final written = await _readExchangeStream(
      output.readBack(),
      exchangeMaxBytes,
    );
    if (written.length != archive.bytes.length ||
        _hashBytes(written) != _hashBytes(archive.bytes)) {
      _exchangeFail('exchange_transfer_mismatch');
    }
    return ExchangeTransferStatus.written;
  } catch (_) {
    try {
      await output.discard();
    } catch (_) {
      _exchangeFail('exchange_document_partial_cleanup_failed');
    }
    rethrow;
  }
});
