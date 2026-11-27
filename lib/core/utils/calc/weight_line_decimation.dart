/// Weight-specific entry point to [decimateLine].
///
/// The weight chart was the first to need this and the rule it needs — keep
/// every peak and trough — turned out to be the same for calories, water and
/// macros. The mechanism lives in `line_decimation.dart`; this file keeps the
/// weight call sites reading in the vocabulary they were written in.
library;

import 'package:opennutritracker/core/utils/calc/line_decimation.dart';

export 'package:opennutritracker/core/utils/calc/line_decimation.dart'
    show LinePoint, decimateLine;

/// One reading on the weight line: a calendar day and its value in the
/// chart's unit.
typedef WeightLinePoint = ({DateTime date, double value});

/// [points] thinned to at most [maxPoints] entries, sorted by date.
List<WeightLinePoint> decimateWeightLine(
  List<WeightLinePoint> points, {
  required int maxPoints,
}) {
  if (points.length <= maxPoints) return points;
  final thinned = decimateLine(
    [for (final p in points) (x: p.date.microsecondsSinceEpoch.toDouble(), y: p.value)],
    maxPoints: maxPoints,
  );
  // The dates round-trip exactly: x is the epoch value the point arrived
  // with, so it maps back to the same instant without a tolerance.
  return [
    for (final p in thinned)
      (
        date: DateTime.fromMicrosecondsSinceEpoch(p.x.round()),
        value: p.y,
      ),
  ];
}
