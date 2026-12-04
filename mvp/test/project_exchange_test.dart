import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../tool/src/sqlite_audit.dart';
import 'fixtures/exchange_zip_mutation.dart';
import 'fixtures/project_exchange_fixture.dart';
import 'fixtures/sqlite_audit_fixture.dart';

void main() {
  late Directory baseline;
  late Directory temp;
  late Directory root;
  late ProjectExchangeArchive package;
  late Directory published;
  late Directory migrationRoot;
  late File original;

  setUpAll(() async {
    baseline = await Directory.systemTemp.createTemp('exchange-baseline-');
    final seed = await seedExchange(baseline);
    package = seed.archive;
    published = seed.published;
    migrationRoot = seed.root;
    original = seed.source;
  });
  tearDownAll(() => baseline.delete(recursive: true));
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('exchange-test-');
    root = await exchangeFolder(temp, 'internal').create();
  });
  tearDown(() => temp.delete(recursive: true));

  Future<ExchangeReceipt> install([Uint8List? bytes]) =>
      importProjectExchangeStream(root, Stream.value(bytes ?? package.bytes));

  test('作品ZIPを別領域で復元し、全原稿・参照・必要な来歴を保持', () async {
    final sourceBefore = digest(await original.readAsBytes());
    final inputBytes = digest(package.bytes);
    final archiveText = utf8.decode(package.bytes, allowMalformed: true);
    for (final hidden in [
      privateOtherText,
      privateSharedWarning,
      privateSharedRaw,
      'library.sqlite',
    ]) {
      expect(archiveText, isNot(contains(hidden)));
    }
    expect(archiveText, contains('"scope":"project_projection"'));
    final restored = await install();
    expect(restored.status, ExchangeImportStatus.imported);
    expect(restored.project, package.project);
    expect(restored.omissions.single.request, 'request');
    expect(restored.omissions.single.omitted, [
      'complete_receipt',
      'other_works',
      'shared_warnings',
      'shared_raw',
    ]);
    final database = installedDatabase(root, restored.project!);
    final publishedDb = exchangeFile(
      published,
      '${package.project.project}/project.sqlite',
    );
    expect(await database.readAsBytes(), await publishedDb.readAsBytes());
    expect(
      read(
        database,
        'SELECT body FROM revisions ORDER BY rev',
      ).map((row) => row['body']),
      [null, '', firstBody],
    );
    expect(read(database, 'SELECT count(*) AS n FROM drafts').single['n'], 2);
    expect(
      read(
        database,
        'SELECT count(*) AS n FROM revision_decoration',
      ).single['n'],
      1,
    );
    expect(read(database, 'SELECT id FROM works').single['id'], 'w1');
    final local = await inspectStandaloneSyntheticProject(database);
    expect(local.status, StandaloneProjectStatus.sharedHistoryRequired);
    expect(local.missingRequests, ['request']);
    final refs = read(
      database,
      'SELECT id,target_doc,target_project,target_warning FROM revision_reference ORDER BY id',
    );
    expect(refs.map((row) => row['target_doc']), ['d2', 'd1', 'unknown-doc']);
    expect(refs[0]['target_project'], isNot(package.project.project));
    expect(refs[1]['target_project'], package.project.project);
    expect(refs[2]['target_warning'], 'missing_target_document');
    expect(archiveText, contains('"warning":"external_project_not_loaded"'));
    expect(
      (await buildCurrentProjectExchange(root, package.project.project)).bytes,
      package.bytes,
    );
    expect((await install()).status, ExchangeImportStatus.alreadyImported);
    expect((await rebuildExchangeCatalog(root)).projects, [package.project]);
    expect(digest(await original.readAsBytes()), sourceBefore);
    expect(digest(package.bytes), inputBytes);
  });

  test('Windows日本語・長いパス・移動後の復元・既存出力保護', () async {
    var parent = temp;
    for (var i = 0; i < 8; i++) {
      parent = await exchangeFolder(
        parent,
        '作品交換フォルダ長いパス-$i-123456789012345',
      ).create();
    }
    final zip = exchangeFile(parent, Uri.encodeComponent('作品の交換.zip'));
    expect(zip.path.length, greaterThan(260));
    await writeWindowsProjectExchange(package, zip);
    final expected = digest(await zip.readAsBytes());
    await expectLater(
      writeWindowsProjectExchange(package, zip),
      fails('exchange_output_exists'),
    );
    expect(digest(await zip.readAsBytes()), expected);
    final moved = await zip.rename(exchangeFile(temp, 'moved.zip').path);
    final result = await importWindowsProjectExchange(root, moved);
    expect(result.project, package.project);
    expect(
      (await importWindowsProjectExchange(root, moved)).status,
      ExchangeImportStatus.alreadyImported,
    );
    expect(digest(await moved.readAsBytes()), expected);
    expect(zip.existsSync(), isFalse);
  }, skip: !Platform.isWindows);

  test('Windows確定直前に外部が作った同名ファイルを置換しない', () async {
    final zip = exchangeFile(temp, 'conflict.zip');
    await expectLater(
      writeWindowsProjectExchange(
        package,
        zip,
        onCheckpoint: (_) async {
          await zip.writeAsString('preexisting');
        },
      ),
      fails('exchange_output_exists'),
    );
    expect(await zip.readAsString(), 'preexisting');
    expect(temp.listSync().whereType<File>().map((file) => file.path), [
      zip.path,
    ]);
  }, skip: !Platform.isWindows);

  for (final space in [true, false]) {
    test(space ? '容量不足時に内部ステージ／出力を登録しない' : '権限拒否時に内部ステージ／出力を登録しない', () async {
      final suffix = space ? 'no_space' : 'access_denied';
      final errno = Platform.isWindows ? (space ? 112 : 5) : (space ? 28 : 13);
      Future<void> failure(ExchangeCheckpoint _) async =>
          throw FileSystemException(
            'injected',
            temp.path,
            OSError('injected', errno),
          );
      if (Platform.isWindows) {
        final output = exchangeFile(temp, 'error.zip');
        await expectLater(
          writeWindowsProjectExchange(package, output, onCheckpoint: failure),
          fails('exchange_output_failed_$suffix'),
        );
        expect(output.existsSync(), isFalse);
        expect(temp.listSync().whereType<File>(), isEmpty);
      }
      await expectLater(
        importProjectExchangeStream(
          root,
          Stream.value(package.bytes),
          onCheckpoint: failure,
        ),
        fails('exchange_install_failed_$suffix'),
      );
      expect((await rebuildExchangeCatalog(root)).projects, isEmpty);
      expect((await install()).status, ExchangeImportStatus.imported);
    });
  }

  test('既存UUIDは現行移行領域への取り込みでも衝突する', () async {
    final before = await exchangeFile(published, 'complete.json').readAsBytes();
    await expectLater(
      importProjectExchangeStream(migrationRoot, Stream.value(package.bytes)),
      fails('exchange_uuid_collision'),
    );
    expect(
      await exchangeFile(published, 'complete.json').readAsBytes(),
      before,
    );
  });

  test('合成編集・世代更新・台帳の再発見・別領域への復元', () async {
    final originalProof = await exchangeFile(
      published,
      'complete.json',
    ).readAsBytes();
    final first = (await install()).project!;
    final oldFile = installedDatabase(root, first);
    await expectLater(
      saveSyntheticExchangeRevision(
        root,
        first.project,
        document: 'd1',
        body: '中断',
        created: 'now',
        onCheckpoint: (_) async => throw const FileSystemException('injected'),
      ),
      fails('exchange_save_failed'),
    );
    expect((await rebuildExchangeCatalog(root)).projects, [first]);
    expect(oldFile.existsSync(), isTrue);

    const editedBody = '新しい原稿\r\n😀';
    final revised = await saveSyntheticExchangeRevision(
      root,
      first.project,
      document: 'd1',
      body: editedBody,
      created: 'synthetic-time',
    );
    expect(revised.generation, 1);
    expect(revised.originSha256, first.originSha256);
    expect(revised.databaseSha256, isNot(first.databaseSha256));
    expect(oldFile.existsSync(), isFalse);
    expect(
      await exchangeFile(published, 'complete.json').readAsBytes(),
      originalProof,
    );
    final latest = installedDatabase(root, revised);
    expect(
      read(
        latest,
        'SELECT body FROM revisions ORDER BY rev',
      ).map((row) => row['body']),
      [null, '', firstBody, editedBody],
    );
    expect(read(latest, 'SELECT head FROM documents').single['head'], 3);
    final cache = exchangeFile(root, 'exchange-catalog.json');
    await cache.delete();
    expect((await rebuildExchangeCatalog(root)).projects, [revised]);
    await cache.writeAsString('bad cache');
    expect((await rebuildExchangeCatalog(root)).projects, [revised]);
    await expectLater(install(), fails('exchange_uuid_collision'));
    expect(digest(await latest.readAsBytes()), revised.databaseSha256);
    final newer = await buildCurrentProjectExchange(root, revised.project);
    final elsewhere = await exchangeFolder(temp, 'separate').create();
    final restored = await importProjectExchangeStream(
      elsewhere,
      Stream.value(newer.bytes),
    );
    expect(restored.project, revised);
    expect(restored.omissions.single.request, 'request');
    expect(
      await installedDatabase(elsewhere, restored.project!).readAsBytes(),
      await latest.readAsBytes(),
    );

    changeDatabase(
      latest,
      (db) => db.execute("UPDATE revisions SET body='改変' WHERE rev=3"),
    );
    final modified = digest(await latest.readAsBytes());
    final rejected = await rebuildExchangeCatalog(root);
    expect(rejected.projects, isEmpty);
    expect(rejected.rejected[revised.project], 'package_hash_mismatch');
    expect(digest(await latest.readAsBytes()), modified);
  });

  test('最新世代が破損しても旧版を再登録しない', () async {
    final first = (await install()).project!;
    final originalFile = installedDatabase(root, first);
    final payload = await originalFile.readAsBytes();
    final newer = await saveSyntheticExchangeRevision(
      root,
      first.project,
      document: 'd1',
      body: '次版',
      created: 'later',
    );
    await originalFile.writeAsBytes(
      payload,
    ); // Simulates interruption before retiring the old payload.
    await installedDatabase(root, newer).writeAsString('truncated');
    final catalog = await rebuildExchangeCatalog(root);
    expect(catalog.projects, isEmpty);
    expect(catalog.rejected.keys, [first.project]);
    expect(await originalFile.readAsBytes(), payload);
  });

  test('DBとマニフェストを再ハッシュしても確定記録を書き換えない', () async {
    final first = (await install()).project!;
    final current = await saveSyntheticExchangeRevision(
      root,
      first.project,
      document: 'd1',
      body: 'saved',
      created: 'now',
    );
    final file = installedDatabase(root, current);
    changeDatabase(
      file,
      (db) => db.execute(
        "UPDATE revisions SET body='untracked revision' WHERE rev=3",
      ),
    );
    final replacement = digest(await file.readAsBytes());
    final manifest = exchangeFile(file.parent, 'manifest.json');
    final data =
        jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
    data['files']['project.sqlite']['sha256'] = replacement;
    data['generations'][1]['databaseSha256'] = replacement;
    await manifest.writeAsString(jsonEncode(data), flush: true);
    final catalog = await rebuildExchangeCatalog(root);
    expect(catalog.projects, isEmpty);
    expect(catalog.rejected[first.project], 'generation_commit_mismatch');
    expect(digest(await file.readAsBytes()), replacement);
  });

  test('確定後に登録が中断しても検証済みの作品を再発見', () async {
    await expectLater(
      importProjectExchangeStream(
        root,
        Stream.value(package.bytes),
        onCheckpoint: (phase) async {
          if (phase == ExchangeCheckpoint.installed)
            throw const FileSystemException('injected');
        },
      ),
      fails('exchange_install_failed'),
    );
    expect(exchangeFile(root, 'exchange-catalog.json').existsSync(), isFalse);
    expect((await rebuildExchangeCatalog(root)).projects, [package.project]);
    expect((await install()).status, ExchangeImportStatus.alreadyImported);
  });

  final attacks = <(String, String, void Function(ZipMutation))>[
    (
      '絶対パス',
      'unsafe_zip_path',
      (zip) => zip.rename('manifest.json', '/manifest.jso'),
    ),
    (
      '親ディレクトリ逸脱',
      'unsafe_zip_path',
      (zip) => zip.rename('manifest.json', '../target.dat'),
    ),
    (
      'Windowsのドライブパス',
      'unsafe_zip_path',
      (zip) => zip.rename('manifest.json', r'C:\target.dat'),
    ),
    (
      'シンボリックリンク',
      'unsafe_zip_entry',
      (zip) => zip.setCentral('project.sqlite', 38, 0xa1ff0000),
    ),
    (
      '同名',
      'duplicate_zip_entry',
      (zip) => zip.rename('references.json', 'provenance.json'),
    ),
    (
      '同名大小文字違い',
      'duplicate_zip_entry',
      (zip) => zip.rename('references.json', 'PROVENANCE.JSON'),
    ),
    (
      '展開サイズ超過',
      'zip_entry_size_exceeded',
      (zip) {
        zip.setCentral('project.sqlite', 20, exchangeMaxBytes + 1);
        zip.setCentral('project.sqlite', 24, exchangeMaxBytes + 1);
      },
    ),
    (
      '圧縮方式',
      'unsupported_zip_compression',
      (zip) => zip.setCentral16('project.sqlite', 10, 8),
    ),
    ('CRC破損', 'zip_crc_mismatch', (zip) => zip.corrupt('project.sqlite')),
    (
      'SHA-256不一致',
      'package_hash_mismatch',
      (zip) {
        final sqlite = zip.data('project.sqlite')..[0] = 0;
        zip.replace('project.sqlite', sqlite);
      },
    ),
    (
      '破損DB',
      'invalid_sqlite_header',
      (zip) => zip.corruptSqlite((db) => db[0] = 0),
    ),
    (
      '未対応DBスキーマ版',
      'destination_format_mismatch',
      (zip) => zip.corruptSqlite((db) => db[63] = 99),
    ),
    (
      '未対応パッケージ版',
      'unsupported_exchange_version',
      (zip) {
        zip.editManifest((manifest) => manifest['format'] = 9);
      },
    ),
    (
      '世代の鎖改変',
      'invalid_generation_chain',
      (zip) {
        zip.editManifest(
          (manifest) => manifest['generations'][0]['previousSha256'] = '0' * 64,
        );
      },
    ),
    (
      '共有来歴を完全受領と偽装',
      'invalid_project_provenance',
      (zip) {
        zip.replaceJsonPayload(
          'provenance.json',
          'project_projection',
          'complete_receipt__',
        );
      },
    ),
    (
      '外部参照情報の不一致',
      'exchange_reference_mismatch',
      (zip) {
        zip.replaceJsonPayload('references.json', 'unknown-doc', 'changed-doc');
      },
    ),
  ];
  for (final (name, code, update) in attacks) {
    test('$name を展開・登録前に拒否', () async {
      final zip = ZipMutation(package.bytes);
      update(zip);
      await expectLater(install(zip.bytes), fails(code));
      expect((await rebuildExchangeCatalog(root)).projects, isEmpty);
    });
  }

  test('破損・途中で切れたZIPとストリーム容量上限を拒否', () async {
    await expectLater(install(Uint8List(0)), fails('invalid_zip_size'));
    await expectLater(
      install(
        Uint8List.sublistView(package.bytes, 0, package.bytes.length ~/ 2),
      ),
      fails('invalid_zip_directory'),
    );
    Stream<List<int>> oversized() async* {
      final chunk = Uint8List(1024 * 1024);
      for (var i = 0; i < 65; i++) {
        yield chunk;
      }
    }

    await expectLater(
      importProjectExchangeStream(root, oversized()),
      fails('exchange_size_exceeded'),
    );
    expect((await rebuildExchangeCatalog(root)).projects, isEmpty);
  });

  test('SAF型ストリームの成功・キャンセル・中断・検証不一致・清掃', () async {
    expect(
      (await importProjectExchangeStream(root, null)).status,
      ExchangeImportStatus.cancelled,
    );
    expect(
      await writeProjectExchangeDocument(package, null),
      ExchangeTransferStatus.cancelled,
    );
    Stream<List<int>> interrupted() async* {
      yield package.bytes.sublist(0, 100);
      throw const FileSystemException('provider cancelled');
    }

    await expectLater(
      importProjectExchangeStream(root, interrupted()),
      fails('exchange_input_failed'),
    );
    final good = MockDocument();
    expect(
      await writeProjectExchangeDocument(package, good),
      ExchangeTransferStatus.written,
    );
    expect(good.bytes, package.bytes);
    expect(
      (await importProjectExchangeStream(root, good.readBack())).project,
      package.project,
    );
    final changed = MockDocument(change: true);
    await expectLater(
      writeProjectExchangeDocument(package, changed),
      fails('exchange_transfer_mismatch'),
    );
    expect(changed.discarded, isTrue);
    final denied = MockDocument(failure: true);
    await expectLater(
      writeProjectExchangeDocument(package, denied),
      fails('exchange_document_write_failed_access_denied'),
    );
    expect(denied.discarded, isTrue);
    final full = MockDocument(failure: true, noSpace: true);
    await expectLater(
      writeProjectExchangeDocument(package, full),
      fails('exchange_document_write_failed_no_space'),
    );
    expect(full.discarded, isTrue);
    final notClean = MockDocument(failure: true, cannotDiscard: true);
    await expectLater(
      writeProjectExchangeDocument(package, notClean),
      fails('exchange_document_partial_cleanup_failed'),
    );
  });

  test(
    '書き出し・展開の子プロセスを強制終了し安全に再試行',
    () async {
      final output = exchangeFile(temp, 'interrupted.zip');
      await killExchange([
        'export',
        migrationRoot.path,
        package.project.project,
        output.path,
      ]);
      expect(output.existsSync(), isFalse);
      final partial = temp.listSync().whereType<File>().single;
      expect(partial.path.endsWith('.part'), isTrue);
      await expectLater(
        importWindowsProjectExchange(root, partial),
        fails('invalid_exchange_extension'),
      );
      await writeWindowsProjectExchange(package, output);
      final sourceHash = digest(await output.readAsBytes());
      await killExchange(['import', root.path, output.path]);
      expect((await rebuildExchangeCatalog(root)).projects, isEmpty);
      expect(
        (await importWindowsProjectExchange(root, output)).status,
        ExchangeImportStatus.imported,
      );
      expect(digest(await output.readAsBytes()), sourceHash);
    },
    skip: !Platform.isWindows,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

String digest(List<int> bytes) => sha256.convert(bytes).toString();

Matcher fails(String code) => throwsA(
  isA<ExchangeException>().having((error) => error.code, 'code', code),
);

ResultSet read(File file, String sql) {
  final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
  try {
    return db.select(sql);
  } finally {
    db.close();
  }
}

class MockDocument implements ExchangeDocumentOutput {
  MockDocument({
    this.change = false,
    this.failure = false,
    this.cannotDiscard = false,
    this.noSpace = false,
  });
  final bool change;
  final bool failure;
  final bool cannotDiscard;
  final bool noSpace;
  List<int> bytes = [];
  bool discarded = false;

  @override
  Future<void> write(Stream<List<int>> input) async {
    await for (final chunk in input) {
      bytes.addAll(chunk);
      if (failure)
        throw FileSystemException(
          'revoked',
          '',
          OSError(
            'provider IO',
            Platform.isWindows ? (noSpace ? 112 : 5) : (noSpace ? 28 : 13),
          ),
        );
    }
    if (change) bytes.removeLast();
  }

  @override
  Stream<List<int>> readBack() => Stream.value(bytes);

  @override
  Future<void> discard() async {
    if (cannotDiscard) throw const FileSystemException('delete denied');
    discarded = true;
    bytes = [];
  }
}

Future<void> killExchange(List<String> args) async {
  var directory = File(Platform.resolvedExecutable).parent;
  var dart = 'dart.exe';
  while (directory.path != directory.parent.path) {
    final candidate = exchangeFile(directory, 'dart-sdk/bin/dart.exe');
    if (candidate.existsSync()) {
      dart = candidate.path;
      break;
    }
    directory = directory.parent;
  }
  final worker = await Process.start(dart, [
    'run',
    'test/fixtures/project_exchange_worker.dart',
    ...args,
  ]);
  final stderr = worker.stderr.transform(utf8.decoder).join();
  final checkpoint = worker.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .firstWhere((line) => line.startsWith('CHECKPOINT '));
  int? target;
  try {
    final line = await checkpoint.timeout(const Duration(seconds: 65));
    target = int.parse(line.split(' ').last);
    expect(Process.killPid(target, ProcessSignal.sigkill), isTrue);
    target = null;
    expect(
      await worker.exitCode.timeout(const Duration(seconds: 15)),
      isNot(0),
      reason: await stderr,
    );
  } finally {
    if (target != null) Process.killPid(target, ProcessSignal.sigkill);
    worker.kill(ProcessSignal.sigkill);
  }
}
