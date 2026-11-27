import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/log_tray.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/log_tray_widgets.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// A row in the "to log" list.
///
/// The portion read "100 g · 330 kcal" as one grey sentence, so nothing said
/// the amount itself was editable — tapping it was the only way to find out,
/// and the row's whole tap target already did that. The portion is now a
/// pill that looks pressable and carries the pencil.
MealEntity _food() => const MealEntity(
  code: 'oats',
  name: 'Oatmeal',
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: '100 g',
  nutriments: MealNutrimentsEntity(
    energyKcal100: 330,
    proteins100: 13,
    fat100: 7,
    carbohydrates100: 60,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  source: MealSourceEntity.custom,
);

Widget wrap(LogTray tray) => ChangeNotifierProvider<EnergyUnitProvider>(
  create: (_) => EnergyUnitProvider(),
  child: MaterialApp(
    localizationsDelegates: const [
      S.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: S.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LogTrayList(tray: tray),
        ),
      ),
    ),
  ),
);

LogTray trayWith({int count = 1}) {
  final tray = LogTray();
  for (var i = 0; i < count; i++) {
    tray.add(
      LogTrayItem(
        meal: _food(),
        unit: 'g',
        amount: 100,
        amountLabel: '100 g',
      ),
    );
  }
  return tray;
}

void main() {
  testWidgets('the portion is a pill of its own, not part of the caption', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(trayWith()));
    await tester.pumpAndSettle();

    // Its own widget, so it can carry a surface and a pencil.
    expect(find.byType(LogTrayPortionPill), findsOneWidget);
    expect(find.text('100 g'), findsOneWidget);
  });

  testWidgets('the pill carries the edit affordance', (tester) async {
    await tester.pumpWidget(wrap(trayWith()));
    await tester.pumpAndSettle();

    // The pencil is the wordless way of saying "this number is yours to
    // change"; without it the pill reads as a label.
    expect(
      find.descendant(
        of: find.byType(LogTrayPortionPill),
        matching: find.byIcon(Icons.edit_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('tapping the pill opens the portion editor', (tester) async {
    await tester.pumpWidget(wrap(trayWith()));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(LogTrayPortionPill));
    await tester.pumpAndSettle();

    // The quantity sheet, which is where "100 g" becomes "150 g".
    expect(find.byType(LogTrayQuantitySheet), findsOneWidget);
  });

  testWidgets('the energy keeps its own place beside the pill', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(trayWith()));
    await tester.pumpAndSettle();

    // 330 kcal for 100 g stays legible rather than moving inside the pill:
    // the pill is about the amount, the figure is about the food.
    expect(find.textContaining('330'), findsOneWidget);
  });

  testWidgets('a long food name shrinks rather than pushing the pill out', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        LogTray()
          ..add(
            LogTrayItem(
              meal: const MealEntity(
                code: 'x',
                name: 'Extraordinarily long porridge name with many words',
                url: null,
                mealQuantity: '100',
                mealUnit: 'g',
                servingQuantity: null,
                servingUnit: 'g',
                servingSize: '100 g',
                nutriments: MealNutrimentsEntity(
                  energyKcal100: 330,
                  proteins100: 1,
                  fat100: 1,
                  carbohydrates100: 1,
                  sugars100: null,
                  saturatedFat100: null,
                  fiber100: null,
                ),
                source: MealSourceEntity.custom,
              ),
              unit: 'g',
              amount: 100,
              amountLabel: '100 g',
            ),
          ),
      ),
    );
    await tester.pumpAndSettle();

    final pill = tester.getSize(find.byType(LogTrayPortionPill));
    expect(pill.width, greaterThan(30), reason: 'the pill survived');
  });
}
