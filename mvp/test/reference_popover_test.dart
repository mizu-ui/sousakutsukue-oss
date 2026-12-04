import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/backlinks_button.dart';
import 'package:mvp/library.dart';
import 'package:mvp/main.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_field.dart';
import 'package:mvp/store.dart';

void main() {
  testWidgets(
    'Android touch list jumps to the precise source in a narrow layout',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 710);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final temp = Directory.systemTemp.createTempSync(
        'novel-reference-touch-',
      );
      final library = await Library.start(temp);
      final store = library.store;
      final work = store.createWork('作品', useTemplate: false);
      final from = store.createNode(work, null, '本文の文書', false);
      final to = store.createNode(work, null, '設定の文書', false);
      store.save(
        'source',
        from,
        0,
        '一つ目と二つ目',
        manuscriptReferences: [
          (
            id: 'ref',
            name: null,
            target: (document: to, anchor: null, project: null),
            range: (
              start: 4,
              end: 7,
              anchor: '二つ目',
              status: DecorationStatus.active,
            ),
          ),
        ],
      );
      store.setSetting('work', work);
      store.setSetting('document', to);
      await tester.pumpWidget(NovelApp(library));
      try {
        await tester.tap(find.text('参照元 1件'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byKey(const ValueKey('backlinks-popover')), findsNothing);
        await tester.tap(find.text('作品 / 本文の文書'));
        await tester.pumpAndSettle();
        final manuscript = tester
            .widget<ManuscriptField>(find.byType(ManuscriptField))
            .manuscript;
        expect(manuscript.id, from);
        expect(manuscript.revealedRange?.start, 4);
        expect(manuscript.revealedRange?.anchor, '二つ目');
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        temp.deleteSync(recursive: true);
      }
    },
  );

  testWidgets(
    'hover popup stays on-screen when its trigger is at the bottom right',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(370, 390);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final temp = Directory.systemTemp.createTempSync('novel-reference-edge-');
      final store = Store.open(
        File.fromUri(temp.uri.resolve('test.db')).path,
        create: true,
      );
      final work = store.createWork('作品', useTemplate: false);
      final doc = store.createNode(work, null, '設定', false);
      final from = store.createNode(work, null, '本文', false);
      store.save(
        'source',
        from,
        0,
        '猫',
        manuscriptReferences: [
          (
            id: 'edge',
            name: null,
            target: (document: doc, anchor: null, project: null),
            range: (
              start: 0,
              end: 1,
              anchor: '猫',
              status: DecorationStatus.active,
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.windows),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomRight,
              child: BacklinksButton(
                store: store,
                document: doc,
                anchors: const [],
                onJump: (_) {},
                enabled: true,
              ),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      try {
        final trigger = find.text('参照元 1件');
        await mouse.addPointer(location: tester.getCenter(trigger));
        await tester.pump(const Duration(milliseconds: 280));
        await tester.pumpAndSettle();
        final popup = find.byKey(const ValueKey('backlinks-popover'));
        final rect = tester.getRect(popup);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(370));
        expect(rect.bottom, lessThan(tester.getTopLeft(trigger).dy));
        await mouse.moveTo(tester.getCenter(find.text('作品 / 本文')));
        await tester.pump(const Duration(milliseconds: 600));
        expect(popup, findsOneWidget);
        await mouse.moveTo(const Offset(5, 5));
        await tester.pump(const Duration(milliseconds: 300));
        expect(popup, findsNothing);
      } finally {
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox.shrink());
        store.close();
        temp.deleteSync(recursive: true);
      }
    },
  );
}
