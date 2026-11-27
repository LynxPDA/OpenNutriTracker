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

import '../../helpers/test_l10n.dart';

// The Trends "daily average" is averaged over the days that carry food.
// Dividing by the window length instead made three logged days out of seven
// read as a week of near-fasting, and the goal side of the same row was
// averaged over a different set of days (#1567).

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

/// Seven days in the window, three of them with food. The other four are
/// either absent rows or rows a deleted meal left at zero.
TrendsLoaded _loaded() {
  final now = DateTime.now();
  DateTime day(int daysAgo) {
    final d = now.subtract(Duration(days: daysAgo));
    return DateTime(d.year, d.month, d.day);
  }

  TrackedDayEntity logged(int daysAgo, double carbs, double fat, double prot) =>
      TrackedDayEntity(
        day: day(daysAgo),
        calorieGoal: 2000,
        caloriesTracked: 2000,
        carbsGoal: 300,
        fatGoal: 56,
        proteinGoal: 75,
        carbsTracked: carbs,
        fatTracked: fat,
        proteinTracked: prot,
      );

  return TrendsLoaded(
    rangeDays: 7,
    windowDays: 7,
    days: [
      logged(1, 300, 60, 90),
      // A row left behind by a deleted meal: the day is not a zero-intake
      // day, it is a day with nothing logged.
      TrackedDayEntity(
        day: day(2),
        calorieGoal: 2000,
        caloriesTracked: 0,
        carbsGoal: 300,
        fatGoal: 56,
        proteinGoal: 75,
        carbsTracked: 0,
        fatTracked: 0,
        proteinTracked: 0,
      ),
      logged(3, 150, 30, 45),
      logged(5, 240, 48, 72),
    ],
    priorWeek: const [],
    weight: const [],
    bodyWeightUnit: BodyWeightUnit.kg,
    targetWeightKg: null,
    waterByDay: const {},
    waterGoalMl: 0,
  );
}

Future<void> _pump(WidgetTester tester) async {
  // The Trends list is lazy; a tall surface builds the macro card too.
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  locator.registerSingleton<TrendsBloc>(_SeededTrendsBloc(_loaded()));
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

void main() {
  tearDown(() async => locator.reset());

  testWidgets('averages carbs over the three logged days, not the seven-day '
      'window', (tester) async {
    await _pump(tester);

    // (300 + 150 + 240) / 3 = 230. Over the window it would print 98.
    expect(find.text('230 / 300 g'), findsOneWidget);
    expect(find.text('98 / 300 g'), findsNothing);
  });

  testWidgets('averages fat and protein over the same logged days', (
    tester,
  ) async {
    await _pump(tester);

    // (60 + 30 + 48) / 3 = 46; (90 + 45 + 72) / 3 = 69.
    expect(find.text('46 / 56 g'), findsOneWidget);
    expect(find.text('69 / 75 g'), findsOneWidget);
  });

  testWidgets('averaging both sides over the same days keeps the goal at its '
      'recorded value', (tester) async {
    await _pump(tester);

    // Every logged row carries the same goal, so the goal side must read
    // 300 — not 300 × 3 / 7 = 129, which is what averaging the goal over the
    // window would print beside an intake averaged over three days.
    expect(find.text('230 / 300 g'), findsOneWidget);
    expect(find.text('230 / 129 g'), findsNothing);
  });
}
