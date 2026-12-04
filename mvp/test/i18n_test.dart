import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/app_l10n.dart';
import 'package:mvp/author_diff.dart';
import 'package:mvp/author_review_panel.dart';
import 'package:mvp/author_review_preview.dart';
import 'package:mvp/author_review_service.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/replacement_dialog.dart';
import 'package:mvp/store.dart';
import 'package:mvp/theme_preferences.dart';
import 'package:mvp/work_proposal_store.dart';

import '../tool/project_ui.dart';
import '../tool/project_ui_workspace.dart';

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('novelwork-i18n-test-');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  void setTestLocales(WidgetTester tester, List<Locale> locales) {
    final dispatcher = tester.binding.platformDispatcher;
    final previous = List<Locale>.of(dispatcher.locales);
    dispatcher.localesTestValue = locales;
    addTearDown(() => dispatcher.localesTestValue = previous);
  }

  Future<void> closeWidget(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  String makeSyntheticLibrary(Library library) {
    final store = library.store;
    final work = store.createWork('合成作品・銀河鉄道');
    final doc = store.createNode(work, null, '第一章・夜明け', false);
    store.save(newId(), doc, 0, '\uFEFF一行目の原稿。\r\n二行目の原稿。\r\n三行目の原稿。');
    store.setSetting('work', work);
    store.setSetting('document', doc);
    return doc;
  }

  void createSubmittedProposal(Library library, String docId) {
    final store = library.store;
    final workId = store.works().first['id'] as String;
    final dbPath = library.directory.uri.resolve(library.filename).toFilePath();
    final ps = SqliteProposalStore.openReadWrite(dbPath);
    try {
      ps.migrateProposalSchema(
        requestId: 'mig-${newId()}',
        sessionId: 'sess-i18n',
        agentName: 'test-agent',
      );
      final cs = ps.createChangeSet(
        workId: workId,
        summary: 'AI文体提案テスト',
        sessionId: 'sess-i18n',
        agentName: 'test-agent',
        requestId: 'cs-${newId()}',
      );
      final csId = cs['change_set_id'] as String;
      final read = ps.readDocumentWithAudit(
        workId: workId,
        documentId: docId,
        sessionId: 'sess-i18n',
        agentName: 'test-agent',
        changeSetId: csId,
        requestId: 'rd-${newId()}',
      );
      ps.addEditProposal(
        changeSetId: csId,
        baseIdentity: read.slice.identity,
        proposedBody: '\uFEFF一行目の原稿。\r\n二行目を少し改稿した原稿。\r\n三行目の原稿。',
        rationale: '原文のリズムを整える提案',
        sessionId: 'sess-i18n',
        agentName: 'test-agent',
        requestId: 'pe-${newId()}',
      );
      ps.submitChangeSet(
        changeSetId: csId,
        sessionId: 'sess-i18n',
        agentName: 'test-agent',
        requestId: 'sub-${newId()}',
      );
    } finally {
      ps.close();
    }
  }

  group('Locale resolution and fallback', () {
    test('resolveSystemLocale maps supported locales and falls back to ja', () {
      expect(resolveSystemLocale(const [Locale('ja')]), jaLocale);
      expect(resolveSystemLocale(const [Locale('ja', 'JP')]), jaLocale);
      expect(resolveSystemLocale(const [Locale('en')]), enLocale);
      expect(resolveSystemLocale(const [Locale('en', 'US')]), enLocale);
      expect(resolveSystemLocale(const [Locale('en', 'GB')]), enLocale);
      expect(
        resolveSystemLocale(const [
          Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        ]),
        zhHantLocale,
      );
      expect(
        resolveSystemLocale(const [
          Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hant',
            countryCode: 'TW',
          ),
        ]),
        zhHantLocale,
      );
      expect(resolveSystemLocale(const [Locale('zh', 'TW')]), zhHantLocale);
      expect(resolveSystemLocale(const [Locale('zh', 'HK')]), zhHantLocale);
      expect(resolveSystemLocale(const [Locale('zh', 'MO')]), zhHantLocale);

      // Simplified Chinese and unsupported locales fall back to Japanese.
      expect(
        resolveSystemLocale(const [
          Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
        ]),
        jaLocale,
      );
      expect(resolveSystemLocale(const [Locale('zh', 'CN')]), jaLocale);
      expect(resolveSystemLocale(const [Locale('zh', 'SG')]), jaLocale);
      expect(resolveSystemLocale(const [Locale('zh')]), jaLocale);
      expect(resolveSystemLocale(const [Locale('ko', 'KR')]), jaLocale);
      expect(resolveSystemLocale(const [Locale('fr', 'FR')]), jaLocale);
      expect(resolveSystemLocale(const []), jaLocale);
      expect(resolveSystemLocale(null), jaLocale);

      // Preference list chooses first supported locale.
      expect(
        resolveSystemLocale(const [Locale('fr', 'FR'), Locale('en', 'US')]),
        enLocale,
      );
      expect(
        resolveSystemLocale(const [Locale('ko', 'KR'), Locale('zh', 'TW')]),
        zhHantLocale,
      );
    });

    test('resolveAppLocale respects explicit selection over OS locale', () {
      final zhHans = const [
        Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hans',
          countryCode: 'CN',
        ),
      ];
      expect(resolveAppLocale(AppLanguage.system, zhHans), jaLocale);
      expect(resolveAppLocale(AppLanguage.zhHant, zhHans), zhHantLocale);
      expect(resolveAppLocale(AppLanguage.en, const [Locale('ja')]), enLocale);
      expect(resolveAppLocale(AppLanguage.ja, const [Locale('en')]), jaLocale);
    });

    test('LocalePreferences persists and tolerates corrupt files', () {
      final prefs = LocalePreferences(temp);
      expect(prefs.read(), AppLanguage.system);

      for (final lang in AppLanguage.values) {
        prefs.write(lang);
        expect(prefs.read(), lang);
      }

      // Corrupt binary / unknown string falls back safely to system.
      final localeFile = File.fromUri(temp.uri.resolve('locale.mode'));
      localeFile.writeAsBytesSync([0xff, 0xfe, 0x00]);
      expect(prefs.read(), AppLanguage.system);
      localeFile.writeAsStringSync('zh_Hans\n');
      expect(prefs.read(), AppLanguage.system);
    });
  });

  group('ARB completeness and Traditional Chinese hygiene', () {
    test('all ARB files have matching keys, placeholders, and zero SC leaks', () {
      final l10nDir = Directory('lib/l10n');
      final ja = jsonDecode(
        File.fromUri(l10nDir.uri.resolve('app_ja.arb')).readAsStringSync(),
      ) as Map<String, dynamic>;
      final en = jsonDecode(
        File.fromUri(l10nDir.uri.resolve('app_en.arb')).readAsStringSync(),
      ) as Map<String, dynamic>;
      final zhHant = jsonDecode(
        File.fromUri(l10nDir.uri.resolve('app_zh_Hant.arb')).readAsStringSync(),
      ) as Map<String, dynamic>;
      final zh = jsonDecode(
        File.fromUri(l10nDir.uri.resolve('app_zh.arb')).readAsStringSync(),
      ) as Map<String, dynamic>;

      Set<String> messageKeys(Map<String, dynamic> arb) => arb.keys
          .where((k) => !k.startsWith('@'))
          .toSet();

      final jaKeys = messageKeys(ja);
      expect(messageKeys(en), jaKeys);
      expect(messageKeys(zhHant), jaKeys);
      expect(messageKeys(zh), jaKeys);

      final placeholderRe = RegExp(r'\{(\w+)\}');
      Set<String> placeholdersOf(String s) =>
          placeholderRe.allMatches(s).map((m) => m.group(1)!).toSet();

      for (final key in jaKeys) {
        final jaVal = ja[key] as String;
        final enVal = en[key] as String;
        final twVal = zhHant[key] as String;
        expect(jaVal.isNotEmpty, isTrue, reason: 'Empty ja value for $key');
        expect(enVal.isNotEmpty, isTrue, reason: 'Empty en value for $key');
        expect(twVal.isNotEmpty, isTrue, reason: 'Empty zh_Hant value for $key');
        expect(
          placeholdersOf(enVal),
          placeholdersOf(jaVal),
          reason: 'Placeholder mismatch in en for $key',
        );
        expect(
          placeholdersOf(twVal),
          placeholdersOf(jaVal),
          reason: 'Placeholder mismatch in zh_Hant for $key',
        );
      }

      // Verify zero Simplified-Chinese-only characters in app_zh_Hant.arb.
      const scOnlyChars =
          '简体设语档编辑删历录复签链为与这个们没关闭开启选择确认应冲处错误检导备还预览实际显隐换';
      for (final key in jaKeys) {
        final twVal = zhHant[key] as String;
        for (final rune in scOnlyChars.runes) {
          final ch = String.fromCharCode(rune);
          expect(
            twVal.contains(ch),
            isFalse,
            reason: 'Simplified char "$ch" leaked in zh_Hant[$key]: $twVal',
          );
        }
      }

      // Terminology check: brand name stays consistent.
      expect(ja['appTitle'], '創作机');
      expect(en['appTitle'], 'Sousakutsukue');
      expect(zhHant['appTitle'], '創作机');
    });
  });

  group('GUI 3-language rendering, switching, persistence, and data preservation', () {
    testWidgets(
      'Desk renders ja/en/zh_Hant, switches via Settings, persists across restart, and never touches SQLite manuscript data',
      (tester) async {
        setTestLocales(tester, const [Locale('ja', 'JP')]);
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final library = await Library.start(temp);
        final docId = makeSyntheticLibrary(library);
        final workId = library.store.works().first['id'] as String;
        final initialBody = library.store.document(docId)['body'] as String;
        final initialRev = library.store.document(docId)['rev'] as int;
        final initialBodySha = sha256.convert(utf8.encode(initialBody)).toString();
        final initialWorkName = library.store.works().first['name'] as String;
        final initialDocName = library.store.node(docId)!['name'] as String;

        await tester.pumpWidget(NovelApp(library));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Japanese initial UI
        expect(find.text('保存'), findsOneWidget);
        expect(find.byTooltip('表示言語'), findsOneWidget);
        expect(find.text('第一章・夜明け'), findsWidgets);

        // Switch to English via Display Language dialog
        await tester.tap(find.byKey(const ValueKey('desk-language-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('settings-language-en')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(find.text('Save'), findsOneWidget);
        expect(find.byTooltip('Display Language'), findsOneWidget);
        // Manuscript / document / work names MUST NOT be translated
        expect(find.text('第一章・夜明け'), findsWidgets);
        expect(find.text('合成作品・銀河鉄道'), findsWidgets);

        // Switch to Traditional Chinese
        await tester.tap(find.byKey(const ValueKey('desk-language-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('settings-language-zh_Hant')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(find.text('儲存'), findsOneWidget);
        expect(find.byTooltip('顯示語言'), findsOneWidget);
        expect(LocalePreferences(temp).read(), AppLanguage.zhHant);

        // Restart app even on a zh_Hans OS: explicit zh_Hant must persist!
        await closeWidget(tester);
        setTestLocales(tester, const [
          Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hans',
            countryCode: 'CN',
          ),
        ]);
        final reopened = await Library.start(temp);
        await tester.pumpWidget(NovelApp(reopened));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('儲存'), findsOneWidget);
        expect(find.byTooltip('顯示語言'), findsOneWidget);

        // Verify SQLite manuscript data is 100% untouched
        final afterBody = reopened.store.document(docId)['body'] as String;
        expect(afterBody, initialBody);
        expect(
          sha256.convert(utf8.encode(afterBody)).toString(),
          initialBodySha,
        );
        expect(reopened.store.document(docId)['rev'], initialRev);
        expect(
          reopened.store.works().firstWhere((r) => r['id'] == workId)['name'],
          initialWorkName,
        );
        expect(reopened.store.node(docId)!['name'], initialDocName);
        expect(File.fromUri(temp.uri.resolve('locale.mode')).existsSync(), isTrue);

        await closeWidget(tester);
      },
    );

    testWidgets(
      'AI Proposal Review screen renders in ja/en/zh_Hant with line numbers and jump controls without translating manuscript or rationale',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final library = await Library.start(temp);
        final docId = makeSyntheticLibrary(library);
        createSubmittedProposal(library, docId);
        final workId = library.store.works().first['id'] as String;

        for (final (locale, expectedTitle, expectedTab, expectedApply) in const [
          (jaLocale, 'AI変更案のレビューと適用', '差分と部分採用', '全文適用'),
          (enLocale, 'Review & Apply AI Proposals', 'Diff & Partial Apply', 'Apply All'),
          (zhHantLocale, '審查與套用 AI 變更提案', '差異與部分採用', '全文套用'),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              supportedLocales: appSupportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              locale: locale,
              home: AuthorReviewScreen(
                store: library.store,
                workId: workId,
                captureGuiSnapshots: () => const {},
                onAuthorCommitted: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(expectedTitle), findsOneWidget);
          expect(find.text(expectedTab), findsOneWidget);
          expect(find.text(expectedApply), findsOneWidget);
          // Proposal summary & rationale must remain untranslated
          expect(find.text('AI文体提案テスト'), findsOneWidget);
          expect(find.textContaining('原文のリズムを整える提案'), findsOneWidget);
        }

        await closeWidget(tester);
        library.close();
      },
    );

    testWidgets(
      'Narrow phone layout (390x844) renders without overflow in ja/en/zh_Hant across light and dark themes',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final lang in [AppLanguage.ja, AppLanguage.en, AppLanguage.zhHant]) {
          for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
            final dir = temp.createTempSync('narrow-');
            ThemePreferences(dir).write(themeMode);
            LocalePreferences(dir).write(lang);
            final library = await Library.start(dir);
            final docId = makeSyntheticLibrary(library);
            createSubmittedProposal(library, docId);

            await tester.pumpWidget(NovelApp(library));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Desk overflow for $lang / $themeMode',
            );

            // Open AI Proposal Review screen on narrow layout
            await tester.tap(find.byIcon(Icons.fact_check_outlined));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'AuthorReviewScreen overflow for $lang / $themeMode',
            );

            await closeWidget(tester);
          }
        }
      },
    );
  });

  group('Astra Stage 25 audit regression fixes', () {
    test('Medium #1: statusSaveAndDraftFailed maps saveError and draftError to correct labels', () {
      for (final (locale, savePrefix, draftPrefix) in const [
        (jaLocale, '保存失敗: SAVE_ERR', '下書き書込み失敗: DRAFT_ERR'),
        (enLocale, 'Save failed: SAVE_ERR', 'Draft write failed: DRAFT_ERR'),
        (zhHantLocale, '儲存失敗：SAVE_ERR', '草稿寫入失敗：DRAFT_ERR'),
      ]) {
        final l10n = lookupAppLocalizations(locale);
        final text = l10n.statusSaveAndDraftFailed('DRAFT_ERR', 'SAVE_ERR');
        expect(text, contains(savePrefix));
        expect(text, contains(draftPrefix));
      }
    });

    testWidgets(
      'High #2 + Medium #3 + Medium #5: multi-line preview jump banner orders start-end, uses Selected, and fits 390px',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const highlight = PreviewHunkRange(
          hunkId: 'h1',
          hunkIndex: 0,
          kind: DiffHunkKind.replace,
          isSelected: true,
          resultStart: 7,
          resultEnd: 27,
          resultLineStart: 2,
          resultLineEnd: 4,
        );
        const body = 'Line 1\nLine 2\nLine 3\nLine 4\nLine 5';

        for (final (locale, expectedRange, forbidden) in const [
          (jaLocale, '行 2〜4', '行 4〜2'),
          (enLocale, 'Lines 2–4', 'Applied'),
          (zhHantLocale, '第 2～4 行', '第 4～2 行'),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              supportedLocales: appSupportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              locale: locale,
              home: Scaffold(
                body: AuthorReviewPreview(
                  body: body,
                  highlightRange: highlight,
                  onClearHighlight: () {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Overflow in $locale');
          expect(find.textContaining(expectedRange), findsOneWidget);
          expect(find.textContaining(forbidden), findsNothing);
          if (locale == enLocale) {
            expect(find.textContaining('(Selected)'), findsOneWidget);
          }
          expect(
            find.byKey(const ValueKey('preview-clear-highlight')),
            findsOneWidget,
          );
        }
      },
    );

    testWidgets(
      'Medium #2 + Medium #3: ReplacementDialog localizes blocked errors and fits 390px in English',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final (locale, expectedEmptyErr) in const [
          (enLocale, 'Please enter search text.'),
          (zhHantLocale, '請輸入尋找文字。'),
        ]) {
          for (final brightness in [Brightness.light, Brightness.dark]) {
            await tester.pumpWidget(
              MaterialApp(
                theme: brightness == Brightness.light
                    ? NovelApp.lightTheme
                    : NovelApp.darkTheme,
                supportedLocales: appSupportedLocales,
                localizationsDelegates: appLocalizationsDelegates,
                locale: locale,
                home: Scaffold(
                  body: ReplacementDialog(
                    document: 'doc-1',
                    preview: (search, replacement, doc) {
                      if (search.isEmpty) {
                        throw const ReplacementBlocked(
                          '検索文字列を入力してください。',
                          code: 'empty_search',
                        );
                      }
                      throw UnimplementedError();
                    },
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'ReplacementDialog overflow in $locale / $brightness',
            );
            await tester.tap(
              find.text(lookupAppLocalizations(locale).replacePreviewButton),
            );
            await tester.pumpAndSettle();
            expect(find.text(expectedEmptyErr), findsOneWidget);
            expect(find.text('検索文字列を入力してください。'), findsNothing);
          }
        }
      },
    );

    testWidgets(
      'High #1: AuthorReviewScreen localizes change set summary, conflicts, and reference impact reasons in en/zh_Hant',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final library = await Library.start(temp);
        addTearDown(library.close);
        final docId = makeSyntheticLibrary(library);
        final workId = library.store.works().first['id'] as String;
        // Add two anchors: one spanning line 1->2 (overlapped) and one inside line 2 (fully covered)
        final body = library.store.document(docId)['body'] as String;
        const overlapText = '一行目の原稿。\r\n二行目';
        final overlapStart = body.indexOf(overlapText);
        const coveredText = '二行目の原稿。';
        final coveredStart = body.indexOf(coveredText);
        library.store.save(
          newId(),
          docId,
          1,
          body,
          manuscriptReferences: [
            (
              id: newId(),
              name: '跨ぎアンカー',
              target: null,
              range: (
                start: overlapStart,
                end: overlapStart + overlapText.length,
                anchor: overlapText,
                status: DecorationStatus.active,
              ),
            ),
            (
              id: newId(),
              name: '完全被覆アンカー',
              target: null,
              range: (
                start: coveredStart,
                end: coveredStart + coveredText.length,
                anchor: coveredText,
                status: DecorationStatus.active,
              ),
            ),
          ],
        );
        expect(library.store.references.revision(docId, 2).length, 2);
        createSubmittedProposal(library, docId);

        for (final (
          locale,
          expectedSummary,
          expectedOverlap,
          expectedLost,
        ) in const [
          (
            enLocale,
            'Pending',
            'Overlaps with selected changes',
            'reference range will be lost',
          ),
          (
            zhHantLocale,
            '尚未決定',
            '因與選取的變更範圍重疊',
            '參照範圍將遺失',
          ),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              supportedLocales: appSupportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              locale: locale,
              home: AuthorReviewScreen(
                key: ValueKey(locale),
                store: library.store,
                workId: workId,
                captureGuiSnapshots: () => const {},
                onAuthorCommitted: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.textContaining(expectedSummary), findsWidgets);
          expect(find.text('未判断'), findsNothing);

          // Select all hunks first so Result Preview computes reference impacts
          await tester.tap(
            find.text(lookupAppLocalizations(locale).reviewSelectAllHunks),
          );
          await tester.pumpAndSettle();

          // Switch to Result Preview tab to check localized reference impact reasons
          await tester.tap(
            find.text(lookupAppLocalizations(locale).reviewTabPreview),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining(expectedOverlap), findsOneWidget);
          expect(find.textContaining(expectedLost), findsOneWidget);
          expect(find.textContaining('跨ぎアンカー'), findsOneWidget);
          expect(find.textContaining('完全被覆アンカー'), findsOneWidget);
        }

        // Now mutate DB body to trigger a body_changed conflict and verify localized conflict banner
        library.store.save(
          newId(),
          docId,
          2,
          '\uFEFF手動で書き換えた本文。\r\n二行目。\r\n三行目。',
        );
        for (final (locale, expectedConflict) in const [
          (enLocale, 'Target document body has changed'),
          (zhHantLocale, '目標文件的目前本文已與提案基準不同'),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              supportedLocales: appSupportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              locale: locale,
              home: AuthorReviewScreen(
                store: library.store,
                workId: workId,
                captureGuiSnapshots: () => const {},
                onAuthorCommitted: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining(expectedConflict), findsOneWidget);
        }

        await closeWidget(tester);
        library.close();
      },
    );

    testWidgets(
      'Medium #4: ProjectValidationApp applies dark theme when OS brightness is dark',
      (tester) async {
        final dispatcher = tester.binding.platformDispatcher;
        dispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(dispatcher.clearPlatformBrightnessTestValue);

        final wsDir = temp.createTempSync('pui-theme-');
        final workspace = ProjectUiWorkspace.open(wsDir);
        addTearDown(workspace.close);
        await tester.pumpWidget(
          ProjectValidationApp(
            workspace,
            PlatformWorkspaceFiles(
              localePreferences: LocalePreferences(wsDir),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final brightness = Theme.of(
          tester.element(find.byType(Scaffold)),
        ).brightness;
        expect(brightness, Brightness.dark);
        await closeWidget(tester);
      },
    );

    testWidgets(
      'High #1 final: history projection mismatch, PartialApplyException, and UTF-16 shift unit localize in en/zh_Hant',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // 1. UTF-16 shift unit wording check (surrogate pair emoji = 2 UTF-16 code units)
        expect(
          lookupAppLocalizations(enLocale).refImpactMaintainedShifted(2),
          contains('2 UTF-16 code unit(s)'),
        );
        expect(
          lookupAppLocalizations(zhHantLocale).refImpactMaintainedShifted(2),
          contains('2 個 UTF-16 編碼單位'),
        );
        expect(
          lookupAppLocalizations(jaLocale).refImpactMaintainedShifted(2),
          contains('UTF-16コード単位'),
        );

        // 2. PartialApplyException localization strings check
        expect(
          lookupAppLocalizations(enLocale).partialApplyErrCrlfFusion,
          contains('CR and LF'),
        );
        expect(
          lookupAppLocalizations(zhHantLocale).partialApplyErrResultGraphemeFusion,
          contains('字位融合'),
        );

        // 3. Reproduce author_proposal_states.updated_at mismatch in AuthorReviewScreen
        final library = await Library.start(temp);
        addTearDown(library.close);
        final docId = makeSyntheticLibrary(library);
        final workId = library.store.works().first['id'] as String;
        createSubmittedProposal(library, docId);
        final svc = AuthorReviewService(library.store);
        svc.migrateAuthorReviewSchema();
        final cs = svc.listChangeSets(workId: workId).single;
        final pid = svc.inspectChangeSet(cs.changeSetId).proposals.single.proposalId;
        svc.applyProposal(
          proposalId: pid,
          requestId: 'apply-hist-test',
        );
        // Tamper updated_at directly to trigger history_projection_mismatch
        library.store.db.execute(
          "UPDATE author_proposal_states SET updated_at='1999-01-01T00:00:00Z' WHERE proposal_id=?",
          [pid],
        );

        for (final (locale, expectedDiag) in [
          (
            enLocale,
            'State projection table for proposal $pid does not match reconstructed event history.',
          ),
          (
            zhHantLocale,
            '提案 $pid 的狀態投影表與事件歷史重建結果不符。',
          ),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              supportedLocales: appSupportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              locale: locale,
              home: AuthorReviewScreen(
                key: ValueKey(('hist', locale)),
                store: library.store,
                workId: workId,
                captureGuiSnapshots: () => const {},
                onAuthorCommitted: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining(expectedDiag), findsOneWidget);
          expect(find.textContaining('状態投影テーブル'), findsNothing);
        }

        await closeWidget(tester);
      },
    );
  });
}
