import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class ThemePreferences {
  ThemePreferences(Directory directory)
    : _file = File.fromUri(directory.absolute.uri.resolve('appearance.mode'));

  final File _file;

  ThemeMode read() {
    try {
      final value = _file.readAsStringSync().trim();
      return ThemeMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => ThemeMode.system,
      );
    } on FileSystemException {
      return ThemeMode.system;
    } on FormatException {
      return ThemeMode.system;
    }
  }

  void write(ThemeMode mode) {
    final temporary = _file.parent.createTempSync('.appearance-');
    try {
      File.fromUri(temporary.uri.resolve('mode'))
        ..writeAsStringSync(mode.name, flush: true)
        ..renameSync(_file.path);
    } finally {
      try {
        temporary.deleteSync(recursive: true);
      } on FileSystemException {
        // A stale temporary directory does not affect the published setting.
      }
    }
  }
}
