import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/trends_page.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

// A Trends line puts one point on every calendar day of the window, and "All"
// stretches that window to the whole span of the data — up to 3650 days. The
// plot is a few hundred pixels wide, so past a few hundred days the points sit
// a fraction of a pixel apart and the stroke turns into a solid band. The
// weight chart was thinned from the start; the calorie, water and macro lines
// were not.

class _FakeGetTrackedDayUsecase extends Fake implements GetTrackedDayUsecase {}

class _FakeGetWeightLogUsecase extends Fake implements GetWeightLogUsecase {}

class _FakeGetUserUsecase extends Fake implements GetUserUsecase {}

class _FakeGetConfigUsecase extends Fake implements GetConfigUsecase {}

class _FakeGetWaterIntakeUsecase extends Fake
    implements GetWaterIntakeUsecase {}

class _SeededTrendsBloc extends TrendsBloc {
  _SeededTrendsBloc(TrendsLoaded seeded)
    : super(
        _FakeGetTrackedDayUsecase(),
        _FakeGetWeightLogUsecase(),
        _FakeGetUserUsecase(),
        _FakeGetConfigUsecase(),
        _FakeGetWaterIntakeUsecase(),
      ) {
    emit(seeded);
  }

  @override
  void add(TrendsEvent event) {}
}

/// A two-year window with a spike the scale has to keep.
///
/// The spike is deliberately taller than its neighbours: the y scale is built
/// from the untinned series, so if the thinning ran before the scale was
/// computed the peak would drop off the top of the card.
TrendsLoaded _longWindow() {
  final now = DateTime.now();
  DateTime day(int daysAgo) {
    final d = now.subtract(Duration(days: daysAgo));
    return DateTime(d.year, d.month, d.day);
  }

  const windowDays = 730;
  final days = <TrackedDayEntity>[];
  for (var i = 0; i < windowDays; i += 3) {
    // 350 kcal on most days, one 4000 kcal day two thirds of the way in.
    final spike = i == 480;
    days.add(
      TrackedDayEntity(
        day: day(i),
        calorieGoal: 2000,
        caloriesTracked: spike ? 4000 : 350,
        carbsGoal: 300,
        fatGoal: 56,
        proteinGoal: 75,
        carbsTracked: 40,
        fatTracked: 10,
        proteinTracked: 20,
      ),
    );
  }

  return TrendsLoaded(
    rangeDays: 0,
    windowDays: windowDays,
    days: days,
    priorWeek: const [],
    weight: const [],
    bodyWeightUnit: BodyWeightUnit.kg,
    targetWeightKg: null,
    waterByDay: {day(10): 900, day(20): 1200},
    waterGoalMl: 2000,
  );
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  locator.registerSingleton<TrendsBloc>(_SeededTrendsBloc(_longWindow()));
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(usesKilojoules: false),
      child: const MaterialApp(
        localizationsDelegates: [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: TrendsPage()),
      ),
    ),
  );
  await tester.pump();
}

/// Every line the page drew, in draw order.
List<LineChartBarData> _lines(WidgetTester tester) => [
  for (final chart in tester.widgetList<LineChart>(
    find.byType(LineChart),
  ))
    ...chart.data.lineBarsData,
];

void main() {
  tearDown(() async => locator.reset());

  testWidgets('a long window is thinned before it reaches the plot', (
    tester,
  ) async {
    await _pump(tester);

    final lines = _lines(tester);
    expect(lines, isNotEmpty, reason: 'the page drew no chart at all');

    // 730 days is the window; nothing may carry more than a readable number
    // of points into a ~350 px plot.
    for (final line in lines) {
      expect(
        line.spots.length,
        lessThanOrEqualTo(120),
        reason: 'a line kept ${line.spots.length} of 730 days',
      );
      // The stroke still has to span the whole window, so neither end may be
      // dropped by the thinning.
      expect(line.spots.first.x, 0);
      expect(line.spots.last.x, 729);
    }
  });

  testWidgets('the y scale still comes from the untinned series', (
    tester,
  ) async {
    await _pump(tester);

    final calories = tester
        .widgetList<LineChart>(find.byType(LineChart))
        .first
        .data;
    // 4000 kcal is the window's real peak. Averaged into a bucket it would
    // read far lower, and a scale built after thinning would cut the peak off
    // the top of the card.
    expect(
      calories.maxY,
      greaterThan(4000),
      reason: 'the peak day fell outside the plot',
    );
  });

  testWidgets('a short window is left alone', (tester) async {
    // The thinning must not soften an ordinary 7-day view: those points are
    // what the tooltip reads and what the dots are drawn on.
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final short = _longWindow();
    locator.registerSingleton<TrendsBloc>(
      _SeededTrendsBloc(
        TrendsLoaded(
          rangeDays: 7,
          windowDays: 7,
          days: short.days.take(3).toList(),
          priorWeek: const [],
          weight: const [],
          bodyWeightUnit: BodyWeightUnit.kg,
          targetWeightKg: null,
          waterByDay: const {},
          waterGoalMl: 0,
        ),
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: const MaterialApp(
          localizationsDelegates: [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          home: Scaffold(body: TrendsPage()),
        ),
      ),
    );
    await tester.pump();

    final lines = _lines(tester);
    expect(lines.first.spots, hasLength(7));
  });
}
