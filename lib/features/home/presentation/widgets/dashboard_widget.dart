import 'dart:math' as math;

import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_progress_bar.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_ring.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/kcal_goal_info_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

class DashboardWidget extends StatefulWidget {
  final double totalKcalDaily;
  final double totalKcalLeft;
  final double totalKcalSupplied;
  final double totalKcalBurned;
  final double totalCarbsIntake;
  final double totalFatsIntake;
  final double totalProteinsIntake;
  final double totalCarbsGoal;
  final double totalFatsGoal;
  final double totalProteinsGoal;

  const DashboardWidget({
    super.key,
    required this.totalKcalSupplied,
    required this.totalKcalBurned,
    required this.totalKcalDaily,
    required this.totalKcalLeft,
    required this.totalCarbsIntake,
    required this.totalFatsIntake,
    required this.totalProteinsIntake,
    required this.totalCarbsGoal,
    required this.totalFatsGoal,
    required this.totalProteinsGoal,
  });

  @override
  State<DashboardWidget> createState() => _DashboardWidgetState();
}

class _DashboardWidgetState extends State<DashboardWidget> {
  void _openKcalGoalInfoScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const KcalGoalInfoScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double kcalValue = 0;
    final usesKilojoules = context.watch<EnergyUnitProvider>().usesKilojoules;
    String kcalLabelText = usesKilojoules
        ? '${S.of(context).kjLabel} ${S.of(context).energyLeftLabel}'
        : S.of(context).kcalLeftLabel;

    if (widget.totalKcalLeft > widget.totalKcalDaily) {
      kcalValue = widget.totalKcalDaily;
    } else if (widget.totalKcalLeft < 0) {
      kcalValue = widget.totalKcalLeft.abs();
      kcalLabelText = usesKilojoules
          ? '${S.of(context).kjLabel} ${S.of(context).energyTooMuchLabel}'
          : S.of(context).kcalTooMuchLabel;
    } else {
      kcalValue = widget.totalKcalLeft;
    }

