import 'dart:io';

import 'package:mvp/author_review_service.dart';
import 'package:mvp/store.dart';

/// Isolated child process helper for Stage 24 abrupt-termination recovery tests.
///
/// Usage:
///   dart run tool/stage24_crash_helper.dart <before_commit|after_commit> <dbPath> <reqPrefix> <proposalId1> [proposalId2...]
void main(List<String> args) {
  if (args.length < 4) {
    stderr.writeln('Invalid arguments');
    exit(2);
  }
  final mode = args[0];
  final dbPath = args[1];
  final reqPrefix = args[2];
  final proposalIds = args.sublist(3);

  final store = Store.open(dbPath);
  final svc = AuthorReviewService(store);

  if (mode == 'before_commit') {
    svc.applyChangeSetBatch(
      proposalIds: proposalIds,
      requestIdPrefix: reqPrefix,
      onBeforeCommit: () {
        stdout.writeln('CRASH_POINT:before_commit');
        exit(42);
      },
    );
  } else if (mode == 'after_commit') {
    svc.applyChangeSetBatch(
      proposalIds: proposalIds,
      requestIdPrefix: reqPrefix,
    );
    stdout.writeln('CRASH_POINT:after_commit');
    exit(43);
  } else {
    stderr.writeln('Unknown mode: $mode');
    exit(2);
  }
}
