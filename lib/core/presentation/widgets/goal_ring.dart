import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';

/// A ring that keeps showing *how far* past the goal you are, the way
/// `GoalProgressBar` does for a straight bar.
///
/// A filled ring says "on target" and "well past target" the same way: the
/// stroke closes and stops. Here the whole circle stands for the logged
/// amount, the goal becomes a tick inside it, and the part past the tick is
/// drawn dimmer — so 109 % of the goal and 170 % of it look different.
///
/// Under the goal the drawing is the familiar one: a single arc from the top,
/// ending where the value ends, with no tick and no second shade.
class GoalRing extends StatelessWidget {
  /// The value as a multiple of the goal. `1.0` is exactly on target, `1.67`
  /// is 109 of 65.
  final double percent;

  final double radius;
  final double lineWidth;

  /// The colour of the portion up to the goal.
  final Color color;

  /// The colour of the overshoot past the goal. Defaults to [color] at a
  /// lower opacity, so the tail reads as "past the goal" rather than as a
  /// value on some other scale.
  final Color? overshootColor;

  final Widget? center;
  final bool animation;
  final Duration animationDuration;
  final Curve curve;

  /// Draw the first frame at its real value instead of growing it from zero.
  ///
  /// The dashboard needs this. Its first build in a session comes after a
  /// cold start or straight off seeding/onboarding, and a ring that sweeps
  /// up from 0 % then reads as the data being wrong for a beat rather than
  /// as a nice reveal. Rebuilds after that (logging a meal) still animate,
  /// because there the change is real and worth showing.
  final bool animateFromZero;

  /// The smallest arc the overshoot may take, as a share of the circle.
  ///
  /// At 101 % the proportional tail is a sliver of a degree, which reads as
  /// "exactly on target" — the opposite of the truth. The goal tick gives up
  /// this much of the circle so the tail always has something to show.
  static const double minOvershootShare = 0.035;

  const GoalRing({
    super.key,
    required this.percent,
    required this.color,
    this.radius = 90,
    this.lineWidth = 16,
    this.overshootColor,
    this.center,
    this.animation = true,
    this.animationDuration = const Duration(milliseconds: 800),
    this.curve = AppMotion.emphasized,
    this.animateFromZero = true,
  });

  /// Whether the value is past the goal.
  static bool isOver(double percent) => percent.isFinite && percent > 1;

  /// Where the goal sits on the circle, as a share of the full turn.
  ///
  /// Under the goal the circle stands for the goal, so it is at 1.0. Past the
  /// goal the circle stands for the value, so it shrinks to `1 / percent` —
  /// the same arithmetic as `GoalProgressBar.goalShare`.
  static double goalShare(double percent) {
    if (!percent.isFinite || percent <= 0) return 0;
    if (percent <= 1) return 1;
    // The tick moves in as the overshoot grows, which shrinks the tail. A
    // gross overshoot would shrink it to a hairline, so past the point where
    // the tail is the smallest readable arc the tick stops moving in: the
    // tail may be longer than proportional, never shorter.
    final exact = 1 / percent;
    // The tail is what is left past the tick. Too short and the overshoot
    // stops reading as one, so the tail is what gets the floor.
    final tail = 1 - exact;
    return tail < minOvershootShare ? 1 - minOvershootShare : exact;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final size = radius * 2;
    final excess = overshootColor ?? color.withValues(alpha: 0.42);
    final target = percent.isFinite && percent > 0 ? percent : 0.0;

    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder(
        // Starting at `target` draws the first frame at its real value: with
        // no change to animate, the tween settles immediately. Later frames
        // animate from whatever is on screen, which is the behaviour a
        // rebuild after logging a meal should have.
        tween: Tween(begin: animateFromZero ? 0.0 : target, end: target),
        duration: animation ? animationDuration : Duration.zero,
        curve: curve,
        builder: (context, value, _) {
          return CustomPaint(
            painter: _GoalRingPainter(
              percent: value.toDouble(),
              trackColor: palette.surfaceMuted,
              // The tick is cut in the card colour, so it reads as a gap in
              // the stroke rather than a mark on top of it.
              tickColor: palette.surface,
              color: color,
              overshootColor: excess,
              lineWidth: lineWidth,
            ),
            child: center == null
                ? null
                : Center(
                    child: SizedBox(
                      // The centre content has to sit inside the stroke.
                      width: size - lineWidth * 2,
                      child: FittedBox(fit: BoxFit.scaleDown, child: center),
                    ),
                  ),
          );
        },
      ),
    );
  }
}

class _GoalRingPainter extends CustomPainter {
  final double percent;
  final Color trackColor;
  final Color tickColor;
  final Color color;
  final Color overshootColor;
  final double lineWidth;

  const _GoalRingPainter({
    required this.percent,
    required this.trackColor,
    required this.tickColor,
    required this.color,
    required this.overshootColor,
    required this.lineWidth,
  });

  // Straight up, clockwise: the arc the app already drew.
  static const double _start = -math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final arcRect = (Offset.zero & size).deflate(lineWidth / 2);
    final over = GoalRing.isOver(percent);
    final tickShare = GoalRing.goalShare(percent);

    // Under the goal the arc is the share of the goal reached; past it the
    // arc is the goal itself, with the excess drawn after it.
    final arcShare = over ? tickShare : (percent.isFinite ? percent : 0.0);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = lineWidth
      ..strokeCap = StrokeCap.butt
      ..color = trackColor;
    canvas.drawArc(arcRect, 0, math.pi * 2, false, track);

    if (arcShare > 0) {
      final fill = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = lineWidth
        ..strokeCap = over ? StrokeCap.butt : StrokeCap.round
        ..color = color;
      canvas.drawArc(arcRect, _start, math.pi * 2 * arcShare, false, fill);
    }

    if (!over) return;

    final tailShare = 1 - tickShare;
    final tail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = lineWidth
      ..strokeCap = StrokeCap.butt
      ..color = overshootColor;
    canvas.drawArc(
      arcRect,
      _start + math.pi * 2 * tickShare,
      math.pi * 2 * tailShare,
      false,
      tail,
    );

    // The goal tick, cut across the stroke at the angle the goal closes on.
    final angle = _start + math.pi * 2 * tickShare;
    final centre = size.center(Offset.zero);
    final outerRadius = arcRect.width / 2;
    final direction = Offset(math.cos(angle), math.sin(angle));
    final tick = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.butt
      ..color = tickColor;
    canvas.drawLine(
      centre + direction * (outerRadius - lineWidth),
      centre + direction * outerRadius,
      tick,
    );
  }

  @override
  bool shouldRepaint(_GoalRingPainter old) =>
      old.percent != percent ||
      old.color != color ||
      old.overshootColor != overshootColor ||
      old.trackColor != trackColor ||
      old.tickColor != tickColor ||
      old.lineWidth != lineWidth;
}
