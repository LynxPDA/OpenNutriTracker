import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/recipe_nutrition_summary.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// The macro row on a recipe, read as a person reads it.
///
/// Every number in it is a weight in grams, and that word is one of the few
/// the app already translates — so a Russian recipe must not say "g".
Widget _wrap({String locale = 'en', required Widget child}) {
  return ChangeNotifierProvider<EnergyUnitProvider>(
    create: (_) => EnergyUnitProvider(),
    child: MaterialApp(
      locale: Locale(locale),
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: S.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

MealNutrimentsEntity _per100() => MealNutrimentsEntity(
      energyKcal100: 200,
      proteins100: 10,
      fat100: 5,
      carbohydrates100: 20,
      sugars100: null,
      saturatedFat100: null,
      fiber100: null,
    );

void main() {
  final sRu = lookupS(const Locale('ru'));

  testWidgets('a Russian recipe names its macros in grams, not "g"', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        locale: 'ru',
        child: RecipeNutritionSummary(
          nutrimentsPer100: _per100(),
          totalWeightG: 100,
        ),
      ),
    );

    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .toList();

    expect(
      texts.any((t) => t.contains(sRu.gramUnit)),
      isTrue,
      reason: 'the macro row should read «Белки г», got $texts',
    );
    expect(
      texts.any((t) => RegExp(r'\d\s?g\b').hasMatch(t)),
      isFalse,
      reason: 'no Latin "g" survives in a Russian recipe: $texts',
    );
  });

  testWidgets('an ingredient that never stated a macro yields a dash, not 0', (
    tester,
  ) async {
    // An ingredient snapshot from a source that left carbohydrate blank used
    // to total to "0 г" — which claims the recipe contains none, when the
    // truth is that nobody stated any. The dash says the second thing.
    await tester.pumpWidget(
      _wrap(
        locale: 'ru',
        child: RecipeNutritionSummary(
          nutrimentsPer100: MealNutrimentsEntity(
            energyKcal100: 200,
            proteins100: 10,
            fat100: 5,
            carbohydrates100: null,
            sugars100: null,
            saturatedFat100: null,
            fiber100: null,
          ),
          totalWeightG: 500,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The dash has to be in the *total* cell, the big figure at the top of
    // the card — not merely somewhere on the per-100 g line, which would let
    // a broken total slip through.
    final cells = tester
        .widgetList<Text>(find.descendant(
          of: find.byType(Row),
          matching: find.byType(Text),
        ))
        .map((t) => t.data ?? '')
        .toList();
    expect(cells, contains('—'), reason: 'the carbohydrate total is a dash');
    // 0 would be the lie this guards against.
    expect(cells, isNot(contains('0')));
  });

  testWidgets('a fully stated recipe shows no dash at all', (tester) async {
    await tester.pumpWidget(
      _wrap(
        locale: 'ru',
        child: RecipeNutritionSummary(
          nutrimentsPer100: _per100(),
          totalWeightG: 500,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join('|');
    expect(texts, isNot(contains('—')));
  });

  testWidgets('the per-100 line spaces its unit like the rest of the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        child: RecipeNutritionSummary(
          nutrimentsPer100: _per100(),
          totalWeightG: 100,
        ),
      ),
    );

    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .toList();

    // "Б 20.0g" put the unit against the number in a row whose own cells
    // write "20 g"; one screen, two conventions.
    expect(
      texts.any((t) => RegExp(r'\d\.\dg').hasMatch(t)),
      isFalse,
      reason: 'the unit needs a space before it: $texts',
    );
    expect(texts.any((t) => RegExp(r'\d\.\d g').hasMatch(t)), isTrue);
  });
}
