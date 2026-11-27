import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/calc/line_decimation.dart';

/// A flat series of [n] points at y = 100, which has no interesting extremes
/// and so lets a test isolate the thinning rule itself.
List<LinePoint> flat(int n) => [for (var i = 0; i < n; i++) (x: i.toDouble(), y: 100)];

void main() {
  group('the generic thinning rule', () {
    test('a series inside the budget is returned as it came', () {
      // Ordinary windows — a week, a month, a quarter — must not be touched:
      // the chart draws them faithfully and pixels are not ours to trade.
      final points = flat(90);
      expect(decimateLine(points, maxPoints: 120), same(points));
    });

    test('a long series comes back under the budget', () {
      final out = decimateLine(flat(3650), maxPoints: 120);
      expect(out.length, lessThanOrEqualTo(120));
      // Half the budget is the floor: each bucket contributes two points.
      expect(out.length, greaterThan(60));
    });

    test('both ends survive, so the stroke spans the full plot', () {
      final points = [for (var i = 0; i < 3000; i++) (x: i.toDouble(), y: 100.0)];
      // Put recognisable extremes at the very ends so a dropped end shows up.
      points[0] = (x: 0, y: 42);
      points[2999] = (x: 2999, y: 42);
      final out = decimateLine(points, maxPoints: 120);
      expect(out.first, (x: 0.0, y: 42.0));
      expect(out.last, (x: 2999.0, y: 42.0));
    });

    test('the highest and lowest readings survive at odd indices', () {
      // Deliberately misplaced extremes: a stride sample would likely miss
      // them, and the peak is the one point a trend chart is read for.
      final points = [for (var i = 0; i < 3000; i++) (x: i.toDouble(), y: 70.0)];
      points[1237] = (x: 1237, y: 95.0);
      points[2111] = (x: 2111, y: 65.0);

      final out = decimateLine(points, maxPoints: 120);
      final ys = out.map((p) => p.y);

      expect(ys, contains(95.0));
      expect(ys, contains(65.0));
    });

    test('the output stays in ascending x order', () {
      // The stroke is drawn in list order; an out-of-order pair makes the line
      // double back over itself, which reads as a spike that never happened.
      final points = [
        for (var i = 0; i < 2000; i++) (x: i.toDouble(), y: (i % 97).toDouble()),
      ];
      final out = decimateLine(points, maxPoints: 120);
      for (var i = 1; i < out.length; i++) {
        expect(out[i].x, greaterThan(out[i - 1].x));
      }
    });

    test('a rise-then-fall peak keeps the turn near where it was', () {
      // A mountain: up to 90 at the midpoint, then back down. Thinning must
      // not flatten it or move the summit out to the edges.
      final points = <LinePoint>[
        for (var i = 0; i < 3000; i++)
          (x: i.toDouble(), y: i <= 1500 ? 60 + i / 50 : 60 + (3000 - i) / 50),
      ];
      final peak = points.reduce((a, b) => a.y >= b.y ? a : b);
      expect(peak.y, closeTo(90.0, 0.01));

      final out = decimateLine(points, maxPoints: 120);
      final keptPeak = out.reduce((a, b) => a.y >= b.y ? a : b);

      expect(keptPeak.y, closeTo(90.0, 0.5));
      // The summit must land in the middle half, not at an edge.
      expect(keptPeak.x, greaterThan(3000 * 0.25));
      expect(keptPeak.x, lessThan(3000 * 0.75));
    });

    test('an empty series stays empty', () {
      expect(decimateLine(const [], maxPoints: 120), isEmpty);
    });

    test('a single point is not dropped', () {
      // One reading is still a reading — the chart shows it as a lone dot.
      final one = [(x: 0.0, y: 81.5)];
      expect(decimateLine(one, maxPoints: 120), one);
    });

    test('a series of exactly the budget is untouched', () {
      final points = flat(120);
      expect(decimateLine(points, maxPoints: 120), same(points));
    });

    test('a series one past the budget is thinned', () {
      final out = decimateLine(flat(121), maxPoints: 120);
      expect(out.length, lessThanOrEqualTo(120));
    });

    test('a bucket of equal values contributes one point, not two', () {
      // A flat window has no interior extreme to report; emitting the same
      // index twice would put two points at the same x.
      final out = decimateLine(flat(3000), maxPoints: 120);
      final xs = out.map((p) => p.x).toList();
      expect(xs.toSet().length, xs.length);
    });
  });
}
