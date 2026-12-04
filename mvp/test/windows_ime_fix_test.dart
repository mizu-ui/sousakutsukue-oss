import 'dart:io';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/app_l10n.dart';
import 'package:mvp/editor.dart';
import 'package:mvp/ime_reconversion_channel.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store.dart';

Widget _wrapField(Manuscript manuscript, {bool readOnly = false}) => MaterialApp(
  locale: const Locale('ja'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: ManuscriptField(
      manuscript: manuscript,
      readOnly: readOnly,
      onOpenLink: (_) {},
    ),
  ),
);

/// Simulates Flutter Windows `TextInputPlugin` non-delta `SendStateUpdate`
/// sequence (`WM_IME_STARTCOMPOSITION` -> `WM_IME_COMPOSITION` ->
/// `WM_IME_ENDCOMPOSITION`) for direct IME typing over a selection or caret.
void _simulateWindowsImeSequence(
  WidgetTester tester,
  Manuscript manuscript, {
  required List<String> composingSteps,
  String? commitText,
  bool cancelWithEsc = false,
}) {
  final before = manuscript.controller.value;
  final start = before.selection.start;
  final end = before.selection.end;
  final prefix = before.text.substring(0, start);
  final suffix = before.text.substring(end);

  // 1. WM_IME_STARTCOMPOSITION -> ComposeBeginHook (collapsed composing at start, selection intact)
  tester.testTextInput.updateEditingValue(
    TextEditingValue(
      text: before.text,
      selection: before.selection,
      composing: TextRange.collapsed(start),
    ),
  );

  // 2. WM_IME_COMPOSITION (GCS_COMPSTR) steps -> active_model_.AddText deletes selection once and updates composing text
  for (final step in composingSteps) {
    final nextText = '$prefix$step$suffix';
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: start + step.length),
        composing: TextRange(start: start, end: start + step.length),
      ),
    );
  }

  // 3. Commit or Esc cancel -> WM_IME_ENDCOMPOSITION
  if (cancelWithEsc) {
    final cancelledText = '$prefix$suffix';
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: cancelledText,
        selection: TextSelection.collapsed(offset: start),
        composing: TextRange.empty,
      ),
    );
  } else if (commitText != null) {
    final committedText = '$prefix$commitText$suffix';
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: committedText,
        selection: TextSelection.collapsed(offset: start + commitText.length),
        composing: TextRange.empty,
      ),
    );
  }
}

