import 'dart:io';

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/trends_page.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// The Trends page as a whole: card order, and the macro chart beside the
/// calorie chart it is read against.
///
/// A widget test can assert that a chart exists and which colours it uses. It
/// cannot say whether three lines on one plot are legible, whether the shared
/// y scale leaves the smallest macro a flat line at the bottom, or whether
/// stacking a chart and a bar per macro makes one card taller than the screen.
/// That needs a picture.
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

class _FakeGetTrackedDayUsecase extends Fake implements GetTrackedDayUsecase {}

class _FakeGetWeightLogUsecase extends Fake implements GetWeightLogUsecase {}

class _FakeGetUserUsecase extends Fake implements GetUserUsecase {}

class _FakeGetConfigUsecase extends Fake implements GetConfigUsecase {}

class _FakeGetWaterIntakeUsecase extends Fake
    implements GetWaterIntakeUsecase {}

/// Thirty days with a plausible diet: a fortnight of logging, a fortnight of
/// nothing, macros that move independently so the three lines can be told
/// apart. Weight falls slowly with a water spike, which is the shape the
/// moving average exists for.
TrendsLoaded _loaded({bool showWater = true}) {
  final now = DateTime.now();
  DateTime day(int daysAgo) {
    final d = now.subtract(Duration(days: daysAgo));
    return DateTime(d.year, d.month, d.day);
  }

  final days = <TrackedDayEntity>[];
  for (var i = 29; i >= 0; i--) {
    final logged = i % 7 != 0 && i % 7 != 6;
    days.add(
      TrackedDayEntity(
        day: day(i),
        calorieGoal: 2000,
        caloriesTracked: logged ? 1700 + (i % 5) * 120.0 : 0,
        carbsGoal: 250,
        fatGoal: 70,
        proteinGoal: 120,
        carbsTracked: logged ? 150 + (i % 4) * 40.0 : 0,
        fatTracked: logged ? 45 + (i % 3) * 12.0 : 0,
        proteinTracked: logged ? 80 + (i % 6) * 10.0 : 0,
      ),
    );
  }

  final weight = <WeightLogEntity>[];
  for (var i = 29; i >= 0; i -= 3) {
    weight.add(
      WeightLogEntity(
        // A spike in the middle: the raw line jumps, the average does not.
        date: day(i),
        weightKg: 82.4 - (29 - i) * 0.06 + (i == 14 ? 1.1 : 0),
      ),
    );
  }

  return TrendsLoaded(
    showWaterTracking: showWater,
    rangeDays: 30,
    windowDays: 30,
    days: days,
    priorWeek: const [],
    weight: weight,
    bodyWeightUnit: BodyWeightUnit.kg,
    targetWeightKg: 78,
    waterByDay: {
      for (var i = 29; i >= 0; i--) day(i): i % 4 == 0 ? 0 : 1200 + (i % 3) * 400,
    },
    waterGoalMl: 2000,
  );
}

