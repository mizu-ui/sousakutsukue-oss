import 'dart:io';

import 'package:mvp/library.dart';
import 'package:mvp/store.dart';

Future<void> main(List<String> args) async {
  final [operation, root, point, marker, source] = args;
  void checkpoint(LibraryWritePoint at) {
    if (at.name != point) return;
    File(marker).writeAsStringSync('$pid', flush: true);
    sleep(const Duration(minutes: 2));
  }

  final library = operation == 'catalog'
      ? await Library.recoverCatalog(
          Directory(root),
          source,
          checkpoint: checkpoint,
        )
      : await Library.start(Directory(root), checkpoint: checkpoint);
  try {
    if (operation == 'switch') await library.open(source);
    if (operation == 'restore') await library.restore(File(source));
  } finally {
    library.close();
  }
}
