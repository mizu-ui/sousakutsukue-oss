import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/manuscript_search.dart';

void main() {
  test(
    'literal restart points and UTF-16 offsets include notation and newlines',
    () {
      const body = '😀猫《ねこ》\r\n《《語》》🐱猫《ねこ》\r\n';
      expect(documentSearchOffsets(body, '猫《ねこ》\r\n'), [2, 16]);
      expect(documentSearchOffsets(body, '🐱'), [14]);
      expect(documentSearchOffsets(body, 'なし'), isEmpty);
      expect(documentSearchOffsets('aaaaa', 'aa'), [0, 2]);
    },
  );

  test(
    'bounded pages report exact per-document counts and reject stale hits',
    () async {
      final documents = List.generate(106, (i) => (id: 'd$i', title: '章$i'));
      final text = List.filled(11, '${'文' * 280}語😀').join();
      final fingerprint = searchFingerprint(text);
      final search = ManuscriptSearch(
        '合成作品',
        documents,
        (_) => (body: text, version: fingerprint),
      );
      var page = await search.page('語😀', limit: 17, cancelled: () => false);
      var count = 0;
      while (page != null) {
        for (final group in page.groups) {
          expect(group.documentCount, 11);
          for (final hit in group.hits) {
            expect(hit.work, '合成作品');
            expect(hit.match, '語😀');
            expect(hit.range.end - hit.range.start, 3);
            expect(
              stillMatches(hit, (body: text, version: fingerprint)),
              isTrue,
            );
            expect(
              stillMatches(hit, (body: '${text}追加', version: 'new')),
              isFalse,
            );
            count++;
          }
        }
        final cursor = page.next;
        if (cursor == null) break;
        page = await search.page(
          '語😀',
          start: cursor,
          limit: 17,
          cancelled: () => false,
        );
      }
      expect(count, 1166);
      expect(await search.page('語😀', cancelled: () => true), isNull);
    },
  );
}
