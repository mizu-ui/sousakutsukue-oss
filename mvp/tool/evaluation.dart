import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mvp/app_l10n.dart';
import 'package:path_provider/path_provider.dart';

import 'evaluation_workspace.dart';
import 'project_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final bootL10n = lookupAppLocalizations(
    resolveSystemLocale(WidgetsBinding.instance.platformDispatcher.locales),
  );
  try {
    if (!Platform.isWindows && !Platform.isAndroid) {
      throw UnsupportedError(bootL10n.evalUnsupportedPlatform);
    }
    const channel = MethodChannel('jp.novelwork.mvp/saf_files');
    final workspace = await openEvaluationWorkspace(
      android: Platform.isAndroid,
      applicationId: Platform.isAndroid
          ? await channel.invokeMethod<String>('applicationId')
          : null,
      resolveBase: () async {
        if (Platform.isAndroid) return getApplicationSupportDirectory();
        final local = Platform.environment['LOCALAPPDATA'];
        if (local == null || local.trim().isEmpty) {
          throw StateError(bootL10n.evalWindowsDataDirError);
        }
        return Directory(local);
      },
    );
    runApp(
      ProjectValidationApp(
        workspace,
        PlatformWorkspaceFiles(
          localePreferences: LocalePreferences(workspace.root),
        ),
        evaluation: true,
      ),
    );
  } catch (error) {
    runApp(
      MaterialApp(
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        localeListResolutionCallback: (locales, _) =>
            resolveSystemLocale(locales),
        onGenerateTitle: (context) => l10nOf(context).appEvaluationTitle,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: Text(l10nOf(context).evalLaunchFailed('$error')),
            ),
          ),
        ),
      ),
    );
  }
}
