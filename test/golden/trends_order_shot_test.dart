import 'dart:io';

import 'package:flutter/material.dart';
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
TrendsLoaded _loaded() {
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
  const update = bool.fromEnvironment('UPDATE_GOLDENS');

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

    if (update) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../goldens/overshoot/trends-order.png'),
      );
    }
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
          home: Scaffold(
            body: SingleChildScrollView(
              child: Builder(
                builder: (context) {
                  // Reuse the page and scroll to the macro card, so this frame
                  // is the real card rather than a copy that can drift.
                  return const TrendsPage();
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    if (update) {
      final card = find.ancestor(
        of: find.text(S.of(tester.element(find.byType(TrendsPage))).trendsMacrosGramsLabel),
        matching: find.byType(Card).hitTestable(),
      );
      await expectLater(
        card.first,
        matchesGoldenFile('../goldens/overshoot/trends-macros.png'),
      );
    }
  });
}
