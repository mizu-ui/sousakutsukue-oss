import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../test/fixtures/project_exchange_fixture.dart';
import '../tool/src/sqlite_audit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android app-private storage imports and re-exports the exchange ZIP',
    (_) async {
      final cache = await getTemporaryDirectory();
      final root = await cache.createTemp('android-synthetic-exchange-');
      try {
        final fromSaf = exchangeFile(cache, 'exchange-in.zip');
        final actualSaf = const bool.fromEnvironment('EXCHANGE_SAF_INPUT');
        final roundTrip = const bool.fromEnvironment('EXCHANGE_SAF_ROUNDTRIP');
        if (roundTrip) await waitForProbe(fromSaf);
        final input = actualSaf
            ? fromSaf.openRead()
            : Stream<List<int>>.value((await seedExchange(root)).archive.bytes);
        final install = await exchangeFolder(root, 'install').create();
        final result = await importProjectExchangeStream(install, input);
        expect(result.status, ExchangeImportStatus.imported);
        expect(result.project?.work, 'w1');
        expect(result.omissions.single.request, 'request');
        final db = sqlite3.open(
          installedDatabase(install, result.project!).path,
          mode: OpenMode.readOnly,
        );
        try {
          expect(
            db.select('SELECT count(*) AS n FROM revisions').single['n'],
            3,
          );
          expect(
            db.select('SELECT count(*) AS n FROM draft_decoration').single['n'],
            1,
          );
          expect(
            db
                .select(
                  "SELECT target_doc FROM revision_reference WHERE id='link'",
                )
                .single['target_doc'],
            'd2',
          );
        } finally {
          db.close();
        }
        final package = await buildCurrentProjectExchange(
          install,
          result.project!.project,
        );
        await exchangeFile(
          cache,
          'exchange-out.zip',
        ).writeAsBytes(package.bytes, flush: true);
        if (roundTrip) {
          final done = exchangeFile(cache, 'exchange-saf-written');
          await waitForProbe(done);
          expect(
            await done.readAsString(),
            sha256.convert(package.bytes).toString(),
          );
        }
        expect(
          (await rebuildExchangeCatalog(install)).projects.single,
          result.project,
        );
      } finally {
        await root.delete(recursive: true);
      }
    },
  );
}

Future<void> waitForProbe(File signal) async {
  for (var tick = 0; tick < 150; tick++) {
    if (await signal.exists()) return;
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  fail('SAF probe did not provide ${signal.uri.pathSegments.last}');
}
