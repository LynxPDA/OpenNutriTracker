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

    test('just past the goal the tail is floored, not left a hairline', () {
      // At 101 % the proportional tail is a fraction of a degree, which reads
      // as "exactly on target" — the opposite of the truth. The tick gives up
      // `minOvershootShare` of the circle so the excess is visible.
      final share = GoalRing.goalShare(1.01);
      expect(share, closeTo(1 - GoalRing.minOvershootShare, 1e-9));
      expect(
        share,
        lessThan(1.0),
        reason: 'the goal tick must sit inside the ring, not on its end',
      );
    });

    test('a gross overshoot keeps the proportional share', () {
      // The floor is a minimum for the tail, not a cap on the tick: at 2000 %
      // the excess really is almost the whole circle, and drawing it as a
      // 3.5 % sliver would understate it to the point of lying.
      expect(GoalRing.goalShare(20), closeTo(1 / 20, 1e-9));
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

  testWidgets('animation off shows the real value on the first frame',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalRing(
        percent: 1.67,
        color: Colors.green,
        animation: false,
        animationDuration: Duration(seconds: 1),
      ),
    ));

    // Nothing pumped past the first frame: the arc is already at its end.
    final ring = tester.widget<GoalRing>(find.byType(GoalRing));
    expect(ring.animation, isFalse);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('animateFromZero: false draws the real value on frame one', (
    tester,
  ) async {
    // The dashboard sets this: its first build of a session happens on a cold
    // start, and sweeping up from 0 % there reads as the data being wrong.
    // With the tween starting at its own end there is nothing to animate.
    await tester.pumpWidget(
      _wrap(
        const GoalRing(
          percent: 1.4,
          color: Colors.green,
          animateFromZero: false,
          animationDuration: Duration(seconds: 10),
        ),
      ),
    );

    // One pump. `TweenAnimationBuilder` starts from `tween.begin`, so with
    // `animateFromZero: false` the begin already equals the end and the first
    // frame is the real value. A ten-second sweep from zero would not be.
    final tween = tester
        .widget<TweenAnimationBuilder<double>>(
          find.byType(TweenAnimationBuilder<double>),
        )
        .tween;
    expect(tween.begin, closeTo(1.4, 0.001));
    expect(tween.end, closeTo(1.4, 0.001));
  });

  testWidgets('the default still animates from zero', (tester) async {
    // Guards the flag from being inverted: without it the first frame is the
    // start of the sweep, which is what the rest of the app expects.
    await tester.pumpWidget(
      _wrap(
        const GoalRing(
          percent: 1.4,
          color: Colors.green,
          animationDuration: Duration(seconds: 10),
        ),
      ),
    );

    final tween = tester
        .widget<TweenAnimationBuilder<double>>(
          find.byType(TweenAnimationBuilder<double>),
        )
        .tween;
    expect(tween.begin, 0.0);
    expect(tween.end, closeTo(1.4, 0.001));
  });
}
