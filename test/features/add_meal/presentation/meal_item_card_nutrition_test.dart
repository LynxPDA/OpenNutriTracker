import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_item_card.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../../helpers/fake_favourites.dart';

// A search result has to say what it is worth before it is opened.
//
// Searching "греч" returned four cards all reading "100 г": dry flakes at
// 330 kcal and boiled buckwheat at 110 kcal looked identical until each one
// was tapped, and again when each was added to the tray. The card now
// carries energy and the three macros.

MealEntity _meal({
  double? energyKcal100 = 330,
  double? proteins100 = 9,
  double? fat100 = 2.4,
  double? carbohydrates100 = 67,
  MealSourceEntity source = MealSourceEntity.builtin,
  String? name = 'Гречка',
  Map<String, String> namesInOtherLanguages = const {'en': 'Buckwheat'},
}) => MealEntity(
  code: 'builtin:grechka',
  name: name,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: null,
  servingSize: null,
  namesInOtherLanguages: namesInOtherLanguages,
  nutriments: MealNutrimentsEntity(
    energyKcal100: energyKcal100,
    proteins100: proteins100,
    fat100: fat100,
    carbohydrates100: carbohydrates100,
    sugars100: 1,
    saturatedFat100: 1,
    fiber100: 10,
  ),
  source: source,
);

void main() {
  final getIt = GetIt.instance;
  late FakeFavourites favourites;

  setUp(() {
    favourites = FakeFavourites();
    getIt.registerFactory<FavouriteToggleBloc>(
      () => FavouriteToggleBloc(favourites.get, favourites.toggle),
    );
  });

  tearDown(() async {
    await getIt.reset();
    await favourites.dispose();
  });

  Future<void> pumpCard(
    WidgetTester tester,
    MealEntity meal, {
    String locale = 'ru',
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<EnergyUnitProvider>(
        create: (_) => EnergyUnitProvider(),
        child: MaterialApp(
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          locale: Locale(locale),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: MealItemCard(
              day: DateTime(2026, 10, 4),
              mealEntity: meal,
              addMealType: AddMealType.lunchType,
              usesImperialUnits: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the card shows energy and the three macros', (tester) async {
    await pumpCard(tester, _meal());

    expect(find.textContaining('330'), findsOneWidget);
    // The short labels are the Russian ones, lowercase as the ARB has them.
    expect(find.textContaining('б 9.0'), findsOneWidget);
    expect(find.textContaining('ж 2.4'), findsOneWidget);
    expect(find.textContaining('у 67.0'), findsOneWidget);
  });

  testWidgets('two foods that differ only in macros look different', (
    tester,
  ) async {
    await pumpCard(tester, _meal());
    final dry = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .join('|');
    expect(dry, contains('330'));

    await pumpCard(
      tester,
      _meal(energyKcal100: 110, proteins100: 3.4, fat100: 0.6, carbohydrates100: 20),
    );
    final boiled = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .join('|');
    expect(boiled, contains('110'));
    expect(boiled, isNot(contains('330')));
  });

  testWidgets('a food with no energy figure prints no macro line', (
    tester,
  ) async {
    await pumpCard(tester, _meal(energyKcal100: null));

    // Not "0 kcal" for a value that is simply unknown.
    expect(find.textContaining('ккал'), findsNothing);
  });

  testWidgets('a food missing one macro keeps its line, with a dash there', (
    tester,
  ) async {
    // A drink states carbohydrate and no protein; a cheese states fat and no
    // carbohydrate. Both are common on Open Food Facts and both are loggable,
    // so the line must not disappear just because one of four numbers is
    // absent — that made the card look like a food with no nutrition at all.
    await pumpCard(tester, _meal(proteins100: null));

    expect(find.textContaining('330'), findsOneWidget);
    expect(find.textContaining('у 67.0'), findsOneWidget);
    expect(find.textContaining('—'), findsOneWidget);
    // The absent macro must not read as a real zero.
    expect(find.textContaining('б 0'), findsNothing);
  });

  testWidgets('a food with energy and all three macros is unaffected', (
    tester,
  ) async {
    // The dash is for the unknown case only; a complete food still prints
    // three numbers and no placeholder.
    await pumpCard(tester, _meal());

    expect(find.textContaining('—'), findsNothing);
  });

  testWidgets('the line shrinks instead of overflowing at a doubled font', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await pumpCard(tester, _meal(), scale: 2);

    expect(tester.takeException(), isNull);
  });

  testWidgets('a bundled row gets a food emoji, not the fork icon', (
    tester,
  ) async {
    // The name is Russian and the emoji map is English; the row's English
    // name travels with it, so the card still shows buckwheat.
    await pumpCard(tester, _meal());

    expect(find.text('🌾'), findsOneWidget);
  });

  testWidgets('an OFF product keeps the outline icon', (tester) async {
    await pumpCard(
      tester,
      _meal(source: MealSourceEntity.off, name: 'Buckwheat', namesInOtherLanguages: const {}),
    );

    expect(find.text('🌾'), findsNothing);
    expect(find.byIcon(Icons.restaurant_rounded), findsWidgets);
  });
}