    // The ring's `percent` is the eaten share and is deliberately *not*
    // clamped: `GoalRing` draws the tick at the goal and a dimmer tail past
    // it, which is the whole point of replacing the clamped indicator.
    // Nothing eaten (a goal that has not started) floors at zero; there is
    // no ceiling.
    final daily = widget.totalKcalDaily;
    final gaugePercent = daily > 0
        ? math.max(0.0, (daily - widget.totalKcalLeft) / daily)
        : 0.0;
    final displayValue = usesKilojoules ? UnitCalc.kcalToKj(kcalValue) : kcalValue;
    final displaySupplied = usesKilojoules
        ? UnitCalc.kcalToKj(widget.totalKcalSupplied)
        : widget.totalKcalSupplied;
    final displayBurned = usesKilojoules
        ? UnitCalc.kcalToKj(widget.totalKcalBurned)
        : widget.totalKcalBurned;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    final progressColor = widget.totalKcalLeft < 0
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Dimens.spacing16, Dimens.spacing8, Dimens.spacing16, Dimens.spacing4),
      child: Column(
        children: [
          AppCard(
            padding: const EdgeInsets.fromLTRB(Dimens.spacing24, Dimens.spacing20, Dimens.spacing24, Dimens.spacing24),
            child: Column(
              children: [
                Row(
                  children: [
                    // Two equal halves; each stat pins itself to its card
                    // edge via its own cross-axis alignment. A Spacer next
                    // to loose-fit Flexible children would leave the spare
                    // width at the row end and pull "burned" off the edge.
                    Expanded(
                      child: _MiniStat(
                        icon: Icons.arrow_downward_rounded,
                        value: '${displaySupplied.round()}',
                        label: S.of(context).suppliedLabel,
                        color: palette.proteinColor,
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        icon: Icons.local_fire_department_rounded,
                        value: '${displayBurned.round()}',
                        label: S.of(context).burnedLabel,
                        color: palette.carbsColor,
                        trailing: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Dimens.spacing16),
                Semantics(
                  identifier: 'home-kcal-gauge',
                  label: '${displayValue.round()} $kcalLabelText',
                  hint: S.of(context).settingsKcalGoalInfoLabel,
                  button: true,
                  excludeSemantics: true,
                  // excludeSemantics strips the GestureDetector's semantic
                  // tap action along with the rest of the subtree, so the
                  // node needs its own onTap for screen readers to be able
                  // to activate the button it announces.
                  onTap: _openKcalGoalInfoScreen,
                  // Tapping the gauge opens the calorie-goal transparency
                  // screen, so the central number on the dashboard is one
                  // tap away from its full derivation.
                  child: Tooltip(
                    message: S.of(context).settingsKcalGoalInfoLabel,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _openKcalGoalInfoScreen,
                      // The ring takes the logged share, not the clamped
                      // one: past the goal it keeps drawing, with a tick at
                      // the target and a dimmer tail for the excess, so 109 %
                      // and 170 % stop looking identical.
                      child: GoalRing(
                        percent: gaugePercent,
                        radius: 90,
                        lineWidth: 16,
                        color: progressColor,
                        animationDuration: const Duration(milliseconds: 800),
                        // A cold start, or landing here right after seeding,
                        // must show the real value at once — sweeping up from
                        // 0 % reads as the data being wrong for a beat.
                        animateFromZero: false,
                        center: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedFlipCounter(
                              duration: const Duration(milliseconds: 800),
                              curve: AppMotion.emphasized,
                              value: displayValue.round(),
                              textStyle: textTheme.displaySmall?.copyWith(height: 1),
                            ),
                            const SizedBox(height: 2),
                            Text(kcalLabelText, style: textTheme.bodyMedium?.copyWith(color: palette.textMuted)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Dimens.spacing12),
          Row(
            children: [
              Expanded(
                child: _MacroTile(
                  label: S.of(context).carbsLabel,
                  intake: widget.totalCarbsIntake,
                  goal: widget.totalCarbsGoal,
                  color: palette.carbs,
                  palette: palette,
                ),
              ),
              const SizedBox(width: Dimens.spacing12),
              Expanded(
                child: _MacroTile(
                  label: S.of(context).fatLabel,
                  intake: widget.totalFatsIntake,
                  goal: widget.totalFatsGoal,
                  color: palette.fat,
                  palette: palette,
                ),
              ),
              const SizedBox(width: Dimens.spacing12),
              Expanded(
                child: _MacroTile(
                  label: S.of(context).proteinLabel,
                  intake: widget.totalProteinsIntake,
                  goal: widget.totalProteinsGoal,
                  color: palette.protein,
                  palette: palette,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final bool trailing;

  const _MiniStat({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
    this.trailing = false,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: trailing ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.16), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(height: 6),
        Text(value,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.titleMedium),
        Text(label,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelSmall),
      ],
    );
  }
}

class _MacroTile extends StatelessWidget {
  final String label;
  final double intake;
  final double goal;
  final Color color;
  final AppPalette palette;

  const _MacroTile({
    required this.label,
    required this.intake,
    required this.goal,
    required this.color,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      borderRadius: Dimens.radiusM,
      padding: const EdgeInsets.fromLTRB(Dimens.spacing16, Dimens.spacing16, Dimens.spacing16, Dimens.spacing16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              // Three of these share one Row, so the label has roughly a third
              // of the screen. A long translation (Russian "углеводы", German
              // "Kohlenhydrate") is wider than that and a plain Text wraps
              // mid-word, leaving "углевод" over "ы". AutoSizeText shrinks it
              // to fit on the one line the tile was designed for (AGENTS.md,
              // "Row titles must not overflow").
              Expanded(
                child: AutoSizeText(
                  label,
                  maxLines: 1,
                  minFontSize: 9,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: Dimens.spacing12),
          // Not clamped: a clamped bar paints 61/56 g and 109/65 g the same.
          GoalProgressBar(value: intake, goal: goal, color: color),
          const SizedBox(height: Dimens.spacing12),
          Text(
            '${intake.toInt()}/${goal.toInt()} ${S.of(context).gramUnit}',
            style: textTheme.bodySmall?.copyWith(color: palette.textStrong, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
