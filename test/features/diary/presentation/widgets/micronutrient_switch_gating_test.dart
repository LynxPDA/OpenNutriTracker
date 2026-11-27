import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_source_entity.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/day_info_widget.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The Settings switch "Show Micronutrients" has to decide whether the panel
/// exists. It used to be wired only into the meal-detail table, so the Diary
/// showed the panel whatever the switch said and Home never showed it at all.
Widget _wrap(Widget child) => MaterialApp(
      localizationsDelegates: const [S.delegate],
      supportedLocales: S.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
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

Widget _diary({required bool showMicronutrients, bool withIntake = true}) {
  return _wrap(
    DayInfoWidget(
      selectedDay: DateTime(2026, 11, 24),
      currentDay: DateTime(2026, 11, 24),
      trackedDayEntity: null,
      userActivities: const [],
      breakfastIntake: withIntake ? [_intake()] : const [],
      lunchIntake: const [],
      dinnerIntake: const [],
      snackIntake: const [],
      usesImperialUnits: false,
      showMicronutrients: showMicronutrients,
      onDeleteIntake: (_, __) {},
      onDeleteActivity: (_, __) {},
      onCopyIntake: (_, __, ___) {},
      onCopyActivity: (_, __) {},
    ),
  );
}

void main() {
  testWidgets('switch off: no panel, even with intake logged', (tester) async {
    await tester.pumpWidget(_diary(showMicronutrients: false));
    await tester.pumpAndSettle();

    expect(
      find.byType(DailyNutrientPanel),
      findsNothing,
      reason: 'the switch said not to draw it',
    );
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
      _diary(showMicronutrients: true, withIntake: false),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DailyNutrientPanel), findsNothing);
  });
}
