import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Supported UI display languages for Sousakutsukue.
/// Adding a new language only requires:
/// 1. Adding an enum value and wire name here,
/// 2. Adding the corresponding ARB file under `lib/l10n/`,
/// 3. Adding its [Locale] to [appSupportedLocales] and [resolveSystemLocale].
enum AppLanguage {
  system('system'),
  ja('ja'),
  en('en'),
  zhHant('zh_Hant');

  const AppLanguage(this.wireName);
  final String wireName;

  Locale? get explicitLocale => switch (this) {
    AppLanguage.system => null,
    AppLanguage.ja => const Locale('ja'),
    AppLanguage.en => const Locale('en'),
    AppLanguage.zhHant => const Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hant',
    ),
  };

  static AppLanguage fromWireName(String raw) {
    final trimmed = raw.trim();
    for (final value in AppLanguage.values) {
      if (value.wireName == trimmed) return value;
    }
    return AppLanguage.system;
  }
}

const Locale jaLocale = Locale('ja');
const Locale enLocale = Locale('en');
const Locale zhHantLocale = Locale.fromSubtags(
  languageCode: 'zh',
  scriptCode: 'Hant',
);

const List<Locale> appSupportedLocales = <Locale>[
  jaLocale,
  enLocale,
  zhHantLocale,
];

/// Resolves a list of OS/device locales to one of [appSupportedLocales].
/// Unsupported locales (including Simplified Chinese `zh_Hans` / `zh_CN`) fall
/// back to Japanese (`ja`). Users on any OS can still explicitly pick `zh_Hant`
/// in Settings.
Locale resolveSystemLocale(Iterable<Locale>? systemLocales) {
  if (systemLocales != null) {
    for (final locale in systemLocales) {
      final lang = locale.languageCode.toLowerCase();
      if (lang == 'ja') return jaLocale;
      if (lang == 'en') return enLocale;
      if (lang == 'zh') {
        final script = locale.scriptCode?.toLowerCase();
        final country = locale.countryCode?.toUpperCase();
        if (script == 'hant') return zhHantLocale;
        if (script != 'hans' &&
            (country == 'TW' || country == 'HK' || country == 'MO')) {
          return zhHantLocale;
        }
      }
    }
  }
  return jaLocale;
}

/// Resolves the effective [Locale] given the user's [preference] and OS locales.
Locale resolveAppLocale(
  AppLanguage preference,
  Iterable<Locale>? systemLocales,
) => preference.explicitLocale ?? resolveSystemLocale(systemLocales);

/// Persists the chosen UI display language outside SQLite so changing the UI
/// language never touches manuscript databases or triggers.
class LocalePreferences {
  LocalePreferences(Directory directory)
    : _file = File.fromUri(directory.absolute.uri.resolve('locale.mode'));

  final File _file;

  AppLanguage read() {
    try {
      return AppLanguage.fromWireName(_file.readAsStringSync());
    } on FileSystemException {
      return AppLanguage.system;
    } on FormatException {
      return AppLanguage.system;
    }
  }

  void write(AppLanguage language) {
    final temporary = _file.parent.createTempSync('.locale-');
    try {
      File.fromUri(temporary.uri.resolve('mode'))
        ..writeAsStringSync(language.wireName, flush: true)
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
