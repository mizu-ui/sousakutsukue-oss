import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/manuscript_decoration.dart';
import 'package:mvp/manuscript_notation.dart';

void main() {
  test('全角・半角・漢字省略形と傍点がUTF-16範囲を保持する', () {
    const body = '😀 万魔殿《パンデモニウム》\r\n｜骨刀・鉄錆《こっとう》\n|イデア《理念》「《《それだけは》》」𠮷野《よしの》';
    final spans = parseManuscriptNotation(body);
    expect(spans.map((span) => body.substring(span.start, span.end)), [
      '万魔殿《パンデモニウム》',
      '｜骨刀・鉄錆《こっとう》',
      '|イデア《理念》',
      '《《それだけは》》',
      '𠮷野《よしの》',
    ]);
    expect(spans.map((span) => span.kind), [
      NotationKind.ruby,
      NotationKind.ruby,
      NotationKind.ruby,
      NotationKind.emphasis,
      NotationKind.ruby,
    ]);
    expect(spans.first.start, 3);
    expect(spans.map((span) => span.issue), everyElement(isNull));
  });

  test('合成書記素、異体字セレクタと絵文字の境界をまたがない', () {
    const body = '葛\u{E0100}《かつ》｜👩‍👩‍👧か\u3099《かな》《《😀》》';
    final spans = parseManuscriptNotation(body);
    final boundaries = graphemeBoundaries(body);
    expect(spans, hasLength(3));
    expect(spans.first.kind, NotationKind.ruby);
    for (final span in spans) {
      expect(boundaries, containsAll([span.start, span.end]));
    }
  });

  test('通常の括弧・縦線・他の装飾をそのままにする', () {
    const body = '猫（ねこ） A|B ｜見出し\n「《章題》」 かな《別名》 **強調** <u>傍線</u>';
    expect(parseManuscriptNotation(body), isEmpty);
  });

  test('空指定、入れ子、重複、閉じ忘れをまとめて識別する', () {
    const bodies = {
      '｜《よみ》': NotationIssue.empty,
      '猫《　》': NotationIssue.empty,
      '《《》》': NotationIssue.empty,
      '｜対象《よみ': NotationIssue.unclosed,
      '《《対象': NotationIssue.unclosed,
      '《《外《《内》》外》》': NotationIssue.overlap,
      '《《猫《ねこ》》》': NotationIssue.overlap,
      '｜猫《《ねこ》》': NotationIssue.overlap,
      '》》': NotationIssue.unexpectedClose,
    };
    for (final MapEntry(key: text, value: issue) in bodies.entries) {
      final span = parseManuscriptNotation(text).single;
      expect(span.kind, NotationKind.invalid, reason: text);
      expect(span.issue, issue, reason: text);
      expect(span.start, 0);
      expect(span.end, text.length);
    }
  });

  test('改行をまたがず、空白と句読点の傍点は要確認として保つ', () {
    const body = '《《前\r\n後》》\n《《句 、読点》》';
    final spans = parseManuscriptNotation(body);
    expect(spans.map((span) => body.substring(span.start, span.end)), [
      '《《前',
      '》》',
      '《《句 、読点》》',
    ]);
    expect(spans.map((span) => span.issue), [
      NotationIssue.unclosed,
      NotationIssue.unexpectedClose,
      NotationIssue.emphasisPunctuation,
    ]);
    expect(spans.last.kind, NotationKind.emphasis);
  });

  test('約12万UTF-16単位で位置順と記法の個数を保持する', () {
    final body = List.generate(
      1200,
      (i) => i % 20 == 0 ? '漢字《かんじ》《《強調》》${'架空' * 43}' : '架空' * 50,
    ).join('\n');
    final spans = parseManuscriptNotation(body);
    expect(body.length, inInclusiveRange(118000, 122000));
    expect(spans, hasLength(120));
    expect(spans.last.start, greaterThan(110000));
    for (var i = 1; i < spans.length; i++) {
      expect(spans[i - 1].end, lessThanOrEqualTo(spans[i].start));
    }
  });
}
