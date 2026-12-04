import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/recent_edits.dart';

void main() {
  test(
    'records committed edits, groups near changes and bounds the visit trail',
    () {
      final history = RecentEdits();
      final now = DateTime.utc(2026);
      history.changed(
        'a',
        '',
        'か',
        [(start: 0, end: 0, inserted: 'か')],
        caret: 1,
        composing: true,
        record: false,
        time: now,
      );
      expect(history.length, 0);
      history.changed(
        'a',
        'か',
        '仮',
        [(start: 0, end: 1, inserted: '仮')],
        caret: 1,
        composing: false,
        record: true,
        time: now,
      );
      history.changed(
        'a',
        '仮',
        '仮名',
        [(start: 1, end: 1, inserted: '名')],
        caret: 2,
        composing: false,
        record: true,
        time: now.add(const Duration(milliseconds: 100)),
      );
      history.checkpoint();
      expect(history.length, 1);
      expect(history[0]!.position.offset, 2);
      expect(history[0]!.position.matches('仮名'), isTrue);
      history.changed(
        'b',
        '別',
        '別😀',
        [(start: 1, end: 1, inserted: '😀')],
        caret: 3,
        composing: false,
        record: true,
        time: now,
      );
      history.checkpoint();
      expect(history.steps(1), [0, 1]);
      history.cursor = 1;
      expect(history.steps(-1), [0]);
      history.changed(
        'a',
        '仮名',
        '新仮名',
        [(start: 0, end: 0, inserted: '新')],
        caret: 1,
        composing: false,
        record: true,
        time: now.add(const Duration(seconds: 8)),
      );
      history.checkpoint();
      expect(history.steps(1), everyElement(isNotNull));
      expect([
        for (var i = 0; i < history.length; i++) history[i]?.position.document,
      ], isNot(contains('b')));
      expect(history[1]!.position.matches('新仮名'), isTrue);

      for (var i = 0; i < 500; i++) {
        history.changed(
          'd$i',
          '',
          '合成',
          null,
          caret: 2,
          composing: false,
          record: true,
          time: now,
        );
        history.checkpoint();
      }
      expect(history.length, RecentEdits.limit);
      expect(history[0]!.position.document, 'd499');
      expect(history[29]!.position.document, 'd470');
      history.changed(
        'd499',
        '合成',
        '作り直す',
        null,
        caret: 0,
        composing: false,
        record: false,
        time: now,
      );
      history.checkpoint();
      expect(history[0], isNull);
    },
  );
}
