import 'package:characters/characters.dart';

enum DecorationStatus { active, needsReview, rangeLost }

/// The range is half-open and uses Flutter's UTF-16 offsets.
typedef ManuscriptEdit = ({int start, int end, String inserted});

Set<int> graphemeBoundaries(String body) {
  var offset = 0;
  return {0, for (final cluster in body.characters) offset += cluster.length};
}

typedef AnchoredRange = ({
  int start,
  int end,
  String anchor,
  DecorationStatus status,
});

AnchoredRange reviewRange(AnchoredRange range) =>
    range.status == DecorationStatus.active
    ? (
        start: range.start,
        end: range.end,
        anchor: range.anchor,
        status: DecorationStatus.needsReview,
      )
    : range;

bool _validRange(int start, int end, Set<int> boundaries) =>
    start < end && boundaries.contains(start) && boundaries.contains(end);

AnchoredRange validateRange(
  String body,
  Set<int> boundaries,
  AnchoredRange range,
) {
  if (range.status == DecorationStatus.active &&
      (!_validRange(range.start, range.end, boundaries) ||
          body.substring(range.start, range.end) != range.anchor)) {
    return reviewRange(range);
  }
  return range;
}

/// A range can move only after an explicit operation reproduces the new text.
AnchoredRange Function(AnchoredRange) rangeTransform(
  String before,
  String after,
  ManuscriptEdit? edit, {
  int? composingStart,
  int? composingEnd,
}) {
  if (edit == null) return reviewRange;
  final oldBoundaries = graphemeBoundaries(before);
  final (:start, :end, :inserted) = edit;
  if (start > end ||
      !oldBoundaries.contains(start) ||
      !oldBoundaries.contains(end) ||
      before.replaceRange(start, end, inserted) != after) {
    return reviewRange;
  }
  final newBoundaries = graphemeBoundaries(after);
  return (range) {
    if (range.status != DecorationStatus.active) return range;
    if (composingStart != null &&
        composingEnd != null &&
        composingStart < composingEnd &&
        range.start < composingEnd &&
        composingStart < range.end) {
      return reviewRange(range);
    }
    final validated = validateRange(before, oldBoundaries, range);
    if (validated.status != DecorationStatus.active) return validated;

    final shift = inserted.length - (end - start);
    var left = range.start;
    var right = range.end;
    if (end <= left) {
      left += shift;
      right += shift;
    } else if (start < right) {
      if (start <= left && right <= end) {
        return (
          start: left,
          end: right,
          anchor: range.anchor,
          status: DecorationStatus.rangeLost,
        );
      }
      if (end > start && inserted.isNotEmpty) return reviewRange(range);
      if (start < left) left = start;
      right = end >= right ? start : right + shift;
    }
    if (!_validRange(left, right, newBoundaries)) return reviewRange(range);
    return (
      start: left,
      end: right,
      anchor: after.substring(left, right),
      status: range.status,
    );
  };
}
