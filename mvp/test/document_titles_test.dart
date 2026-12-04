import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/document_titles.dart';

void main() {
  test('exact, prefix, substring, duplicates and a bounded candidate list', () {
    final docs = documentTitles([
      {'id': 'folder', 'name': '設定', 'kind': 'folder'},
      {'id': 'first', 'name': '前章ABC', 'parent': 'folder', 'kind': 'document'},
      {'id': 'prefix', 'name': 'ABC続編', 'kind': 'document'},
      {'id': 'other', 'name': 'abc', 'kind': 'document'},
      {
        'id': 'duplicate',
        'name': 'ABC',
        'parent': 'folder',
        'kind': 'document',
      },
      for (var i = 0; i < 140; i++)
        {'id': 'c$i', 'name': '合成章 $i', 'kind': 'document'},
    ]);
    expect(findTitles(docs, ' abc ').map((x) => x.id), [
      'other',
      'duplicate',
      'prefix',
      'first',
    ]);
    expect(findTitles(docs, 'abc').map((x) => x.folder), ['', '設定', '', '設定']);
    expect(findTitles(docs, '合成章'), hasLength(80));
    expect(findTitles(docs, 'なし'), isEmpty);
  });
}