void main() {

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('Roboto');
    loader.addFont(
      Future.value(
        ByteData.view(
          File(
            '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
          ).readAsBytesSync().buffer,
        ),
      ),
    );
    await loader.load();
  });

  tearDown(() async => locator.reset());

  testWidgets('the page, in order', (tester) async {
    // Tall enough for the whole list: the Trends page is lazy, so a phone-size
    // surface would photograph only the first card or two.
    tester.view.physicalSize = const Size(1200, 7600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    locator.registerSingleton<TrendsBloc>(_SeededTrendsBloc(_loaded()));

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          locale: const Locale('ru'),
          home: const Scaffold(body: TrendsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../goldens/overshoot/trends-order.png'),
    );
  });

  testWidgets('the macro card on its own', (tester) async {
    // The card is what changed, and at full page height the three lines are a
    // few pixels tall in the picture. This frame is for reading the chart.
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    locator.registerSingleton<TrendsBloc>(_SeededTrendsBloc(_loaded()));

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          locale: const Locale('ru'),
          // The page scrolls itself. Wrapping it in another scroll view asks
          // it to measure a lazy list at unbounded height, which it cannot do
          // — the frame never got drawn, let alone compared.
          home: const Scaffold(body: TrendsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The Trends cards are `AppCard`, not Material's `Card`: the finder asked
    // for a `Card` and found nothing, so this frame was never written.
    final card = find.ancestor(
      of: find.text(
        S.of(tester.element(find.byType(TrendsPage))).trendsCaloriesLabel,
      ),
      matching: find.byType(AppCard),
    );
    await expectLater(
      card.first,
      matchesGoldenFile('../goldens/overshoot/trends-macros.png'),
    );
  });

  // Settings → Display hides water in Trends. Two tests rather than one
  // widget pumped twice: the page reads its bloc once, so re-pumping the same
  // tree would keep the first state and prove nothing about the second.
  Future<void> pumpTrends(WidgetTester tester, {required bool showWater}) async {
    tester.view.physicalSize = const Size(1200, 7600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    locator.registerSingleton<TrendsBloc>(
      _SeededTrendsBloc(_loaded(showWater: showWater)),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          locale: const Locale('ru'),
          home: const Scaffold(body: TrendsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the water card is there while the water switch is on', (
    tester,
  ) async {
    await pumpTrends(tester, showWater: true);
    expect(find.text(lookupS(const Locale('ru')).trendsWaterLabel),
        findsOneWidget);
  });

  testWidgets('the water card is gone when the water switch is off', (
    tester,
  ) async {
    await pumpTrends(tester, showWater: false);
    expect(find.text(lookupS(const Locale('ru')).trendsWaterLabel), findsNothing);
  });

  testWidgets('the cards read weight, calories, macros, water', (tester) async {
    // The order is a decision, not an accident: weight is what the user is
    // trying to move, and the two charts under it explain the days it moved.
    await pumpTrends(tester, showWater: true);

    final s = lookupS(const Locale('ru'));
    final tops = <String, double>{
      'weight': tester.getTopLeft(find.text(s.weightHistoryWeightLabel)).dy,
      'calories': tester.getTopLeft(find.text(s.trendsCaloriesLabel)).dy,
      'macros': tester.getTopLeft(find.text(s.trendsDailyAverageLabel)).dy,
      'water': tester.getTopLeft(find.text(s.trendsWaterLabel)).dy,
    };
    expect(tops['weight'], lessThan(tops['calories']!));
    expect(tops['calories'], lessThan(tops['macros']!));
    expect(tops['macros'], lessThan(tops['water']!));
  });

  testWidgets('the macro chart plots three lines and no goal line', (
    tester,
  ) async {
    // Three lines because the request was carbs, fat and protein together;
    // no goal line because the user asked for the shape of the intake here
    // and left the target to the average card below it.
    await pumpTrends(tester, showWater: true);

    final chart = tester.widget<LineChart>(
      find.descendant(
        of: find.ancestor(
          of: find.text(lookupS(const Locale('ru')).trendsMacrosLabel),
          matching: find.byType(AppCard),
        ),
        matching: find.byType(LineChart),
      ),
    );
    expect(chart.data.lineBarsData, hasLength(3));
    expect(chart.data.extraLinesData.horizontalLines, isEmpty);
    // All three reach the axis, or one of them is drawn flat at zero.
    for (final bar in chart.data.lineBarsData) {
      expect(bar.spots, hasLength(30));
      expect(bar.spots.any((spot) => spot.y > 0), isTrue);
    }
  });

  testWidgets('the macro chart reads the day it is given, not a parallel one', (
    tester,
  ) async {
    // A per-day series that ignored `days` would still draw three lines of
    // the right length; pinning the peak to the seeded spike catches that.
    await pumpTrends(tester, showWater: true);

    final chart = tester.widget<LineChart>(
      find.descendant(
        of: find.ancestor(
          of: find.text(lookupS(const Locale('ru')).trendsMacrosLabel),
          matching: find.byType(AppCard),
        ),
        matching: find.byType(LineChart),
      ),
    );
    final carbs = chart.data.lineBarsData.first.spots;
    final peak = carbs.reduce((a, b) => a.y >= b.y ? a : b);
    // Window index 6 is 23 days ago, where the mimicked `i % 4 == 3` seeds
    // the highest carb day; 150 + 3 * 40.
    expect(peak.x, 6);
    expect(peak.y, closeTo(270, 0.01));
  });
}
