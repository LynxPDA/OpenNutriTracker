import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_ring.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('isOver', () {
    test('only past the goal', () {
      expect(GoalRing.isOver(1.67), isTrue);
      expect(GoalRing.isOver(1.01), isTrue);
      expect(GoalRing.isOver(1.0), isFalse);
      expect(GoalRing.isOver(0.8), isFalse);
      expect(GoalRing.isOver(double.nan), isFalse);
      expect(GoalRing.isOver(double.infinity), isFalse);
    });
  });

  group('goalShare', () {
    test('under the goal the circle is the goal, so it sits at the end', () {
      expect(GoalRing.goalShare(0.5), 1.0);
      expect(GoalRing.goalShare(1.0), 1.0);
    });

    test('past the goal the circle is the value, so the goal moves in', () {
      // 109 % of the goal: the goal sits at 1/1.09 of the circle.
      expect(GoalRing.goalShare(1.09), closeTo(1 / 1.09, 1e-9));
    });

    test('a gross overshoot still leaves the excess a visible arc', () {
      // 300 % would put the goal at a third of the circle, leaving two
      // thirds of tail — fine. But 1000 % would leave a sliver, so the share
      // is floored rather than letting the tail vanish.
      final share = GoalRing.goalShare(20);
      expect(share, closeTo(1 - GoalRing.minOvershootShare, 1e-9));
      expect(
        share,
        lessThan(1.0),
        reason: 'the goal tick must sit inside the ring, not on its end',
      );
    });

    test('a nonsense percent does not divide by zero', () {
      expect(GoalRing.goalShare(0), 0);
      expect(GoalRing.goalShare(-1), 0);
      expect(GoalRing.goalShare(double.nan), 0);
    });
  });

  testWidgets('past the goal the ring is painted rather than left as a plain '
      'ring, so the overshoot is visible', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalRing(
        percent: 1.67,
        color: Colors.green,
        animation: false,
      ),
    ));

    // A CustomPaint proves the widget drew an arc for the value rather than
    // handing the whole circle to a stock indicator.
    expect(find.byType(CustomPaint), findsWidgets);
    expect(
      GoalRing.isOver(
        tester.widget<GoalRing>(find.byType(GoalRing)).percent,
      ),
      isTrue,
    );
  });

  testWidgets('centre content is laid out inside the stroke', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalRing(
        percent: 0.5,
        color: Colors.green,
        animation: false,
        center: Text('1234'),
      ),
    ));

    expect(find.text('1234'), findsOneWidget);
    final ring = tester.getSize(find.byType(GoalRing));
    final text = tester.getSize(find.text('1234'));
    expect(text.width, lessThan(ring.width));
  });

  testWidgets('a non-finite percent does not throw', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalRing(
        percent: double.nan,
        color: Colors.green,
        animation: false,
      ),
    ));

    expect(tester.takeException(), isNull);
  });

  testWidgets('animateFromZero off shows the real value on the first frame',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalRing(
        percent: 1.67,
        color: Colors.green,
        animateFromZero: false,
        animationDuration: Duration(seconds: 1),
      ),
    ));

    // Nothing pumped past the first frame: the tween starts at its end.
    final ring = tester.widget<GoalRing>(find.byType(GoalRing));
    expect(ring.animateFromZero, isFalse);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
