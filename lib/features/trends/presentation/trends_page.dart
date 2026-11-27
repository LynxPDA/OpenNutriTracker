import 'package:auto_size_text/auto_size_text.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_weight_log_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/goal_progress_bar.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/line_decimation.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/set_weight_dialog.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/weight_trend_chart.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';
import 'package:opennutritracker/generated/l10n.dart';

class TrendsPage extends StatefulWidget {
  const TrendsPage({super.key});

  @override
  State<TrendsPage> createState() => _TrendsPageState();
}

class _TrendsPageState extends State<TrendsPage> {
  // The bloc is a GetIt singleton, so provide it by value rather than letting
  // BlocProvider close it on dispose. Settings holds the same instance and
  // pokes it with LoadTrendsEvent when the body-weight unit changes.
  final TrendsBloc _trendsBloc = locator<TrendsBloc>();

  @override
  void initState() {
    super.initState();
    _trendsBloc.add(const LoadTrendsEvent());
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<TrendsBloc>.value(
      value: _trendsBloc,
      child: const _TrendsView(),
    );
  }
}

class _TrendsView extends StatelessWidget {
  const _TrendsView();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    return BlocBuilder<TrendsBloc, TrendsState>(
      builder: (context, state) {
        if (state is! TrendsLoaded) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            Dimens.spacing16,
            Dimens.spacing8,
            Dimens.spacing16,
            Dimens.spacing32,
          ),
          children: [
            _StreakCard(
              days: state.days,
              priorWeek: state.priorWeek,
              rangeDays: state.windowDays,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            _RangeSelector(rangeDays: state.rangeDays),
            const SizedBox(height: Dimens.spacing16),
            // Weight first: it is the line the user reads as progress, and
            // the calories and macros below it explain the day it moved (#8).
            _WeightCard(
              entries: state.weight,
              bodyWeightUnit: state.bodyWeightUnit,
              targetWeightKg: state.targetWeightKg,
              rangeDays: state.windowDays,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            _CaloriesTrendCard(
              days: state.days,
              rangeDays: state.windowDays,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            _MacrosTrendChartCard(
              days: state.days,
              rangeDays: state.windowDays,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            _MacrosTrendCard(
              days: state.days,
              rangeDays: state.windowDays,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            if (state.showWaterTracking)
              _WaterTrendCard(
                waterByDay: state.waterByDay,
                goalMl: state.waterGoalMl,
                rangeDays: state.windowDays,
                palette: palette,
                usesImperialUnits: state.usesImperialFoodUnits,
              ),
          ],
        );
      },
    );
  }
}

class _RangeSelector extends StatelessWidget {
  final int rangeDays;
  const _RangeSelector({required this.rangeDays});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        identifier: 'trends-range-selector',
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: 7, label: Text('7d')),
            const ButtonSegment(value: 30, label: Text('30d')),
            const ButtonSegment(value: 90, label: Text('90d')),
            // 0 is the "All" sentinel; the bloc resolves it to the full span.
            ButtonSegment(value: 0, label: Text(S.of(context).allItemsLabel)),
          ],
          selected: {rangeDays},
          onSelectionChanged: (s) => context.read<TrendsBloc>().add(
            LoadTrendsEvent(rangeDays: s.first),
          ),
        ),
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  final List<TrackedDayEntity> days;
  final List<TrackedDayEntity> priorWeek;
  final int rangeDays;
  final AppPalette palette;
  const _StreakCard({
    required this.days,
    required this.priorWeek,
    required this.rangeDays,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final errorColor = Theme.of(context).colorScheme.error;
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final windowStart = DateTime(
      today.year,
      today.month,
      today.day - (rangeDays - 1),
    );
    final weekEnd = today;
    final weekStart = weekEnd.subtract(const Duration(days: 6));

    bool onTrack(TrackedDayEntity d) =>
        d.getCalendarDayRatingColor(context) != errorColor;

    final onTrackDays = <DateTime>{
      for (final d in days)
        if (onTrack(d)) DateTime(d.day.year, d.day.month, d.day.day),
    };
    final stats = streakStats(onTrackDays, windowStart, today);

    // Week-over-week on-track delta (this week vs the prior week).
    // Suppress the chip when the prior week is empty — a new user with
    // no baseline would otherwise see a large green delta against 0.
    final priorOnTrack = priorWeek.where(onTrack).toList();
    final thisWeek = onTrackDays
        .where(
          (day) =>
              day.isAfter(weekStart.subtract(const Duration(days: 1))) &&
              day.isBefore(weekEnd.add(const Duration(days: 1))),
        )
        .length;
    final delta = priorOnTrack.isNotEmpty ? thisWeek - priorOnTrack.length : 0;

    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(Dimens.spacing12),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.local_fire_department_rounded,
              color: accent,
              size: 28,
            ),
          ),
          const SizedBox(width: Dimens.spacing16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${stats.current}', style: text.headlineSmall),
                Text(
                  S.of(context).trendsDayStreakLabel,
                  style: text.bodyMedium?.copyWith(color: palette.textMuted),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (delta != 0) ...[
                _WeekDeltaChip(delta: delta, palette: palette),
                const SizedBox(height: 6),
              ],
              Text(
                '${S.of(context).trendsBestStreakLabel} ${stats.longest}',
                style: text.bodySmall?.copyWith(color: palette.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Week-over-week change in on-track days, shown as a coloured arrow + number
/// (locale-neutral — no wording needed).
class _WeekDeltaChip extends StatelessWidget {
  final int delta;
  final AppPalette palette;
  const _WeekDeltaChip({required this.delta, required this.palette});

  @override
  Widget build(BuildContext context) {
    final up = delta > 0;
    final color = up ? palette.proteinColor : palette.fatColor;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.spacing12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: Dimens.borderRadiusS,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 2),
          Text(
            '${delta.abs()}',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// Points a Trends line may carry into the plot.
///
/// "All" resolves to the whole span of the data — up to 3650 days — while the
/// chart is ~350 px wide, so a long window spends whole days on a fraction of
/// a pixel: the line thickens into a band and fl_chart builds thousands of
/// Bézier segments per frame. 120 is the budget the weight chart already uses
/// and is still four or five points per drawn centimetre.
const int _maxTrendPoints = 120;

/// [spots] thinned for the plot, keeping the first and last x.
///
/// Calorie, water and macro series repeat weekly, so they go through
/// `decimateLineMean`: a min/max rule would keep each bucket's peak *and*
/// trough and draw the seven-day rhythm as a comb. The y scale must still be
/// built from the *unthinned* series — an averaged bucket sits below the
/// window's real peak, and a scale derived from it would clip the peak off the
/// top of the card.
List<FlSpot> _thinForPlot(List<FlSpot> spots) {
  if (spots.length <= _maxTrendPoints) return spots;
  return [
    for (final p in decimateLineMean(
      [for (final s in spots) (x: s.x, y: s.y)],
      maxPoints: _maxTrendPoints,
    ))
      FlSpot(p.x, p.y),
  ];
}

class _CaloriesTrendCard extends StatelessWidget {
  final List<TrackedDayEntity> days;
  final int rangeDays;
  final AppPalette palette;
  const _CaloriesTrendCard({
    required this.days,
    required this.rangeDays,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final accent = Theme.of(context).colorScheme.primary;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final byDay = {
      for (final d in days) DateTime(d.day.year, d.day.month, d.day.day): d,
    };
    // Full per-day series across the window; missing days contribute 0 tracked.
    // Values are converted to the user's energy unit up front (#1362), so the
    // plotted line, the goal reference and the tooltip all read in kcal or kJ.
    final spots = <FlSpot>[];
    final goals = <double>[];
    for (int i = 0; i < rangeDays; i++) {
      final day = today.subtract(Duration(days: rangeDays - 1 - i));
      final d = byDay[DateTime(day.year, day.month, day.day)];
      final tracked = d?.caloriesTracked ?? 0;
      spots.add(FlSpot(i.toDouble(), EnergyDisplay.convert(context, tracked)));
      if (d != null && d.calorieGoal > 0) {
        goals.add(EnergyDisplay.convert(context, d.calorieGoal));
      }
    }
    final avgGoal = goals.isEmpty
        ? 0.0
        : goals.reduce((a, b) => a + b) / goals.length;
    // The scale is built from the untinned series: a decimated bucket averages
    // its days, so an outlying day would fall off the top of the card.
    final maxTracked = spots.fold<double>(0, (m, s) => s.y > m ? s.y : m);
    final maxY =
        [maxTracked, avgGoal].reduce((a, b) => a > b ? a : b) * 1.15 + 1;

    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(S.of(context).trendsCaloriesLabel, style: text.titleMedium),
          const SizedBox(height: Dimens.spacing20),
          Semantics(
            label: S.of(context).trendsCaloriesLabel,
            child: SizedBox(
              height: 140,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: (rangeDays - 1).toDouble(),
                  minY: 0,
                  maxY: maxY,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (spots) => [
                        for (final s in spots)
                          LineTooltipItem(
                            s.y.toInt().toString(),
                            text.labelMedium ?? const TextStyle(),
                          ),
                      ],
                    ),
                  ),
                  // Dashed average-goal reference: the line above/below it reads
                  // as days over / under goal at a glance.
                  extraLinesData: avgGoal <= 0
                      ? const ExtraLinesData()
                      : ExtraLinesData(
                          horizontalLines: [
                            HorizontalLine(
                              y: avgGoal,
                              color: palette.textMuted,
                              strokeWidth: 1.2,
                              dashArray: const [6, 4],
                            ),
                          ],
                        ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: _thinForPlot(spots),
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: accent,
                      barWidth: 3,
                      dotData: FlDotData(show: rangeDays <= 7),
                      belowBarData: BarAreaData(
                        show: true,
                        color: accent.withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WaterTrendCard extends StatelessWidget {
  final Map<DateTime, int> waterByDay;
  final int goalMl;
  final int rangeDays;
  final AppPalette palette;
  final bool usesImperialUnits;
  const _WaterTrendCard({
    required this.waterByDay,
    required this.goalMl,
    required this.rangeDays,
    required this.palette,
    this.usesImperialUnits = false,
  });

  // #1306: plot, label and tooltip in fl oz with imperial food units, the way
  // the calorie card follows the energy unit (#1362).
  double _toUnit(num ml) =>
      usesImperialUnits ? UnitCalc.mlToFlOz(ml.toDouble()) : ml.toDouble();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = palette.proteinColor;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final spots = <FlSpot>[];
    var sum = 0;
    var loggedDays = 0;
    for (int i = 0; i < rangeDays; i++) {
      final day = today.subtract(Duration(days: rangeDays - 1 - i));
      final ml = waterByDay[DateTime(day.year, day.month, day.day)] ?? 0;
      spots.add(FlSpot(i.toDouble(), _toUnit(ml)));
      if (ml > 0) {
        sum += ml;
        loggedDays++;
      }
    }
    // Averaged over the days that have water logged, for the same reason
    // the macros are: an unlogged day is not a 0 ml day, and dividing by the
    // whole window made one day of water read as almost nothing.
    final avgMl = loggedDays == 0 ? 0 : (sum / loggedDays).round();
    final goal = _toUnit(goalMl);
    // Untinned, for the reason the calorie card gives.
    final maxWater = spots.fold<double>(0, (m, s) => s.y > m ? s.y : m);
    final maxY = [maxWater, goal].reduce((a, b) => a > b ? a : b) * 1.15 + 1;

    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AutoSizeText(
                  S.of(context).trendsWaterLabel,
                  style: text.titleMedium,
                  maxLines: 1,
                  minFontSize: 12,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                usesImperialUnits
                    ? S
                          .of(context)
                          .waterChipLabelFlOz(
                            _toUnit(avgMl).round(),
                            goal.round(),
                          )
                    : S.of(context).waterChipLabel(avgMl, goalMl),
                style: text.bodySmall?.copyWith(
                  color: palette.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: Dimens.spacing20),
          Semantics(
            label: S.of(context).trendsWaterLabel,
            child: SizedBox(
              height: 140,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: (rangeDays - 1).toDouble(),
                  minY: 0,
                  maxY: maxY,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (spots) => [
                        for (final s in spots)
                          LineTooltipItem(
                            s.y.round().toString(),
                            text.labelMedium ?? const TextStyle(),
                          ),
                      ],
                    ),
                  ),
                  extraLinesData: goalMl <= 0
                      ? const ExtraLinesData()
                      : ExtraLinesData(
                          horizontalLines: [
                            HorizontalLine(
                              y: goal,
                              color: palette.textMuted,
                              strokeWidth: 1.2,
                              dashArray: const [6, 4],
                            ),
                          ],
                        ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: _thinForPlot(spots),
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: color,
                      barWidth: 3,
                      dotData: FlDotData(show: rangeDays <= 7),
                      belowBarData: BarAreaData(
                        show: true,
                        color: color.withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Daily carbs, fat and protein across the window, one line each.
///
/// Deliberately without goal lines: the user asked for the shape of the
/// intake, not a second pass at "did I hit it" — the card below carries the
/// target comparison as bars. Three lines share one axis, so the scale is
/// grams for all three; a per-nutrient axis would make them incomparable.
class _MacrosTrendChartCard extends StatelessWidget {
  final List<TrackedDayEntity> days;
  final int rangeDays;
  final AppPalette palette;

  const _MacrosTrendChartCard({
    required this.days,
    required this.rangeDays,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final byDay = {
      for (final d in days) DateTime(d.day.year, d.day.month, d.day.day): d,
    };

    // Same per-day series as the calorie chart: a day the window covers but
    // nothing was logged plots at zero, so a gap reads as a gap rather than
    // pulling the neighbouring points together.
    final carbs = <FlSpot>[];
    final fat = <FlSpot>[];
    final protein = <FlSpot>[];
    for (int i = 0; i < rangeDays; i++) {
      final day = today.subtract(Duration(days: rangeDays - 1 - i));
      final d = byDay[DateTime(day.year, day.month, day.day)];
      final x = i.toDouble();
      carbs.add(FlSpot(x, d?.carbsTracked ?? 0));
      fat.add(FlSpot(x, d?.fatTracked ?? 0));
      protein.add(FlSpot(x, d?.proteinTracked ?? 0));
    }

    // Untinned, for the reason the calorie card gives.
    final maxTracked = [
      ...carbs,
      ...fat,
      ...protein,
    ].fold<double>(0, (m, s) => s.y > m ? s.y : m);
    // A window in which nothing was logged would give maxY 0, which the chart
    // divides by; one gram keeps the axis valid and the lines flat on it.
    final maxY = maxTracked * 1.15 + 1;

    LineChartBarData bar(List<FlSpot> series, Color color) =>
        LineChartBarData(
          spots: _thinForPlot(series),
          isCurved: true,
          preventCurveOverShooting: true,
          color: color,
          barWidth: 2.5,
          dotData: FlDotData(show: rangeDays <= 7),
        );

    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(S.of(context).trendsMacrosLabel, style: text.titleMedium),
          const SizedBox(height: Dimens.spacing12),
          // A legend, because three unlabelled coloured lines cannot be told
          // apart by anyone who has not memorised the palette.
          Wrap(
            spacing: Dimens.spacing16,
            runSpacing: Dimens.spacing4,
            children: [
              _MacrosLegendDot(
                label: S.of(context).carbsLabel,
                color: palette.carbs,
              ),
              _MacrosLegendDot(
                label: S.of(context).fatLabel,
                color: palette.fat,
              ),
              _MacrosLegendDot(
                label: S.of(context).proteinLabel,
                color: palette.protein,
              ),
            ],
          ),
          const SizedBox(height: Dimens.spacing16),
          Semantics(
            label: S.of(context).trendsMacrosLabel,
            child: SizedBox(
              height: 140,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: (rangeDays - 1).toDouble(),
                  minY: 0,
                  maxY: maxY,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (touched) => [
                        for (final s in touched)
                          LineTooltipItem(
                            '${s.y.toInt()} ${S.of(context).gramUnit}',
                            text.labelMedium ?? const TextStyle(),
                          ),
                      ],
                    ),
                  ),
                  lineBarsData: [
                    bar(carbs, palette.carbs),
                    bar(fat, palette.fat),
                    bar(protein, palette.protein),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One entry of the macro chart's legend.
class _MacrosLegendDot extends StatelessWidget {
  final String label;
  final Color color;

  const _MacrosLegendDot({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _MacrosTrendCard extends StatelessWidget {
  final List<TrackedDayEntity> days;
  final AppPalette palette;
  final int rangeDays;
  const _MacrosTrendCard({
    required this.days,
    required this.palette,
    required this.rangeDays,
  });

  /// Mean across the days that actually logged this nutrient, not across
  /// the whole window.
  ///
  /// A day with nothing logged is not a day of zero intake — it is a day
  /// with no answer — and counting it as one dragged the average down by
  /// however much of the window went unlogged: one day of 115 g protein in
  /// a 30-day window read "4 g/day", which looks like a crash diet rather
  /// than a single logged day.
  ///
  /// A row that exists but tracks zero is left out too. It is what a day
  /// keeps when its last entry is deleted, so counting it would put the
  /// same zero back in through a different door.
  double _avg(Iterable<double?> values) {
    final present = values.whereType<double>().where((v) => v > 0).toList();
    if (present.isEmpty) return 0;
    return present.reduce((a, b) => a + b) / present.length;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final rows = [
      (
        S.of(context).carbsLabel,
        _avg(days.map((d) => d.carbsTracked)),
        _avg(days.map((d) => d.carbsGoal)),
        palette.carbs,
      ),
      (
        S.of(context).fatLabel,
        _avg(days.map((d) => d.fatTracked)),
        _avg(days.map((d) => d.fatGoal)),
        palette.fat,
      ),
      (
        S.of(context).proteinLabel,
        _avg(days.map((d) => d.proteinTracked)),
        _avg(days.map((d) => d.proteinGoal)),
        palette.protein,
      ),
    ];
    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Average intake vs goal over the window — daily-average macros.
          Text(S.of(context).trendsDailyAverageLabel, style: text.titleMedium),
          const SizedBox(height: Dimens.spacing16),
          for (final (label, intake, goal, color) in rows) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: text.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: Dimens.spacing8),
                Text(
                  '${intake.toInt()} / ${goal.toInt()} ${S.of(context).gramUnit}',
                  style: text.bodySmall?.copyWith(
                    color: palette.textStrong,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GoalProgressBar(value: intake, goal: goal, color: color),
            const SizedBox(height: Dimens.spacing16),
          ],
        ],
      ),
    );
  }
}

class _WeightCard extends StatelessWidget {
  final List<WeightLogEntity> entries;
  final BodyWeightUnit bodyWeightUnit;
  final double? targetWeightKg;
  final int rangeDays;
  final AppPalette palette;
  const _WeightCard({
    required this.entries,
    required this.bodyWeightUnit,
    required this.targetWeightKg,
    required this.rangeDays,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final projection = weightProjection([
      for (final e in entries) (date: e.date, kg: e.weightKg),
    ], targetWeightKg);
    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AutoSizeText(
                  S.of(context).weightHistoryWeightLabel,
                  style: text.titleMedium,
                  maxLines: 1,
                  minFontSize: 12,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Semantics(
                identifier: 'trends-log-weight',
                // Tight bounds: without this the node inherits the whole
                // card's box (the container gotcha) and coordinate taps miss.
                container: true,
                child: IconButton(
                  tooltip: S.of(context).weightHistoryAddEntry,
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () => _logWeight(context),
                ),
              ),
            ],
          ),
          if (projection != null)
            Text(
              _projectionLabel(context, projection),
              style: text.bodySmall?.copyWith(color: palette.textMuted),
            ),
          const SizedBox(height: Dimens.spacing12),
          WeightTrendChart(
            entries: entries,
            bodyWeightUnit: bodyWeightUnit,
            targetWeightKg: targetWeightKg,
            windowDays: rangeDays,
          ),
        ],
      ),
    );
  }

  /// One-line weight outlook: the weekly rate of change (in the user's unit),
  /// plus a rough number of weeks to the target when one is set and the trend
  /// is heading toward it.
  String _projectionLabel(
    BuildContext context,
    ({double ratePerWeek, int? weeksToTarget}) projection,
  ) {
    final String rateStr;
    switch (bodyWeightUnit) {
      case BodyWeightUnit.kg:
        final rate = projection.ratePerWeek;
        final sign = rate >= 0 ? '+' : '';
        rateStr = '$sign${rate.toStringAsFixed(1)} ${S.of(context).kgLabel}';
      case BodyWeightUnit.lb:
        final rate = projection.ratePerWeek * 2.20462;
        final sign = rate >= 0 ? '+' : '';
        rateStr = '$sign${rate.toStringAsFixed(1)} ${S.of(context).lbsLabel}';
      case BodyWeightUnit.st:
        // Decimal stones for rate display.
        final rate = projection.ratePerWeek * 2.20462 / 14;
        final sign = rate >= 0 ? '+' : '';
        rateStr = '$sign${rate.toStringAsFixed(2)} ${S.of(context).stLabel}';
    }
    var label = '$rateStr${S.of(context).trendsPerWeekSuffix}';
    if (projection.weeksToTarget != null) {
      label +=
          ' · ~${projection.weeksToTarget} '
          '${S.of(context).trendsWeeksToGoalLabel}';
    }
    return label;
  }

  /// Logs a weight entry from the trends view, reusing the same dialog and
  /// persistence path as the home weight chip, then reloads the trend so the
  /// chart reflects the new point. Keeping weight editable here means it no
  /// longer lives only behind the home widget.
  Future<void> _logWeight(BuildContext context) async {
    final trendsBloc = context.read<TrendsBloc>();
    final rangeDays = trendsBloc.state is TrendsLoaded
        ? (trendsBloc.state as TrendsLoaded).rangeDays
        : 7;
    final user = await locator<GetUserUsecase>().getUserData();
    if (!context.mounted) return;
    final entered = await showDialog<({double weight, DateTime date})>(
      context: context,
      builder: (_) => SetWeightDialog(
        initialKg: user.weightKG,
        unit: bodyWeightUnit,
        allowDateSelection: true,
      ),
    );
    if (entered == null) return;
    // The dialog now always returns kg in the weight slot.
    final kg = entered.weight;
    final d = entered.date;
    await locator<AddWeightLogUsecase>().addEntry(
      WeightLogEntity(date: DateTime(d.year, d.month, d.day), weightKg: kg),
    );
    final updated = await locator<GetUserUsecase>().getUserData();
    await locator<ProfileBloc>().updateUser(updated);
    if (context.mounted) {
      trendsBloc.add(LoadTrendsEvent(rangeDays: rangeDays));
    }
  }
}
