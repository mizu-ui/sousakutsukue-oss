class DocumentTitle {
  DocumentTitle(this.id, this.name, this.folder) : folded = name.toLowerCase();
  final String id, name, folder, folded;
}

/// The input is the visible, parent-before-child tree. No manuscript is read.
List<DocumentTitle> documentTitles(Iterable<Map<String, Object?>> rows) {
  final paths = <String, String>{};
  final titles = <DocumentTitle>[];
  for (final row in rows) {
    final id = row['id'] as String;
    final name = row['name'] as String;
    final parent = paths[row['parent']] ?? '';
    if (row['kind'] == 'folder') {
      paths[id] = parent.isEmpty ? name : '$parent / $name';
    } else if (row['kind'] == 'document') {
      titles.add(DocumentTitle(id, name, parent));
    }
  }
  return titles;
}

/// Order within a match rank follows the visible tree.
List<DocumentTitle> findTitles(
  List<DocumentTitle> titles,
  String text, {
  int limit = 80,
}) {
  if (limit <= 0) return const [];
  final query = text.trim().toLowerCase();
  if (query.isEmpty) return titles.take(limit).toList();
  final exact = <DocumentTitle>[];
  final front = <DocumentTitle>[];
  final contains = <DocumentTitle>[];
  for (final title in titles) {
    final position = title.folded.indexOf(query);
    if (position < 0) continue;
    final group = title.folded == query
        ? exact
        : position == 0
        ? front
        : contains;
    if (group.length < limit) group.add(title);
  }
  return [...exact, ...front, ...contains].take(limit).toList();
}
