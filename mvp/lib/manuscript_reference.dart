import 'manuscript_decoration.dart';

typedef ReferenceTarget = ({String document, String? anchor, String? project});

typedef ManuscriptReference = ({
  String id,
  String? name,
  ReferenceTarget? target,
  AnchoredRange range,
});

ManuscriptReference withReferenceRange(
  ManuscriptReference reference,
  AnchoredRange range,
) => (
  id: reference.id,
  name: reference.name,
  target: reference.target,
  range: range,
);

List<ManuscriptReference> validateReferences(
  String body,
  List<ManuscriptReference> references,
) {
  if (references.isEmpty) return references;
  final boundaries = graphemeBoundaries(body);
  return [
    for (final reference in references)
      withReferenceRange(
        reference,
        validateRange(body, boundaries, reference.range),
      ),
  ];
}

typedef Backlink = ({
  String document,
  String? project,
  String documentName,
  String workName,
  ManuscriptReference link,
  String excerpt,
});
