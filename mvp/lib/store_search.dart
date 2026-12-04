import 'manuscript_search.dart';
import 'store.dart';

extension StoreSearch on Store {
  /// The same visible tree used by the editor, including ancestor filtering.
  List<Map<String, Object?>> visibleManuscriptNodes(String work) {
    if (!works().any((row) => row['id'] == work && row['deleted'] == 0)) {
      return const [];
    }
    final children = <String?, List<Map<String, Object?>>>{};
    for (final row in nodes(work)) {
      children.putIfAbsent(row['parent'] as String?, () => []).add(row);
    }
    final result = <Map<String, Object?>>[];
    final visited = <String>{};
    void visit(String? parent) {
      for (final row in children[parent] ?? const []) {
        if (row['deleted'] != 0 || !visited.add(row['id'] as String)) continue;
        result.add(row);
        if (row['kind'] == 'folder') visit(row['id'] as String);
      }
    }

    visit(null);
    return result;
  }

  String? searchableBody(
    String work,
    String id, {
    String? Function(String id)? session,
  }) {
    if (references.locate(id)?.node['work'] != work) return null;
    final open = session?.call(id);
    if (open != null) return open;
    final saved = document(id);
    final draft = pendingDraft(id, saved['rev'] as int);
    return (draft?['body'] ?? saved['body']) as String? ?? '';
  }

  ManuscriptSearch manuscriptSearch(
    String work, {
    String? Function(String id)? session,
  }) => ManuscriptSearch(
    work,
    [
      for (final node in visibleManuscriptNodes(work))
        if (node['kind'] == 'document')
          (id: node['id'] as String, title: node['name'] as String),
    ],
    (id) {
      final body = searchableBody(work, id, session: session);
      return body == null
          ? null
          : (body: body, version: searchFingerprint(body));
    },
  );
}
