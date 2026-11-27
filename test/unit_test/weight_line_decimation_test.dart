import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/calc/weight_line_decimation.dart';

/// The weight line keeps its shape when the log outgrows the plot.
///
/// A reading gets one x unit and a dot of radius 3, so a 3650-day "All" window
/// on a phone-width plot puts points 0.08 px apart: the dots merge into a
/// band, the curve becomes 3650 Bézier segments per frame, and what the chart
/// draws stops being a line. The readings are not the problem — nothing needs
/// every one of them to show a trend — so the series is thinned before it is
/// handed over.
///
/// Thinning must preserve the extremes. A chart that drops the highest or
/// lowest reading of an interval is not a smaller chart, it is a different
/// one, and the one thing a weight chart is read for is where the peaks are.
void main() {
  ({DateTime date, double value}) p(int day, double value) =>
      (date: DateTime(2026, 1, 1).add(Duration(days: day)), value: value);

  test('a short series is returned untouched', () {
    final points = [for (var i = 0; i < 10; i++) p(i, 80 + i.toDouble())];

    final out = decimateWeightLine(points, maxPoints: 120);

    expect(out, hasLength(10));
    expect(out.map((e) => e.value), points.map((e) => e.value));
  });

  test('a long series is cut to the budget', () {
    final points = [for (var i = 0; i < 3000; i++) p(i, 80.0)];

    final out = decimateWeightLine(points, maxPoints: 120);

    expect(out.length, lessThanOrEqualTo(120));
    // Still a series, not a sample: enough points to draw a trend.
    expect(out.length, greaterThan(60));
  });

  test('the first and last readings survive', () {
    // The line is drawn between them, and the projection is read off the
    // ends. Losing either moves the whole chart.
    final points = [for (var i = 0; i < 3000; i++) p(i, 80.0 + i % 7)];
    points[0] = p(0, 70.0);
    points[2999] = p(2999, 99.0);

    final out = decimateWeightLine(points, maxPoints: 120);

    expect(out.first.value, 70.0);
    expect(out.last.value, 99.0);
  });

  test('the highest and lowest readings survive', () {
    // The reason this is not every-nth-point: the peak of a weight chart is
    // the one reading nobody may lose. Here the extremes sit at odd indices
    // that a stride would step over.
    final points = [for (var i = 0; i < 3000; i++) p(i, 80.0)];
    points[1234] = p(1234, 95.0);
    points[2345] = p(2345, 65.0);

    final out = decimateWeightLine(points, maxPoints: 120);

    expect(out.map((e) => e.value), contains(95.0));
    expect(out.map((e) => e.value), contains(65.0));
  });

  test('the output stays in date order', () {
    // The stroke is drawn in x order; a bucket that emits its max before the
    // reading that precedes it doubles the line back on itself.
    final points = [for (var i = 0; i < 3000; i++) p(i, 80.0 + (i % 13))];

    final out = decimateWeightLine(points, maxPoints: 120);

    for (var i = 1; i < out.length; i++) {
      expect(
        out[i].date.isAfter(out[i - 1].date),
        isTrue,
        reason: 'point $i is not after ${i - 1}',
      );
    }
  });

  test('the shape is kept, not just the count', () {
    // A trend that rises then falls must still rise then fall. Averaging a
    // bucket and calling it a point would flatten the peak, which is what
    // this asserts against: the thinned line's peak must be the real peak.
    final points = [
      for (var i = 0; i < 2000; i++)
        p(i, i < 1000 ? 70.0 + i * 0.02 : 90.0 - (i - 1000) * 0.02),
    ];

    final out = decimateWeightLine(points, maxPoints: 100);
    final peak = out.map((e) => e.value).reduce((a, b) => a > b ? a : b);

    expect(peak, closeTo(90.0, 0.5));
    // And the turn happens in the middle, not at an end.
    final peakAt = out.indexWhere((e) => e.value == peak);
    expect(peakAt, greaterThan(out.length ~/ 4));
    expect(peakAt, lessThan(out.length * 3 ~/ 4));
  });

  test('an empty series stays empty', () {
    expect(decimateWeightLine(const [], maxPoints: 120), isEmpty);
  });

  test('a single point is not dropped', () {
    expect(decimateWeightLine([p(0, 80)], maxPoints: 120), hasLength(1));
  });
}
