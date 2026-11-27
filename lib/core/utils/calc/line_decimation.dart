/// Thins a dense series to a number of points a phone-width plot can draw,
/// keeping the shape the eye would have seen.
///
/// Every chart on the Trends page puts one point on each calendar day of the
/// window, and the "All" chip stretches that window to the data's span — up to
/// 3650 days. A plot is a few hundred pixels wide, so a long window put the
/// points a fraction of a pixel apart: the dots merged into a solid band and
/// the curve became thousands of Bézier segments per frame.
///
/// Two rules live here because two kinds of series need opposite treatment:
///
/// * A measurement that wanders ([decimateLine], largest-triangle) — weight,
///   tracked daily. Its shape *is* the information, and a reading that stands
///   out from its neighbours is the thing the chart is read for.
/// * A count that repeats weekly ([decimateLineMean]) — calories, water,
///   grams. These have no outlier worth protecting on a multi-year window;
///   what matters is the level the series sits at.
///
/// An every-nth-point sample would be cheapest of all and is wrong for both:
/// on a weekly series it aliases the seven-day rhythm into a slow beat that
/// looks like a trend, and on a measurement it steps over the peaks.
library;

/// One point of a line in chart space.
///
/// [x] is the pixel-independent axis position (a day index, not a date, so
/// the same code serves a date axis and an index axis) and [y] is the plotted
/// value in the chart's own unit.
typedef LinePoint = ({double x, double y});

/// [points] thinned to at most [maxPoints] entries by largest-triangle
/// (LTTB), sorted by [LinePoint.x].
///
/// For a series where a single reading can matter — daily weight. Each bucket
/// keeps the one point that forms the largest triangle with its two kept
/// neighbours, which is the point that most changes the line's shape. That
/// preserves peaks, troughs and turns while emitting one point per bucket, so
/// the stroke follows the real readings instead of alternating between them.
///
/// The alternative, keeping each bucket's minimum *and* maximum, sounds
/// stricter but draws worse: two points per bucket make the stroke zigzag at
/// the bucket frequency, and a noisy three-year weight log came out as a
/// regular sawtooth that no scale had. One point per bucket cannot do that.
///
/// Returns the input unchanged when it is already short enough, which is every
/// ordinary window — 7, 30 or 90 days.
List<LinePoint> decimateLine(
  List<LinePoint> points, {
  required int maxPoints,
}) {
  assert(maxPoints >= 4, 'a line needs a few points to be a line');
  if (points.length <= maxPoints) return points;

  // Every point is given the same share of the budget, corners included: the
  // first and last are pinned so the stroke spans the whole plot.
  final bucketSize = (points.length - 2) / (maxPoints - 2);
  final out = <LinePoint>[points.first];

  var a = 0; // index of the last point kept
  for (var b = 0; b < maxPoints - 2; b++) {
    // The bucket this step chooses from, and the average of the *next* bucket,
    // which is the triangle's far vertex: picking the point that is furthest
    // from the line to the next bucket's centre is what keeps the shape.
    final from = ((b + 0) * bucketSize).floor() + 1;
    final to = ((b + 1) * bucketSize).floor() + 1;
    final nextFrom = to;
    final nextTo = (b + 2 == maxPoints - 2)
        ? points.length
        : (((b + 2) * bucketSize).floor() + 1).clamp(0, points.length);

    var avgX = 0.0;
    var avgY = 0.0;
    final nextCount = nextTo - nextFrom;
    if (nextCount > 0) {
      for (var i = nextFrom; i < nextTo; i++) {
        avgX += points[i].x;
        avgY += points[i].y;
      }
      avgX /= nextCount;
      avgY /= nextCount;
    } else {
      // No next bucket (last step): aim at the final point instead.
      avgX = points.last.x;
      avgY = points.last.y;
    }

    var best = -1.0;
    var bestAt = from.clamp(0, points.length - 1);
    for (var i = from; i < to && i < points.length; i++) {
      // Twice the triangle area, which is enough to rank by.
      final area = ((points[a].x - avgX) * (points[i].y - points[a].y) -
              (points[a].x - points[i].x) * (avgY - points[a].y))
          .abs();
      if (area > best) {
        best = area;
        bestAt = i;
      }
    }
    out.add(points[bestAt]);
    a = bestAt;
  }

  out.add(points.last);
  return out;
}

/// [decimateLine] for a weekly-periodic count series — calories, water,
/// grams per macro.
///
/// These cannot use the min/max rule. Those series repeat on a weekly cycle,
/// so every bucket contains both a peak and a trough; emitting both makes the
/// stroke alternate up and down at the bucket frequency, and a three-year
/// window drew a comb instead of a trend. Averaging each bucket keeps the
/// level the series actually sits at and does not alias the rhythm.
///
/// What the averaging gives up — a single very high day — is not lost from the
/// page: the card's y scale is built from the raw series, so the outlying day
/// still sets the top of the plot, and the tooltip still reads the real values
/// on a short window. Weighing the series against min/max instead would keep
/// one day's height and lose the shape of three years.
List<LinePoint> decimateLineMean(
  List<LinePoint> points, {
  required int maxPoints,
}) {
  assert(maxPoints >= 4, 'a line needs a few points to be a line');
  if (points.length <= maxPoints) return points;

  final buckets = maxPoints;
  final out = <LinePoint>[];
  for (var b = 0; b < buckets; b++) {
    final start = (b * points.length) ~/ buckets;
    final end = ((b + 1) * points.length) ~/ buckets;
    if (start >= end) continue;

    var sumY = 0.0;
    var sumX = 0.0;
    for (var i = start; i < end; i++) {
      sumX += points[i].x;
      sumY += points[i].y;
    }
    final n = end - start;
    // x is the bucket's mean position, not its first: the stroke then sits at
    // the centre of the days it summarises instead of a day early.
    out.add((x: sumX / n, y: sumY / n));
  }

  if (out.first.x != points.first.x) out[0] = points.first;
  if (out.last.x != points.last.x) out[out.length - 1] = points.last;
  return out;
}
