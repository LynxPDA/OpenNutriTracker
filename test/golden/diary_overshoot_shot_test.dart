import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/day_info_widget.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_favourites.dart';

/// The Diary's nutrient panel with several nutrients past their reference.
///
/// `overshoot_shots_test` renders `GoalProgressBar` on its own, which shows
/// the widget works but not that any screen uses it. The panel clamped every
/// bar at 100 %, so 42 mg of sodium and 4200 mg looked the same.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final file = File(
      '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
    );
    if (!file.existsSync()) return;
    final bytes = ByteData.view(file.readAsBytesSync().buffer);
    // Both families: this test builds a bare `MaterialApp` (Roboto), while
    // the app's own theme asks for Nunito. Loading only one leaves half the
    // frame as tofu boxes.
    for (final family in ['Roboto', 'Nunito']) {
      final loader = FontLoader(family)..addFont(Future.value(bytes));
      await loader.load();
    }
  });

  /// 300 g of a food that is heavy on sodium, saturated fat and sugar, so
  /// several ceiling rows are over at once.
  IntakeEntity heavyIntake() => IntakeEntity(
    id: 'intake-1',
    unit: 'g',
    amount: 300,
    type: IntakeTypeEntity.breakfast,
    dateTime: DateTime(2026, 11, 24, 8),
    meal: MealEntity(
      code: 'meal-1',
      name: 'Солёные крекеры',
      url: null,
      mealQuantity: '100',
      mealUnit: 'g',
      servingQuantity: null,
      servingUnit: 'g',
      servingSize: '100 g',
      nutriments: MealNutrimentsEntity(
        energyKcal100: 450,
        carbohydrates100: 20,
        fat100: 60,
        proteins100: 5,
        sugars100: 60,
        saturatedFat100: 25,
        fiber100: 12,
        sodium100: 1400,
      ),
      source: MealSourceEntity.custom,
    ),
  );

  Widget app() => ChangeNotifierProvider<EnergyUnitProvider>(
    // The intake rows label their energy in the user's unit.
    create: (_) => EnergyUnitProvider(),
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
          child: DayInfoWidget(
            selectedDay: DateTime(2026, 11, 24),
            currentDay: DateTime(2026, 11, 24),
            trackedDayEntity: null,
            userActivities: const [],
            breakfastIntake: [heavyIntake()],
            lunchIntake: const [],
            dinnerIntake: const [],
            snackIntake: const [],
            usesImperialUnits: false,
            showMicronutrients: true,
            onDeleteIntake: (_, _) {},
            onDeleteActivity: (_, _) {},
            onCopyIntake: (_, _, _) {},
            onCopyActivity: (_, _) {},
          ),
        ),
      ),
    ),
  );

  setUp(() {
    locator
      ..registerFactory<MealDetailBloc>(_NoopMealDetailBloc.new)
      ..registerLazySingleton<HomeBloc>(_NoopHomeBloc.new)
      ..registerLazySingleton<DiaryBloc>(_NoopDiaryBloc.new)
      ..registerFactory<FavouriteToggleBloc>(
        () =>
            FavouriteToggleBloc(FakeFavourites().get, FakeFavourites().toggle),
      );
  });

  tearDown(() async => locator.reset());

  testWidgets('the nutrient panel shows how far past a limit the day went', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    // The day's meal sections push the panel below the fold; a screenshot of
    // the top of the screen would not contain the bars this test is about.
    // `scrollUntilVisible` returns immediately here — a
    // `SingleChildScrollView` builds every child, so the finder already
    // matches and the scroll never runs.
    // The panel is collapsed by default, so tapping the header is part of
    // reaching the bars at all.
    final header = find.byType(ExpansionTile);
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byType(DailyNutrientPanel));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../goldens/overshoot/diary-overshoot-ru.png'),
    );
  });
}

class _NoopMealDetailBloc extends Fake implements MealDetailBloc {}

class _NoopHomeBloc extends Fake implements HomeBloc {}

class _NoopDiaryBloc extends Fake implements DiaryBloc {}
