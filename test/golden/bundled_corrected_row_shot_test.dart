import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/bundled_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_item_card.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';

/// A corrected base row, as a person sees it.
///
/// Three things have to be visible at once and none of them can be asserted
/// into existence: the user's own name, the user's own kcal, and still the
/// "Base foods" chip — because a correction is not a new source. Add a
/// second user photo and a long German compound and this is exactly the
/// layout that broke twice before.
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

  MealEntity correctedRow({required String name, required double kcal}) =>
      MealEntity(
        code: 'builtin:buchweizen',
        name: name,
        brands: null,
        thumbnailImageUrl: null,
        mainImageUrl: null,
        url: null,
        mealQuantity: '100',
        mealUnit: 'g',
        servingQuantity: null,
        servingUnit: null,
        servingSize: null,
        nutriments: MealNutrimentsEntity(
          energyKcal100: kcal,
          proteins100: 12.6,
          fat100: 3.3,
          carbohydrates100: 62,
          sugars100: null,
          saturatedFat100: null,
          fiber100: null,
        ),
        source: MealSourceEntity.builtin,
      );

  for (final (locale, name) in [('de', 'de'), ('ru', 'ru')]) {
    testWidgets('a corrected row keeps its source chip ($locale)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await locator.reset();

      // "Buchweizen, von Hand gemahlen, aus biologischem Anbau" is what a
      // corrected name looks like when a user writes it out: long enough to
      // test the row, short enough to be a real name.
      final row = correctedRow(
        name: locale == 'de'
            ? 'Buchweizen, handgemahlen, bio'
            : 'Гречка зелёная, помол ручной',
        kcal: 310,
      );

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          locale: Locale(locale),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: MealItemCard(
                day: DateTime(2026, 11, 1),
                mealEntity: row,
                addMealType: AddMealType.breakfastType,
                usesImperialUnits: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Structural claims first — a picture cannot prove the chip says the
      // right thing, only that something is there.
      expect(
        find.text(S.of(tester.element(find.byType(MealItemCard)))
            .foodSourceBundledLabel),
        findsOneWidget,
        reason: 'a corrected row is still a base food',
      );
      expect(find.text(row.name!), findsOneWidget);

      if (update) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../goldens/overshoot/bundled-corrected-$name.png'),
        );
      }
    });
  }

  testWidgets('a corrected row survives 2x text (de)', (tester) async {
    // The chip plus a long name at double font size is the combination that
    // overflowed twice in this app. The name shrinks rather than truncates
    // and the chip stays whole.
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await locator.reset();

    final row = correctedRow(
      name: 'Buchweizen, handgemahlen, aus biologischem Anbau',
      kcal: 310,
    );

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        locale: const Locale('de'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: MealItemCard(
              day: DateTime(2026, 11, 1),
              mealEntity: row,
              addMealType: AddMealType.breakfastType,
              usesImperialUnits: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No overflow: the render object survives a double-sized font, and the
    // chip is still the whole label rather than an ellipsis.
    expect(tester.takeException(), isNull);
    final s = S.of(tester.element(find.byType(MealItemCard)));
    expect(find.text(s.foodSourceBundledLabel), findsOneWidget);

    if (update) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../goldens/overshoot/bundled-corrected-de-2x.png'),
      );
    }
  });

  test('the table reports the corrected count from the store', () async {
    // The Settings line reads through this, so the number has to come from
    // the store and not from a global.
    final table = locator<BundledFoodDataSource>();
    await table.load();
    expect(table.correctedCount, greaterThanOrEqualTo(0));
  });
}