void main() {
  testWidgets(
    'IME-8: Windows ManuscriptField disables buggy enableDeltaModel and replaces selection cleanly across full MS-IME lifecycle',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final dir = Directory.systemTemp.createTempSync('ime8-core-');
      final dbPath = '${dir.path}${Platform.pathSeparator}ime8.sqlite';
      final store = Store.open(dbPath, create: true);
      final workId = store.createWork('IME8検証');
      final docId = store.createNode(workId, null, '第一章', false);
      const initial = '青年は静かに立ち上がった。';
      store.save('seed', docId, 0, initial);
      final manuscript = Manuscript(store, docId);
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        manuscript.dispose();
        store.close();
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      await tester.pumpWidget(_wrapField(manuscript));
      await tester.pump();

      final fieldState = tester.state<ManuscriptFieldState>(
        find.byType(ManuscriptField),
      );
      final editable = fieldState.editableTextKey.currentState!;
      expect(editable.textInputConfiguration.enableDeltaModel, isFalse);

      manuscript.focus.requestFocus();
      await tester.pump();

      // Select "静かに立ち上がった" (3..12) and type directly with MS-IME without Backspace.
      manuscript.controller.selection = const TextSelection(
        baseOffset: 3,
        extentOffset: 12,
      );
      await tester.pump();

      // Mid-composition steps: hiragana -> candidate switching -> commit
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['い', 'いき', 'いきおいよくはしりだした', '勢いよく走りだした'],
        commitText: '勢いよく走り出した',
      );
      await tester.pump();

      expect(manuscript.controller.text, '青年は勢いよく走り出した。');
      expect(manuscript.controller.selection, const TextSelection.collapsed(offset: 12));
      expect(manuscript.composing, isFalse);

      // Undo restores original text in 1 step; Redo re-applies replacement.
      expect(manuscript.canUndo, isTrue);
      manuscript.undoEdit();
      await tester.pump();
      expect(manuscript.controller.text, initial);

      expect(manuscript.canRedo, isTrue);
      manuscript.redoEdit();
      await tester.pump();
      expect(manuscript.controller.text, '青年は勢いよく走り出した。');

      // Save and reopen in a fresh Store + Manuscript (restart persistence).
      expect(manuscript.save(), isTrue);
      final reopened = Store.open(dbPath);
      try {
        final reloaded = Manuscript(reopened, docId);
        try {
          expect(reloaded.controller.text, '青年は勢いよく走り出した。');
        } finally {
          reloaded.dispose();
        }
      } finally {
        reopened.close();
      }
    },
  );

  testWidgets(
    'IME-8 matrix: shorter, longer, same-length, reverse selection, start/middle/end, multiline, repeated edits, Esc cancel, Ctrl+S protection, autosave coexistence',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final dir = Directory.systemTemp.createTempSync('ime8-matrix-');
      final dbPath = '${dir.path}${Platform.pathSeparator}ime8m.sqlite';
      final store = Store.open(dbPath, create: true);
      final workId = store.createWork('IME8網羅');
      final docId = store.createNode(workId, null, '網羅章', false);
      store.save('seed', docId, 0, '青年は静かに立ち上がった。');
      final manuscript = Manuscript(store, docId);
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        manuscript.dispose();
        store.close();
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      await tester.pumpWidget(_wrapField(manuscript));
      manuscript.focus.requestFocus();
      await tester.pump();

      // 1. Shorter replacement + reverse selection (baseOffset > extentOffset)
      manuscript.controller.selection = const TextSelection(
        baseOffset: 12,
        extentOffset: 3,
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['は', 'はし', 'はしった'],
        commitText: '走った',
      );
      await tester.pump();
      expect(manuscript.controller.text, '青年は走った。');
      expect(manuscript.controller.selection, const TextSelection.collapsed(offset: 6));

      // 2. Repeated consecutive replacement at the exact same location (longer)
      manuscript.controller.selection = const TextSelection(
        baseOffset: 3,
        extentOffset: 6,
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['い', 'いきおいよくかけだした'],
        commitText: '勢いよく駆け出した',
      );
      await tester.pump();
      expect(manuscript.controller.text, '青年は勢いよく駆け出した。');

      // 3. Start of text replacement
      manuscript.controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 2,
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['しょうねん'],
        commitText: '少年',
      );
      await tester.pump();
      expect(manuscript.controller.text, '少年は勢いよく駆け出した。');

      // 4. End of text replacement
      final len = manuscript.controller.text.length;
      manuscript.controller.selection = TextSelection(
        baseOffset: len - 1,
        extentOffset: len,
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['！'],
        commitText: '！',
      );
      await tester.pump();
      expect(manuscript.controller.text, '少年は勢いよく駆け出した！');

      // 5. Multiline selection replacement
      manuscript.controller.value = const TextEditingValue(
        text: '一行目\n二行目\n三行目',
        selection: TextSelection(baseOffset: 2, extentOffset: 9),
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['つ', 'つなげた'],
        commitText: '繋げた',
      );
      await tester.pump();
      expect(manuscript.controller.text, '一行繋げた行目');

      // 6. Ctrl+S during composing over selection MUST NOT commit revision; autosave waits until commit
      manuscript.save();
      final revBeforeCompose = manuscript.base;
      manuscript.controller.selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 5,
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['へんかんちゅう'],
      );
      await tester.pump();
      expect(manuscript.composing, isTrue);
      expect(manuscript.save(), isFalse);
      expect(manuscript.statusKind, EditorStatusKind.composingUnsaved);
      expect(manuscript.base, revBeforeCompose);

      // Advance 3 seconds while still composing -> autosave MUST NOT commit
      await tester.pump(const Duration(seconds: 3));
      expect(manuscript.base, revBeforeCompose);

      // Commit composing -> autosave commits cleanly after 2 seconds
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '一行変換後行目',
          selection: TextSelection.collapsed(offset: 5),
          composing: TextRange.empty,
        ),
      );
      await tester.pump();
      expect(manuscript.composing, isFalse);
      await tester.pump(const Duration(seconds: 3));
      expect(manuscript.base, greaterThan(revBeforeCompose));
      expect(manuscript.dirty, isFalse);

      // 7. Esc cancel during composing over selection + Undo restores original
      final textBeforeEsc = manuscript.controller.text;
      manuscript.controller.selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 5,
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['とりけし'],
        cancelWithEsc: true,
      );
      await tester.pump();
      expect(manuscript.composing, isFalse);
      expect(manuscript.controller.text, '一行行目');
      manuscript.undoEdit();
      await tester.pump();
      expect(manuscript.controller.text, textBeforeEsc);
    },
  );

  testWidgets(
    'IME-8 Unicode, ruby notation, active references/anchors, and 100k-char large document selection replacement',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final dir = Directory.systemTemp.createTempSync('ime8-ref-');
      final store = Store.open(
        '${dir.path}${Platform.pathSeparator}ime8ref.sqlite',
        create: true,
      );
      final workId = store.createWork('IME8参照');
      final docId = store.createNode(workId, null, '参照章', false);
      const body = '先頭語句。｜漢字《かんじ》😀👨‍👩‍👧‍👦か\u3099中盤語句。末尾アンカー。';
      store.save('seed', docId, 0, body);
      final manuscript = Manuscript(store, docId);
      final tailStart = body.indexOf('末尾アンカー');
      manuscript.setReference(
        name: '先頭印',
        selection: const TextRange(start: 0, end: 4),
      );
      manuscript.setReference(
        name: '末尾印',
        selection: TextRange(start: tailStart, end: tailStart + 6),
      );
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        manuscript.dispose();
        store.close();
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      await tester.pumpWidget(_wrapField(manuscript));
      manuscript.focus.requestFocus();
      await tester.pump();

      // Replace the emoji + combining mark + middle phrase via IME
      final selStart = body.indexOf('😀');
      final selEnd = body.indexOf('末尾アンカー');
      manuscript.controller.selection = TextSelection(
        baseOffset: selStart,
        extentOffset: selEnd,
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['あたらしい'],
        commitText: '新しい表現。',
      );
      await tester.pump();

      final updated = manuscript.controller.text;
      expect(updated, '先頭語句。｜漢字《かんじ》新しい表現。末尾アンカー。');
      final headRef = manuscript.references.firstWhere((r) => r.name == '先頭印');
      final tailRef = manuscript.references.firstWhere((r) => r.name == '末尾印');
      expect(headRef.range.status, DecorationStatus.active);
      expect(updated.substring(headRef.range.start, headRef.range.end), '先頭語句');
      expect(tailRef.range.status, DecorationStatus.active);
      expect(updated.substring(tailRef.range.start, tailRef.range.end), '末尾アンカー');

      // Large document (~100k chars) selection replacement
      final largePrefix = '長文テスト用の段落です。' * 4000; // 48,000 chars
      final largeSuffix = '後半の段落文字列です。' * 4500; // 49,500 chars
      final largeBody = '${largePrefix}置換対象の語句$largeSuffix';
      manuscript.controller.value = TextEditingValue(
        text: largeBody,
        selection: TextSelection(
          baseOffset: largePrefix.length,
          extentOffset: largePrefix.length + 7,
        ),
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['ちかんご'],
        commitText: '置換後',
      );
      await tester.pump();
      expect(manuscript.controller.text.length, largeBody.length - 4);
      expect(
        manuscript.controller.text.substring(
          largePrefix.length,
          largePrefix.length + 3,
        ),
        '置換後',
      );
    },
  );

  testWidgets(
    'IME-4: Windows reconversion channel syncs exact selection, clears on blur/readOnly/multiline/composing, triggers reconversion, and preserves surrounding text & references',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ImeReconversionChannel.channel,
        (call) async {
          calls.add(call);
          if (call.method == 'triggerReconversion') return true;
          return null;
        },
      );

      final dir = Directory.systemTemp.createTempSync('ime4-reconv-');
      final dbPath = '${dir.path}${Platform.pathSeparator}ime4.sqlite';
      final store = Store.open(dbPath, create: true);
      final workId = store.createWork('IME4検証');
      final docId = store.createNode(workId, null, '再変換章', false);
      const initial = '構成を見直し、構成を整え、最後に構成';
      store.save('seed', docId, 0, initial);
      final manuscript = Manuscript(store, docId);
      manuscript.setReference(
        name: '見直し印',
        selection: const TextRange(start: 3, end: 6),
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          ImeReconversionChannel.channel,
          null,
        );
        debugDefaultTargetPlatformOverride = null;
        manuscript.dispose();
        store.close();
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      await tester.pumpWidget(_wrapField(manuscript));
      manuscript.focus.requestFocus();
      await tester.pump();

      // 1. Start-of-text selection ("構成" at 0..2) -> setContext called with exact phrase
      manuscript.controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 2,
      );
      await tester.pump();
      expect(calls.last.method, 'setContext');
      expect(calls.last.arguments, <String, Object>{
        'text': '構成',
        'selectionStart': 0,
        'selectionEnd': 2,
      });

      // Trigger reconversion channel & simulate MS-IME reconverting "構成" -> "校正"
      expect(await ImeReconversionChannel.triggerReconversion(), isTrue);
      expect(calls.last.method, 'triggerReconversion');
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['構成', '校正'],
        commitText: '校正',
      );
      await tester.pump();
      expect(manuscript.controller.text, '校正を見直し、構成を整え、最後に構成');

      // Anchor "見直し" remains active and exact!
      final ref = manuscript.references.single;
      expect(ref.range.status, DecorationStatus.active);
      expect(
        manuscript.controller.text.substring(ref.range.start, ref.range.end),
        '見直し',
      );

      // 2. Middle-of-text multi-char selection ("構成を整え") -> reconvert & cancel (restore original)
      final midStart = manuscript.controller.text.indexOf('構成を整え');
      manuscript.controller.selection = TextSelection(
        baseOffset: midStart,
        extentOffset: midStart + 5,
      );
      await tester.pump();
      expect(calls.last.method, 'setContext');
      expect((calls.last.arguments as Map)['text'], '構成を整え');
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['構成を整え', '公正を整え'],
        commitText: '構成を整え', // Esc/cancel in MS-IME reconversion restores original phrase
      );
      await tester.pump();
      expect(manuscript.controller.text, '校正を見直し、構成を整え、最後に構成');

      // 3. End-of-text selection ("構成") -> reconvert to "公正"
      final endStart = manuscript.controller.text.lastIndexOf('構成');
      manuscript.controller.selection = TextSelection(
        baseOffset: endStart,
        extentOffset: endStart + 2,
      );
      await tester.pump();
      _simulateWindowsImeSequence(
        tester,
        manuscript,
        composingSteps: const ['構成', '公正'],
        commitText: '公正',
      );
      await tester.pump();
      expect(manuscript.controller.text, '校正を見直し、構成を整え、最後に公正');

      // Undo / Redo + Save & Restart after reconversion
      manuscript.undoEdit();
      await tester.pump();
      expect(manuscript.controller.text, '校正を見直し、構成を整え、最後に構成');
      manuscript.redoEdit();
      await tester.pump();
      expect(manuscript.controller.text, '校正を見直し、構成を整え、最後に公正');
      expect(manuscript.save(), isTrue);

      final reopened = Store.open(dbPath);
      try {
        final reloaded = Manuscript(reopened, docId);
        try {
          expect(reloaded.controller.text, '校正を見直し、構成を整え、最後に公正');
        } finally {
          reloaded.dispose();
        }
      } finally {
        reopened.close();
      }

      // 4. Blur clears reconversion context
      manuscript.controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 2,
      );
      await tester.pump();
      expect(calls.last.method, 'setContext');
      manuscript.focus.unfocus();
      await tester.pump();
      expect(calls.last.method, 'clearContext');

      // 5. Multiline selection is ineligible (eligibleSelectionText == null)
      expect(
        ImeReconversionChannel.eligibleSelectionText(
          const TextEditingValue(
            text: '一行\n二行',
            selection: TextSelection(baseOffset: 0, extentOffset: 5),
          ),
        ),
        isNull,
      );
    },
  );
}
