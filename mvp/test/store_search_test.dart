import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvp/library.dart';
import 'package:mvp/store_search.dart';

void main() {
  test('work search prefers the live buffer and compatible draft and filters trash', () async {
    final path = await Directory.systemTemp.createTemp('stage19-search-');
    final library = await Library.start(path);
    addTearDown(() async {
      library.close();
      await path.delete(recursive: true);
    });
    final store = library.store;
    final work = store.createWork('合成作品', useTemplate: false);
    final other = store.createWork('別作品', useTemplate: false);
    final folder = store.createNode(work, null, '資料', true);
    final good = store.createNode(work, null, '現在の章', false);
    final draft = store.createNode(work, folder, '下書き', false);
    final bad = store.createNode(work, folder, 'ごみ箱', false);
    final buriedFolder = store.createNode(work, null, '削除フォルダ', true);
    final buried = store.createNode(work, buriedFolder, '削除配下', false);
    final outside = store.createNode(other, null, '別作品の章', false);
    for (final id in [good, draft, bad, buried, outside]) {
      store.save('seed-$id', id, 0, '確定稿：語');
    }
    store.keepDraft('draft', draft, 1, '下書き：語語');
    store.trashNode(bad, true);
    store.trashNode(buriedFolder, true);
    final page = await store
        .manuscriptSearch(work, session: (id) => id == good ? '最新：語語語' : null)
        .page('語', cancelled: () => false);
    expect(page!.groups.map((item) => item.hits.first.document.id), {
      good,
      draft,
    });
    expect(
      {
        for (final group in page.groups)
          group.hits.first.document.id: group.documentCount,
      },
      {good: 3, draft: 2},
    );
    expect(store.document(good)['rev'], 1);
    expect(store.document(draft)['rev'], 1);
    expect(store.pendingDraft(draft, 1)?['body'], '下書き：語語');
  });
}
