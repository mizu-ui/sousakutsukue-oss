import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Publishes a completed file from the same filesystem without replacing a
/// competing destination. Android API 24–29 uses the private-directory lock.
void publishFileExclusive(File from, File to) {
  if (Platform.isWindows) {
    final library = DynamicLibrary.open('kernel32.dll');
    final move = library
        .lookupFunction<
          Int32 Function(Pointer<Utf16>, Pointer<Utf16>, Uint32),
          int Function(Pointer<Utf16>, Pointer<Utf16>, int)
        >('MoveFileExW');
    final lastError = library.lookupFunction<Uint32 Function(), int Function()>(
      'GetLastError',
    );
    final source = _windowsNamespace(from.absolute.path).toNativeUtf16();
    final target = _windowsNamespace(to.absolute.path).toNativeUtf16();
    try {
      // MOVEFILE_WRITE_THROUGH, without REPLACE_EXISTING or COPY_ALLOWED.
      if (move(source, target, 8) != 0) return;
      final code = lastError();
      throw FileSystemException(
        'MoveFileExW',
        to.path,
        OSError('move failed', code),
      );
    } finally {
      malloc.free(source);
      malloc.free(target);
    }
  }

  if (Platform.isAndroid) {
    _publishAndroidFile(from, to);
    return;
  }

  final library = DynamicLibrary.process();
  final link = library
      .lookupFunction<
        Int32 Function(Pointer<Utf8>, Pointer<Utf8>),
        int Function(Pointer<Utf8>, Pointer<Utf8>)
      >('link');
  final source = from.absolute.path.toNativeUtf8();
  final target = to.absolute.path.toNativeUtf8();
  try {
    if (link(source, target) != 0) {
      throw FileSystemException('書き込み済みファイルを確定できませんでした。', to.path);
    }
  } finally {
    malloc.free(source);
    malloc.free(target);
  }
}

void _publishAndroidFile(File from, File to) {
  final libc = DynamicLibrary.open('libc.so');
  // Bionic exposes renameat2 from API 30. The older path is used only for
  // app-private library directories, whose writers share the directory lock.
  if (!libc.providesSymbol('renameat2')) {
    _publishLockedAndroidFile(libc, from, to);
    return;
  }
  final move = libc
      .lookupFunction<
        Int32 Function(Int32, Pointer<Utf8>, Int32, Pointer<Utf8>, Uint32),
        int Function(int, Pointer<Utf8>, int, Pointer<Utf8>, int)
      >('renameat2');
  final source = from.absolute.path.toNativeUtf8();
  final target = to.absolute.path.toNativeUtf8();
  try {
    const currentDirectory = -100; // AT_FDCWD
    const noReplace = 1; // RENAME_NOREPLACE
    if (move(currentDirectory, source, currentDirectory, target, noReplace) !=
        0) {
      _androidPublishError(libc, to);
    }
  } finally {
    malloc.free(source);
    malloc.free(target);
  }
}

void _publishLockedAndroidFile(DynamicLibrary libc, File from, File to) {
  // opendir/dirfd let the app lock the directory inode without creating a
  // persistent lock file or replacing an existing directory entry.
  final open = libc
      .lookupFunction<
        Pointer<Void> Function(Pointer<Utf8>),
        Pointer<Void> Function(Pointer<Utf8>)
      >('opendir');
  final fd = libc
      .lookupFunction<
        Int32 Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('dirfd');
  final close = libc
      .lookupFunction<
        Int32 Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('closedir');
  final lock = libc
      .lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>(
        'flock',
      );
  final parent = to.parent.absolute.path.toNativeUtf8();
  try {
    final directory = open(parent);
    if (directory == nullptr) _androidPublishError(libc, to);
    try {
      const exclusiveNonBlocking = 2 | 4; // LOCK_EX | LOCK_NB
      if (lock(fd(directory), exclusiveNonBlocking) != 0)
        _androidPublishError(libc, to);
      if (FileSystemEntity.typeSync(to.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw FileSystemException('同名のファイルがあるため確定できません。', to.path);
      }
      from.renameSync(to.path);
    } finally {
      close(directory);
    }
  } finally {
    malloc.free(parent);
  }
}

Never _androidPublishError(DynamicLibrary libc, File to) {
  final errno = libc
      .lookupFunction<Pointer<Int32> Function(), Pointer<Int32> Function()>(
        '__errno',
      );
  throw FileSystemException(
    '書き込み済みファイルを確定できませんでした。',
    to.path,
    OSError('publish failed', errno().value),
  );
}

String _windowsNamespace(String path) {
  if (path.startsWith(r'\\?\')) return path;
  if (path.startsWith(r'\\')) return r'\\?\UNC\' + path.substring(2);
  return r'\\?\' + path;
}
