import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/bundled_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

import '../helpers/fake_bundled_food_data_source.dart';

/// The bundled table answers from memory, so what matters is that it answers
/// the query a user types — in any of the five languages it carries — and that
/// the rows it returns are loggable foods, not thin search stubs.
void main() {
  group('BundledFoodDataSource over the shipped asset', () {
    late BundledFoodDataSource source;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // The table names each row in the app's language, so the language has
      // to be Russian for a Russian query to come back with the Russian name.
      // Without this the harness reports `en` and "греч" resolves to
      // "Buckwheat flakes".
      AppLocale.select('ru');
      source = BundledFoodDataSource(rootBundle);
      await source.load();
    });

    tearDownAll(() => AppLocale.select(null));

    test('loads the shipped table', () {
      expect(source.isLoaded, isTrue);
      expect(source.rowCount, greaterThan(6000));
    });

    test('a Russian prefix finds the Russian row', () {
      final hits = source.search('греч');
      expect(hits, isNotEmpty);
      expect(
        hits.first.name,
        contains('реч'),
        reason: 'the best match for "греч" should be a buckwheat row',
      );
    });

    test('every hit is a loggable food', () {
      final hits = source.search('курин');
      expect(hits, isNotEmpty);
      for (final hit in hits) {
        expect(hit.source, MealSourceEntity.builtin);
        expect(hit.nutriments.energyKcal100, isNotNull);
        expect(hit.nutriments.energyKcal100! >= 0, isTrue);
        expect(hit.nutriments.proteins100, isNotNull);
        expect(hit.nutriments.fat100, isNotNull);
        expect(hit.nutriments.carbohydrates100, isNotNull);
        expect(hit.mealUnit, 'g');
        expect(hit.mealQuantity, '100');
      }
    });

    test('a query no row carries answers nothing, not everything', () {
      expect(source.search('абракадабра'), isEmpty);
    });

    test('an empty query answers nothing', () {
      expect(source.search(''), isEmpty);
      expect(source.search('   '), isEmpty);
    });

    test('the index ignores case', () {
      final lower = source.search('гречка').map((m) => m.code).toList();
      final upper = source.search('ГРЕЧКА').map((m) => m.code).toList();
      expect(lower, isNotEmpty);
      expect(upper, lower);
    });

    test('two words in one name both have to match', () {
      final both = source.search('курица вареная');
      final one = source.search('курица');
      expect(one, isNotEmpty);
      expect(both.length, lessThan(one.length));
    });

    test('byCode finds a shipped row and misses a dropped one', () {
      final first = source.all(limit: 1).single;
      expect(source.byCode(first.code!)?.name, first.name);
      expect(source.byCode('builtin:no_such_food_here'), isNull);
    });

    test('a Latin query reaches a row the table names in Cyrillic', () {
      // The table is Russian-first, but 3171 rows carry four more names. A
      // German UI typing "buckwheat" must still land on buckwheat.
      final hits = source.search('buckwheat');
      expect(hits, isNotEmpty);
      expect(hits.first.namesInOtherLanguages, isNot(isEmpty));
    });
  });

  group('a fake table, for a test that is about other tiers', () {
    test('answers only what it was given', () {
      final fake = FakeBundledFoodDataSource([
        MealEntity(
          code: 'builtin:grechka',
          name: 'Гречка',
          url: null,
          mealQuantity: '100',
          mealUnit: 'g',
          servingQuantity: null,
          servingUnit: null,
          servingSize: null,
          nutriments: MealNutrimentsEntity.empty(),
          source: MealSourceEntity.builtin,
        ),
      ]);
      expect(fake.search('греч').single.name, 'Гречка');
      expect(fake.search('плов'), isEmpty);
      expect(fake.byCode('builtin:grechka')?.name, 'Гречка');
      expect(fake.byCode('builtin:absent'), isNull);
    });
  });

  group('a nutrient the table carries reaches the screen', () {
    late BundledFoodDataSource source;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      AppLocale.select('ru');
      source = BundledFoodDataSource(rootBundle);
      await source.load();
    });

    tearDownAll(() => AppLocale.select(null));

    test('every field the asset fills is a field the entity exposes', () {
      // The asset is written by one tool and read by another. A key the reader
      // does not map is a number the user paid for in download size and never
      // sees — which is what had happened to fibre, sugars and saturated fat:
      // the table carried them, the reader dropped them, and the diary panel
      // showed zero for a food whose composition page lists them.
      final row = source.byCode('builtin:ikra_iz_baklazhanov_konservy');
      expect(row, isNotNull);
      final n = row!.nutriments;
      expect(n.fiber100, isNotNull, reason: 'fibre is in the table');
      expect(n.sugars100, isNotNull, reason: 'sugars are in the table');
      expect(
        n.saturatedFat100,
        isNotNull,
        reason: 'saturated fat is in the table',
      );
      expect(n.vitaminA100, isNotNull);
      expect(n.vitaminC100, isNotNull);
      expect(n.niacin100, isNotNull);
      // A field the table has no value for stays empty rather than becoming
      // zero: an aubergine spread carries no cholesterol, and a row that said
      // 0 mg would read as a measured zero.
      expect(n.cholesterol100, isNull);
      expect(n.vitaminD100, isNull);
    });

    // The table carries 35 nutrients per row and the entity used to expose
    // 17: the rest reached the asset and stopped there, so a food with
    // copper in the JSON showed nothing in the diary.
    test('a mineral beyond the original seventeen reaches the entity', () {
      // A sheep's liver carries both copper and thiamine in the asset; an
      // empty query returns nothing on purpose (it is not a search).
      final food = source.search('баранья').firstWhere(
        (f) => (f.name?.contains('печень') ?? false),
      );
      expect(food.nutriments.copper100, greaterThan(0));
    });

    test('a B vitamin beyond niacin reaches the entity', () {
      final food = source.search('баранья').firstWhere(
        (f) => (f.name?.contains('печень') ?? false),
      );
      expect(food.nutriments.vitaminB1100, greaterThan(0));
    });
  });
}
