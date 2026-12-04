// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_localizations.dart';
import 'locale_preferences.dart';

export 'l10n/app_localizations.dart';
export 'locale_preferences.dart';

const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      // ignore: deprecated_member_use
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      // ignore: deprecated_member_use
      GlobalCupertinoLocalizations.delegate,
    ];

/// Returns the active [AppLocalizations], falling back to Japanese when a
/// widget is hosted inside a bare [MaterialApp] without delegates in tests.
AppLocalizations l10nOf(BuildContext context) =>
    AppLocalizations.of(context) ?? lookupAppLocalizations(jaLocale);
