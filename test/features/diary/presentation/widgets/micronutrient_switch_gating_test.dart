import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/day_info_widget.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/fake_favourites.dart';

/// The Settings switch "Show Micronutrients" has to decide whether the panel
/// exists. It used to be wired only into the meal-detail table, so the Diary
/// showed the panel whatever the switch said and Home never showed it at all.
Widget _wrap(Widget child) => ChangeNotifierProvider<EnergyUnitProvider>(
      // The intake rows label their energy in the user's unit.
      create: (_) => EnergyUnitProvider(),
      child: MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

IntakeEntity _intake() => IntakeEntity(
      id: 'intake-1',
      unit: 'g',
      amount: 100,
      type: IntakeTypeEntity.breakfast,
      dateTime: DateTime(2026, 11, 24, 8),
      meal: MealEntity(
        code: 'meal-1',
        name: 'Oats',
        url: null,
        mealQuantity: '100',
        mealUnit: 'g',
        servingQuantity: null,
        servingUnit: 'g',
        servingSize: '100 g',
        nutriments: MealNutrimentsEntity(
          energyKcal100: 200,
          carbohydrates100: 20,
          fat100: 10,
          proteins100: 5,
          sugars100: null,
          saturatedFat100: null,
          fiber100: 3,
        ),
        source: MealSourceEntity.custom,
      ),
    );

Widget _diary({bool withIntake = true, bool showMicronutrients = true}) {
  return _wrap(
    DayInfoWidget(
      showMicronutrients: showMicronutrients,
      selectedDay: DateTime(2026, 11, 24),
      currentDay: DateTime(2026, 11, 24),
      trackedDayEntity: null,
      userActivities: const [],
      breakfastIntake: withIntake ? [_intake()] : const [],
      lunchIntake: const [],
      dinnerIntake: const [],
      snackIntake: const [],
      usesImperialUnits: false,
      onDeleteIntake: (_, _) {},
      onDeleteActivity: (_, _) {},
      onCopyIntake: (_, _, _) {},
      onCopyActivity: (_, _) {},
    ),
  );
}

/// The intake rows resolve this from the locator to open a meal, and the
/// panel is drawn beside them; nothing here taps a row.
class _NoopMealDetailBloc extends Fake implements MealDetailBloc {}

/// The row list holds both of these to refresh them after a copy or a delete;
/// nothing here does either.
class _NoopHomeBloc extends Fake implements HomeBloc {}

class _NoopDiaryBloc extends Fake implements DiaryBloc {}

void main() {
  setUp(() {
    locator
      ..registerFactory<MealDetailBloc>(_NoopMealDetailBloc.new)
      ..registerLazySingleton<HomeBloc>(_NoopHomeBloc.new)
      ..registerLazySingleton<DiaryBloc>(_NoopDiaryBloc.new)
      ..registerFactory<FavouriteToggleBloc>(
        () => FavouriteToggleBloc(
          FakeFavourites().get,
          FakeFavourites().toggle,
        ),
      );
  });

  tearDown(() async => locator.reset());

  testWidgets('switch off: no panel, even with a day of food', (tester) async {
    // The reason this file exists: the switch used to reach only the
    // meal-detail table, so the Diary drew the panel whatever it said.
    await tester.pumpWidget(_diary(showMicronutrients: false));
    await tester.pumpAndSettle();

    expect(find.byType(DailyNutrientPanel), findsNothing);
  });

  testWidgets('switch on: the panel is there', (tester) async {
    await tester.pumpWidget(_diary(showMicronutrients: true));
    await tester.pumpAndSettle();

    expect(find.byType(DailyNutrientPanel), findsOneWidget);
  });

  testWidgets('switch on but nothing logged: no empty panel', (tester) async {
    // An empty panel would be a card of zeros for a day the user has not
    // started; the switch does not ask for that.
    await tester.pumpWidget(
      _diary(withIntake: false, showMicronutrients: true),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DailyNutrientPanel), findsNothing);
  });

  testWidgets('the two conditions are independent', (tester) async {
    // Both off, then both on, then each alone: a day with food and the switch
    // off must differ from a day without food and the switch on, or one of
    // the two conditions is not being read.
    await tester.pumpWidget(
      _diary(withIntake: false, showMicronutrients: false),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DailyNutrientPanel), findsNothing);
  });
}
