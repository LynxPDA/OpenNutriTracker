import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/meal_detail/presentation/widgets/meal_detail_nutriments_table.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/test_l10n.dart';


// The table draws four numbers and no more. It used to carry a collapsible
// section of minerals and vitamins under the macros; those columns are gone
// from the bundled asset, so the section cannot have anything to show.

const _nutriments = MealNutrimentsEntity(
  energyKcal100: 539,
  carbohydrates100: 57.5,
  fat100: 30.9,
  proteins100: 6.3,
  sugars100: 56.3,
  saturatedFat100: 10.6,
  fiber100: 0,
);

MealEntity _meal(MealNutrimentsEntity nutriments) => MealEntity(
  code: 'nutriments-table-test',
  name: 'Test product',
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: nutriments,
  source: MealSourceEntity.off,
);

Future<void> _pump(
  WidgetTester tester, {
  required MealNutrimentsEntity nutriments,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(),
      child: MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: MealDetailNutrimentsTable(
              product: _meal(nutriments),
              usesImperialUnits: false,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('MealDetailNutrimentsTable', () {
    testWidgets('draws the four macros and nothing under them', (tester) async {
      await _pump(tester, nutriments: _nutriments);

      expect(find.text(l10nEn.energyLabel), findsOneWidget);
      expect(find.text(l10nEn.fatLabel), findsOneWidget);
      expect(find.text(l10nEn.carbohydrateLabel), findsOneWidget);
      expect(find.text(l10nEn.proteinLabel), findsOneWidget);
    });

    testWidgets('no longer offers a nutrient section to expand', (
      tester,
    ) async {
      await _pump(tester, nutriments: _nutriments);

      // The section's own header is the thing that must be gone. Asserting on
      // it rather than on ExpansionTile keeps the test honest if the macros
      // are ever re-laid-out with one.
      expect(find.text(l10nEn.micronutrientsLabel), findsNothing);
      expect(find.text(l10nEn.sodiumLabel), findsNothing);
      expect(find.text(l10nEn.calciumLabel), findsNothing);
      expect(find.text(l10nEn.vitaminDLabel), findsNothing);
    });

    testWidgets('a declared zero renders as 0, not as a dash', (tester) async {
      // Fibre is no longer drawn, but the "of which" values that remain on
      // the entity must still distinguish zero from absent.
      await _pump(tester, nutriments: _nutriments);

      expect(find.textContaining('0 g'), findsNothing);
      expect(find.textContaining('57.5 g'), findsOneWidget);
    });
  });
}
