import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';

/// A progress bar that keeps showing *how far* past the goal you are.
///
/// A plain `LinearProgressIndicator` has one look for "exactly on target" and
/// "twice the target": both are a bar filled edge to edge, so the reader
/// cannot tell 61 g of 56 g from 109 g of 65 g. The bar below keeps the goal
/// at a fixed share of its width and paints the overshoot in the space that
/// is left, with a notch on the goal itself saying where the target sits.
///
/// `61 / 56` puts the notch near the right end and leaves a sliver beyond it;
/// `109 / 65` puts the notch a little past halfway and fills the rest. The
/// notch stays put while the overshoot grows, which is what makes the two
/// readable at a glance.
///
/// Under the goal the bar behaves exactly as before: a plain fill from the
/// left, no notch, no second shade. Only the overshoot case looks different,
/// so a bar that is not over cannot start looking alarming.
class GoalProgressBar extends StatelessWidget {
  /// The amount logged. Values at or below zero render an empty track.
  final double value;

  /// The amount the goal asks for. A null, zero or negative goal cannot be
  /// compared against, so the bar falls back to a plain fill at 0 %.
  final double? goal;

  /// The colour of the logged portion: the macro's own hue, the ring's
  /// primary, the error colour for a limit that has been passed.
  final Color color;

  /// Where the overshoot is drawn from. Defaults to a darker, denser shade of
  /// [color] so the excess reads as "more of the same", not a different kind
  /// of value. Callers that already signal excess with the error colour can
  /// leave it alone.
  final Color? overshootColor;

  final double minHeight;

  /// Narrows the overshoot to this many pixels so a one-gram overshoot stays
  /// visible. A proportional sliver for 57 / 56 g is a fraction of a pixel,
  /// which reads as "on target" — the opposite of the truth.
  static const double minOvershootWidth = 5;

  /// The notch's own width. It is painted in the card colour, so it reads as
  /// a gap in the fill rather than a mark on top of it.
  static const double _notchWidth = 2.5;

  const GoalProgressBar({
    super.key,
    required this.value,
    required this.goal,
    required this.color,
    this.overshootColor,
    this.minHeight = 8,
  });

  /// The goal as a share of the drawn width, or null when there is nothing to
  /// compare against.
  ///
  /// While the value is under the goal the drawn width is the goal, so the
  /// goal sits at 100 % and the fill just stops short of it. Once the value
  /// passes the goal the drawn width becomes the value, and the goal's share
  /// shrinks to `goal / value`.
  static double? goalShare(double value, double? goal) {
    if (goal == null || !goal.isFinite || goal <= 0) return null;
    if (!value.isFinite) return null;
    final drawn = value > goal ? value : goal;
    return goal / drawn;
  }

  /// Whether the bar has anything past the goal to show.
  static bool isOver(double value, double? goal) =>
      goal != null && goal > 0 && value > goal;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final track = palette.surfaceMuted;
    final share = goalShare(value, goal);
    final over = isOver(value, goal);
    final radius = BorderRadius.circular(8);

    // Nothing to compare against, or nothing logged: the plain track.
    if (share == null || value <= 0) {
      return ClipRRect(
        borderRadius: radius,
        child: LinearProgressIndicator(
          value: 0,
          minHeight: minHeight,
          backgroundColor: track,
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      );
    }

    if (!over) {
      // The same two boxes the overshoot case draws, in the same order, so
      // the bar is one widget with one geometry rather than two that happen
      // to look alike. Under the goal there is simply no third box and no
      // notch: the fill is the value's share of the goal.
      return ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          height: minHeight,
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: track)),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: constraints.maxWidth * (value / goal!).clamp(0.0, 1.0),
                  child: ColoredBox(color: color),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final excess = overshootColor ??
        Color.alphaBlend(Colors.black.withValues(alpha: 0.28), color);

    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: minHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final goalX = width * share;
            // The notch takes its width from the overshoot, never from the
            // goal, so the goal's position stays true to the proportions.
            final notch = goalX > _notchWidth + minOvershootWidth
                ? _notchWidth
                : 0.0;
            final sliver = width - goalX - notch;
            final excessWidth = sliver < minOvershootWidth && notch > 0
                ? minOvershootWidth
                : (sliver < 0 ? 0.0 : sliver);

            return Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: track)),
                // The logged portion, up to the goal.
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: goalX,
                  child: ColoredBox(color: color),
                ),
                // The overshoot, dimmed so it reads as the excess rather than
                // as more of the goal.
                if (excessWidth > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: excessWidth,
                    child: ColoredBox(color: excess),
                  ),
                // The goal itself, drawn in the card colour so it reads as a
                // gap between the two fills.
                if (notch > 0)
                  Positioned(
                    left: goalX,
                    top: 0,
                    bottom: 0,
                    width: notch,
                    child: ColoredBox(color: palette.surface),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
