import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_progress_bar.dart';

/// The bar is the whole point of the widget, so the tests assert the geometry
/// rather than "a bar is present": where the goal notch lands, how wide the
/// overshoot is, and that a one-gram excess still shows.
Widget _wrap(Widget child, {double width = 400}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );
}

/// The bars actually painted, in the order the widget draws them: the track,
/// then the fill up to the goal, then the overshoot, then the notch.
///
/// Scoped to the bar's own subtree: `Material` paints a full-screen
/// `ColoredBox` of its own, so an unscoped search returns it first and every
/// index below lands on the wrong box.
List<Rect> _rects(WidgetTester tester) {
  final bar = find.byType(GoalProgressBar);
  return tester
      .widgetList<ColoredBox>(
        find.descendant(of: bar, matching: find.byType(ColoredBox)),
      )
      .map((box) => tester.getRect(find.byWidget(box)))
      .toList();
}

void main() {
  group('goalShare', () {
    test('under the goal the drawn width is the goal, so it fills 100 %', () {
      expect(GoalProgressBar.goalShare(30, 60), 1.0);
    });

    test('past the goal the drawn width is the value, so the goal shrinks', () {
      // 65 of 109 is the reported "strong overshoot" case.
      expect(GoalProgressBar.goalShare(109, 65), closeTo(65 / 109, 1e-9));
      // 56 of 61 is "just over".
      expect(GoalProgressBar.goalShare(61, 56), closeTo(56 / 61, 1e-9));
    });

    test('a goal that cannot be compared against yields no share', () {
      expect(GoalProgressBar.goalShare(10, null), isNull);
      expect(GoalProgressBar.goalShare(10, 0), isNull);
      expect(GoalProgressBar.goalShare(10, -5), isNull);
    });
  });

  group('isOver', () {
    test('only when the value strictly exceeds a usable goal', () {
      expect(GoalProgressBar.isOver(61, 56), isTrue);
      expect(GoalProgressBar.isOver(56, 56), isFalse);
      expect(GoalProgressBar.isOver(55, 56), isFalse);
      expect(GoalProgressBar.isOver(10, null), isFalse);
      expect(GoalProgressBar.isOver(10, 0), isFalse);
    });
  });

  testWidgets('just over the goal: the overshoot is a thin sliver past a '
      'notch near the right end', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalProgressBar(value: 61, goal: 56, color: Colors.green),
    ));

    final rects = _rects(tester);
    // track, fill, overshoot, notch
    expect(rects, hasLength(4));

    final fill = rects[1];
    final overshoot = rects[2];
    final notch = rects[3];

    expect(
      fill.width,
      closeTo(400 * 56 / 61, 0.5),
      reason: 'the goal sits at 56/61 of the width',
    );
    expect(notch.width, greaterThan(0), reason: 'the goal is marked');
    expect(
      overshoot.width,
      closeTo(400 - fill.width - notch.width, 0.5),
      reason: 'what is left past the notch is the excess',
    );
    expect(
      overshoot.width,
      lessThan(40),
      reason: 'a five-gram excess must not look like a doubling',
    );
  });

  testWidgets('strongly over the goal: the notch sits past halfway and the '
      'excess fills the rest', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalProgressBar(value: 109, goal: 65, color: Colors.green),
    ));

    final rects = _rects(tester);
    final fill = rects[1];
    final overshoot = rects[2];

    expect(fill.width, closeTo(400 * 65 / 109, 0.5));
    expect(
      overshoot.width,
      greaterThan(fill.width * 0.5),
      reason: '109 of 65 is a large excess, and the bar must say so',
    );
  });

  testWidgets('a one-gram excess keeps a visible sliver instead of a '
      'fraction of a pixel', (tester) async {
    // 57 of 56 proportional is 400 - 400*56/57 = 7 px before the notch takes
    // its share; the floor is what keeps it readable.
    await tester.pumpWidget(_wrap(
      const GoalProgressBar(value: 57, goal: 56, color: Colors.green),
    ));

    final overshoot = _rects(tester)[2];
    expect(
      overshoot.width,
      greaterThanOrEqualTo(GoalProgressBar.minOvershootWidth),
      reason: 'an excess that is invisible reads as "on target", which is '
          'the opposite of the truth',
    );
  });

  testWidgets('at or under the goal the bar is a plain fill with no notch and '
      'no second shade', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalProgressBar(value: 30, goal: 60, color: Colors.green),
    ));

    // Only the track and the fill: no overshoot, no notch.
    expect(_rects(tester), hasLength(2));
  });

  testWidgets('exactly on the goal is not an overshoot', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalProgressBar(value: 60, goal: 60, color: Colors.green),
    ));

    expect(_rects(tester), hasLength(2));
    expect(GoalProgressBar.isOver(60, 60), isFalse);
  });

  testWidgets('nothing logged renders an empty track', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalProgressBar(value: 0, goal: 60, color: Colors.green),
    ));

    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0);
  });

  testWidgets('a usable goal with a null value does not throw', (tester) async {
    await tester.pumpWidget(_wrap(
      const GoalProgressBar(value: 10, goal: null, color: Colors.green),
    ));

    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0);
  });
}
