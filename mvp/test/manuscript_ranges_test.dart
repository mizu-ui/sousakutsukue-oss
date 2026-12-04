import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/manuscript_decoration.dart';

void main() {
  const body = '前神性後';
  const AnchoredRange range = (
    start: 1,
    end: 3,
    anchor: '神性',
    status: DecorationStatus.active,
  );
  AnchoredRange track(int start, int end, String inserted) => rangeTransform(
    body,
    body.replaceRange(start, end, inserted),
    (start: start, end: end, inserted: inserted),
  )(range);

  test('内部参照の前、中、後への挿入を追従する', () {
    final before = track(0, 0, '😀');
    expect((before.start, before.end, before.anchor), (3, 5, '神性'));
    final inside = track(2, 2, 'の');
    expect((inside.start, inside.end, inside.anchor), (1, 4, '神の性'));
    expect(track(3, 3, '！'), range);
  });

  test('削除・置換後に確実に追える範囲だけを維持する', () {
    final partial = track(1, 2, '');
    expect((partial.start, partial.end, partial.anchor), (1, 2, '性'));
    expect(track(1, 3, '').status, DecorationStatus.rangeLost);
    expect(track(1, 3, '神性').status, DecorationStatus.rangeLost);
    expect(track(2, 3, '話').status, DecorationStatus.needsReview);
  });

  test('同一文字列から参照先を推測しない', () {
    const AnchoredRange first = (
      start: 0,
      end: 1,
      anchor: '猫',
      status: DecorationStatus.active,
    );
    expect(
      rangeTransform('猫猫', '猫', null)(first).status,
      DecorationStatus.needsReview,
    );
    expect(
      rangeTransform('猫猫', '猫', (start: 0, end: 1, inserted: ''))(first).status,
      DecorationStatus.rangeLost,
    );
    expect(
      rangeTransform('猫猫', '猫', (start: 1, end: 2, inserted: ''))(first),
      first,
    );
  });

  test('Unicode境界と操作証拠の不一致を要確認とする', () {
    expect(graphemeBoundaries('😀か\u3099\r\n'), {0, 2, 4, 6});
    expect(track(3, 3, '\u3099').status, DecorationStatus.needsReview);
    expect(
      rangeTransform(body, '別の本文', (start: 0, end: 0, inserted: '字'))(range)
          .status,
      DecorationStatus.needsReview,
    );
    expect(
      validateRange('前新語後', graphemeBoundaries('前新語後'), range).status,
      DecorationStatus.needsReview,
    );
  });

  test('長文の同一語句を区別し、消えた参照と残る参照を区別する', () {
    const offset = 100001;
    final text = '文' * offset + '神性と神性';
    final after = text.replaceRange(offset, offset + 2, '');
    final transform = rangeTransform(text, after, (
      start: offset,
      end: offset + 2,
      inserted: '',
    ));
    final first = transform((
      start: offset,
      end: offset + 2,
      anchor: '神性',
      status: DecorationStatus.active,
    ));
    final second = transform((
      start: offset + 3,
      end: offset + 5,
      anchor: '神性',
      status: DecorationStatus.active,
    ));
    expect(first.status, DecorationStatus.rangeLost);
    expect((second.start, second.anchor), (offset + 1, '神性'));
    expect(after.substring(0, offset), text.substring(0, offset));
  });
}
