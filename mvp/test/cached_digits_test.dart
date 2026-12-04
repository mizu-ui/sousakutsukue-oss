// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/cached_digits.dart';

void main() {
  testWidgets('CachedCountText renders digits individually and exposes full Semantics label', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CachedCountText(count: 1205, suffix: ' 字')),
      ),
    );
    expect(find.bySemanticsLabel('1205 字'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text(' 字'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CachedCountText(count: 0, suffix: ' 字')),
      ),
    );
    expect(find.bySemanticsLabel('0 字'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('CachedCountText keeps left-to-right digit order under RTL', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: CachedCountText(count: 1205, suffix: ' 字')),
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.text('1')).dx,
      lessThan(tester.getTopLeft(find.text('5')).dx),
    );
  });
}
