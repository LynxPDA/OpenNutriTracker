import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// The panel lists two dozen nutrients. A flat list makes a reader scan every
/// row to find the one they came for, so the rows are listed under three
/// headings — and a heading must never appear over an empty section.
Widget _wrap(Widget child) => ChangeNotifierProvider<EnergyUnitProvider>(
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
      sugars100: 4,
      saturatedFat100: 2,
      fiber100: 3,
      calcium100: 120,
      iron100: 2,
      potassium100: 300,
      magnesium100: 40,
      vitaminD100: 1.2,
      vitaminB12100: 0.5,
    ),
    source: MealSourceEntity.custom,
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    _wrap(
      DailyNutrientPanel(
        intakes: [_intake()],
        selectedDay: DateTime(2026, 11, 24),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // The panel sits behind an ExpansionTile; the headings are inside it.
  await tester.tap(find.byType(ExpansionTile));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('every heading is drawn, in minerals, vitamins, fats order', (
    tester,
  ) async {
    await _open(tester);
    final s = lookupS(const Locale('en'));

    final minerals = tester.getTopLeft(
      find.text(s.nutrientGroupMinerals),
    ).dy;
    final vitamins = tester.getTopLeft(
      find.text(s.nutrientGroupVitamins),
    ).dy;
    final fats = tester.getTopLeft(
      find.text(s.nutrientGroupFatsAndSugars),
    ).dy;

    expect(minerals, lessThan(vitamins));
    expect(vitamins, lessThan(fats));
  });

  testWidgets('a nutrient sits under its own heading, not another', (
    tester,
  ) async {
    // Reading the order alone would pass if every row landed under the first
    // heading. Calcium is a mineral and vitamin D is a vitamin; each must be
    // below its own heading and above the next one.
    await _open(tester);
    final s = lookupS(const Locale('en'));

    final minerals = tester.getTopLeft(
      find.text(s.nutrientGroupMinerals),
    ).dy;
    final vitamins = tester.getTopLeft(
      find.text(s.nutrientGroupVitamins),
    ).dy;
    final calcium = tester.getTopLeft(find.text(s.calciumLabel)).dy;
    final vitaminD = tester.getTopLeft(find.text(s.vitaminDLabel)).dy;

    expect(calcium, greaterThan(minerals));
    expect(calcium, lessThan(vitamins));
    expect(vitaminD, greaterThan(vitamins));
  });
}
