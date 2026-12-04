import 'dart:convert';
import 'dart:io';
import 'dart:ui';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store_search.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final output = Platform.environment['NOVEL_STAGE19_SEARCH_PROFILE'];
  testWidgets('Profileで長文検索と横断検索のページ表示を測定', (tester) async {
    final file = File(output!);
    final start = Stopwatch()..start();
    final frames = <FrameTiming>[];
    void collect(List<FrameTiming> values) => frames.addAll(values);
    int? p95(Iterable<Duration> samples) {
      final times = samples.map((time) => time.inMicroseconds).toList()..sort();
      return times.isEmpty ? null : times[(times.length * .95).ceil() - 1];
    }

    void mark(String stage, [Map<String, Object?> values = const {}]) {
      file.writeAsStringSync(
        '${jsonEncode({'stage': stage, 'pid': pid, 'elapsedMs': start.elapsedMilliseconds, 'rss': ProcessInfo.currentRss, 'frames': frames.length, 'buildP95Us': p95(frames.map((f) => f.buildDuration)), 'rasterP95Us': p95(frames.map((f) => f.rasterDuration)), ...values})}\n',
        mode: FileMode.append,
        flush: true,
      );
      frames.clear();
    }

    Future<void> sample(
      String stage, [
      Map<String, Object?> values = const {},
    ]) async {
      await Future<void>.delayed(const Duration(milliseconds: 750));
      await tester.pump();
      mark(stage, values);
    }

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    void putTerm(String key, String text) {
      // The Profile driver does not install the widget test IME channel.
      final field = tester.widget<TextField>(find.byKey(ValueKey(key)));
      field.controller!.text = text;
      field.onChanged?.call(text);
    }

    mark('start');
    final local = Platform.environment['LOCALAPPDATA']!;
    final root = Directory(local).createTempSync('search-corpus-');
    final library = await Library.start(root);
    final store = library.store;
    try {
      final work = store.createWork('合成検索性能', useTemplate: false);
      final text = List.filled(11, '${'文' * 280}😀共通語\n').join();
      for (var i = 0; i < 106; i++) {
        final id = store.createNode(work, null, '合成章 ${i + 1}', false);
        store.save('seed-$i', id, 0, text);
      }
      final long = store.createNode(work, null, '合成长文', false);
      final body = List.filled(720, '${'原' * 157}漢字《読み》\n').join();
      store.save('long', long, 0, body);
      store.setRecentDocument(work, long);
      final clock = Stopwatch()..start();
      var total = 0;
      var pages = 0;
      final search = store.manuscriptSearch(work);
      var cursor = (document: 0, offset: 0);
      while (true) {
        final page = (await search.page(
          '共通語',
          start: cursor,
          cancelled: () => false,
        ))!;
        total += page.groups.fold(0, (sum, group) => sum + group.hits.length);
        pages++;
        if (page.next == null) break;
        cursor = page.next!;
      }
      expect(total, 1166);
      mark('serviceComplete', {
        'documents': 107,
        'workUtf16': 106 * text.length + body.length,
        'longUtf16': body.length,
        'matches': total,
        'pages': pages,
        'timeUs': clock.elapsedMicroseconds,
      });

      binding.addTimingsCallback(collect);
      await tester.pumpWidget(NovelApp(library));
      await tester.pumpAndSettle();
      await sample('editorOpen');
      await tap(find.byTooltip('文書内検索'));
      final localSearch = Stopwatch()..start();
      putTerm('document-find-query', '《読み》');
      final count = find.textContaining(RegExp(r'^\d+ / 720$'));
      for (var poll = 0; poll < 30 && count.evaluate().isEmpty; poll++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(count, findsOneWidget);
      final localTime = localSearch.elapsedMicroseconds;
      await sample('localFind', {'timeUs': localTime});
      await tap(find.byTooltip('検索を閉じる'));

      await tap(find.byTooltip('作品全体を検索'));
      putTerm('work-find-query', '共通語');
      await tester.pump();
      final workSearch = Stopwatch()..start();
      await tap(find.byTooltip('作品を検索'));
      expect(find.textContaining('文書内 11件'), findsWidgets);
      final workTime = workSearch.elapsedMicroseconds;
      await sample('firstPage', {'timeUs': workTime});
      final next = find.text('次の結果を読み込む');
      for (var page = 0; page < 5; page++) {
        await tap(next);
      }
      await sample('sixPages');
      await tap(find.byTooltip('作品検索を閉じる'));
      final editor = tester
          .widget<ManuscriptField>(find.byType(ManuscriptField))
          .manuscript;
      expect(editor.controller.text, body);
      expect(editor.dirty, isFalse);
      expect(store.document(long)['rev'], 1);
      mark('complete');
    } finally {
      binding.removeTimingsCallback(collect);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      root.deleteSync(recursive: true);
    }
  }, skip: output == null || !Platform.isWindows);
}
