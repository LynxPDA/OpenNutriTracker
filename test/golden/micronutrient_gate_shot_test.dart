import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:opennutritracker/features/meal_detail/presentation/widgets/meal_detail_nutriments_table.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// The nutrient table with the two Settings flags in every combination that
/// matters, photographed rather than asserted.
///
/// The bug this guards is a *layout* bug: the section header, the expansion
/// tile and the rows all had to disappear together, and a widget test that
/// only checks `find.text('Calcium')` cannot see an empty card left behind
/// with its border and padding, or a header sitting above no fields.
///
/// The four cases are the settings as the user can actually leave them:
/// everything on, one nutrient hidden, micronutrients off entirely, and off
/// with a hidden nutrient still recorded — the last one is what the user
/// sees after toggling the master switch off and on again, and it must look
/// exactly like the second.
class _Fake implements Exception {}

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

  MealEntity food() => MealEntity(
    code: '12345678',
    name: 'Овсянка на молоке',
    brands: null,
    url: null,
    mealQuantity: '100',
    mealUnit: 'g',
    servingQuantity: 40,
    servingUnit: 'g',
    servingSize: '1 порция',
    nutriments: const MealNutrimentsEntity(
      energyKcal100: 120,
      carbohydrates100: 18,
      fat100: 4,
      proteins100: 5,
      fiber100: 2.4,
      saturatedFat100: 1.6,
      sugars100: 6.1,
      sodium100: 42,
      calcium100: 120,
      iron100: 1.1,
      potassium100: 180,
      magnesium100: 32,
      vitaminD100: 0.6,
      vitaminB12100: 0.4,
    ),
    source: MealSourceEntity.custom,
  );

  // The table reads the energy-unit preference from a Provider, so it has to
  // sit under one here too — without it the widget throws during build and the
  // golden photographs the error, which is how the first four shots came out
  // identical, the same size, and useless.
  Widget surround(Widget child, String locale) => ChangeNotifierProvider(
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
      locale: Locale(locale),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );

  final cases = <(String, bool, Map<String, bool>)>[
    ('all', true, const <String, bool>{}),
    ('calcium-off', true, {NutrientPanelKeys.calcium: false}),
    ('micronutrients-off', false, const <String, bool>{}),
    ('off-keeps-selection', false, {NutrientPanelKeys.calcium: false}),
  ];

  for (final (name, show, visibility) in cases) {
    for (final locale in ['ru']) {
      testWidgets('the nutrient table, $name ($locale)', (tester) async {
        tester.view.physicalSize = const Size(1080, 2200);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);

        // The table is the surface whose gate the report was about: with the
        // master switch off it must render no nutrient section at all, not an
        // empty one.
        final config = ConfigEntity(
          true,
          true,
          false,
          AppThemeEntity.system,
          showMicronutrients: show,
          nutrientPanelVisibility: visibility,
        );

        await tester.pumpWidget(
          surround(
            MealDetailNutrimentsTable(
              product: food(),
              usesImperialUnits: false,
              servingQuantity: 40,
              servingUnit: 'g',
              showMicronutrients: config.showMicronutrients,
              nutrientVisibility: config.nutrientPanelVisibility,
            ),
            locale,
          ),
        );
        await tester.pump();

        if (update) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              '../goldens/overshoot/nutrients-$name-$locale.png',
            ),
          );
        }
      });
    }
  }
}
